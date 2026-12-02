variable "subscription_id" {
  description = "Azure subscription ID."
  type        = string
}

variable "location" {
  description = "Azure region. Pick one with Spot capacity and Arm64 (Dpsv6) VMs."
  type        = string
  default     = "westeurope"
}

variable "prefix" {
  description = "Name prefix for all resources (lowercase letters/digits, <= 10 chars)."
  type        = string
  default     = "spotwise"
}

variable "system_vm_size" {
  description = "VM size for the small system node pool (CoreDNS, KEDA, NAP controller add-ons)."
  type        = string
  default     = "Standard_D2s_v5"
}

variable "system_node_count" {
  type    = number
  default = 2
}

variable "baseline_node_count" {
  description = "Static on-demand nodes for the benchmark baseline. 0 = baseline pool not created."
  type        = number
  default     = 0
}

variable "baseline_vm_size" {
  type    = string
  default = "Standard_D4s_v5"
}

variable "tags" {
  type = map(string)
  default = {
    project = "spotwise"
    managed = "terraform"
  }
}
