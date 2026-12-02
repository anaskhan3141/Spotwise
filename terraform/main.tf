resource "random_string" "suffix" {
  length  = 5
  upper   = false
  special = false
}

locals {
  name         = "${var.prefix}-${random_string.suffix.result}"
  storage_name = "${var.prefix}${random_string.suffix.result}"
  acr_name     = "${var.prefix}${random_string.suffix.result}"
  app_ns       = "spotwise"
  app_sa       = "spotwise-app"
}

# ---------------------------------------------------------------- Resource group
resource "azurerm_resource_group" "this" {
  name     = "rg-${local.name}"
  location = var.location
  tags     = var.tags
}

# ---------------------------------------------------------------- Network
resource "azurerm_virtual_network" "this" {
  name                = "vnet-${local.name}"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  address_space       = ["10.10.0.0/16"]
  tags                = var.tags
}

resource "azurerm_subnet" "aks" {
  name                 = "snet-aks"
  resource_group_name  = azurerm_resource_group.this.name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = ["10.10.0.0/20"]
}

# ---------------------------------------------------------------- Registry
resource "azurerm_container_registry" "this" {
  name                = local.acr_name
  resource_group_name = azurerm_resource_group.this.name
  location            = azurerm_resource_group.this.location
  sku                 = "Basic"
  tags                = var.tags
}

# ---------------------------------------------------------------- Queue (Storage Queue: cheapest option)
resource "azurerm_storage_account" "this" {
  name                            = local.storage_name
  resource_group_name             = azurerm_resource_group.this.name
  location                        = azurerm_resource_group.this.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  allow_nested_items_to_be_public = false
  tags                            = var.tags
}

resource "azurerm_storage_queue" "jobs" {
  name                 = "jobs"
  storage_account_name = azurerm_storage_account.this.name
}

# ---------------------------------------------------------------- AKS
resource "azurerm_kubernetes_cluster" "this" {
  name                = "aks-${local.name}"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  dns_prefix          = local.name
  sku_tier            = "Free"

  oidc_issuer_enabled       = true
  workload_identity_enabled = true

  default_node_pool {
    name                         = "system"
    vm_size                      = var.system_vm_size
    node_count                   = var.system_node_count
    vnet_subnet_id               = azurerm_subnet.aks.id
    only_critical_addons_enabled = true
    upgrade_settings {
      max_surge = "10%"
    }
  }

  identity {
    type = "SystemAssigned"
  }

  # NAP requires Azure CNI Overlay + Cilium dataplane.
  network_profile {
    network_plugin      = "azure"
    network_plugin_mode = "overlay"
    network_data_plane  = "cilium"
    network_policy      = "cilium"
    pod_cidr            = "192.168.0.0/16"
  }

  # Node Auto-Provisioning (managed Karpenter).
  # NOTE: requires a recent azurerm 4.x. If your provider version rejects this block,
  # enable it once with the CLI instead (see docs/decisions.md, "NAP enablement"):
  #   az aks update -g <rg> -n <aks> --node-provisioning-mode Auto
  node_provisioning_profile {
    mode = "Auto"
  }

  # Managed KEDA add-on.
  workload_autoscaler_profile {
    keda_enabled = true
  }

  tags = var.tags

  lifecycle {
    ignore_changes = [default_node_pool[0].node_count]
  }
}

# Static on-demand pool, only for the benchmark baseline (baseline_node_count > 0).
resource "azurerm_kubernetes_cluster_node_pool" "baseline" {
  count                 = var.baseline_node_count > 0 ? 1 : 0
  name                  = "baseline"
  kubernetes_cluster_id = azurerm_kubernetes_cluster.this.id
  vm_size               = var.baseline_vm_size
  node_count            = var.baseline_node_count
  vnet_subnet_id        = azurerm_subnet.aks.id
  node_labels           = { pool = "baseline" }
  tags                  = var.tags
}

# Let AKS pull from ACR.
resource "azurerm_role_assignment" "acr_pull" {
  scope                            = azurerm_container_registry.this.id
  role_definition_name             = "AcrPull"
  principal_id                     = azurerm_kubernetes_cluster.this.kubelet_identity[0].object_id
  skip_service_principal_aad_check = true
}

# ---------------------------------------------------------------- Workload Identity: app (api + worker)
resource "azurerm_user_assigned_identity" "app" {
  name                = "id-${local.name}-app"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  tags                = var.tags
}

resource "azurerm_role_assignment" "app_queue" {
  scope                = azurerm_storage_account.this.id
  role_definition_name = "Storage Queue Data Contributor"
  principal_id         = azurerm_user_assigned_identity.app.principal_id
}

resource "azurerm_federated_identity_credential" "app" {
  name                = "fic-app"
  resource_group_name = azurerm_resource_group.this.name
  parent_id           = azurerm_user_assigned_identity.app.id
  audience            = ["api://AzureADTokenExchange"]
  issuer              = azurerm_kubernetes_cluster.this.oidc_issuer_url
  subject             = "system:serviceaccount:${local.app_ns}:${local.app_sa}"
}

# ---------------------------------------------------------------- Workload Identity: KEDA operator (reads queue length)
resource "azurerm_user_assigned_identity" "keda" {
  name                = "id-${local.name}-keda"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  tags                = var.tags
}

resource "azurerm_role_assignment" "keda_queue" {
  scope                = azurerm_storage_account.this.id
  role_definition_name = "Storage Queue Data Reader"
  principal_id         = azurerm_user_assigned_identity.keda.principal_id
}

resource "azurerm_federated_identity_credential" "keda" {
  name                = "fic-keda"
  resource_group_name = azurerm_resource_group.this.name
  parent_id           = azurerm_user_assigned_identity.keda.id
  audience            = ["api://AzureADTokenExchange"]
  issuer              = azurerm_kubernetes_cluster.this.oidc_issuer_url
  subject             = "system:serviceaccount:kube-system:keda-operator"
}
