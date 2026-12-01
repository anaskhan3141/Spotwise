output "resource_group" {
  value = azurerm_resource_group.this.name
}

output "aks_name" {
  value = azurerm_kubernetes_cluster.this.name
}

output "acr_name" {
  value = azurerm_container_registry.this.name
}

output "acr_login_server" {
  value = azurerm_container_registry.this.login_server
}

output "storage_account" {
  value = azurerm_storage_account.this.name
}

output "queue_name" {
  value = azurerm_storage_queue.jobs.name
}

output "app_identity_client_id" {
  value = azurerm_user_assigned_identity.app.client_id
}

output "keda_identity_client_id" {
  value = azurerm_user_assigned_identity.keda.client_id
}
