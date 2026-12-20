
variable "keyvault_name" {
  description = "Globally unique Azure Key Vault name."
  type        = string
}

variable "resource_group_name" {
  description = "Name of the Azure Resource Group."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "tenant_id" {
  description = "Azure Tenant ID."
  type        = string
}

variable "tags" {
  description = "Tags applied to the Key Vault."
  type        = map(string)
  default     = {}
}
variable "allowed_ip_addresses" {
  description = "Public IP addresses allowed to access Key Vault."
  type        = list(string)
}
