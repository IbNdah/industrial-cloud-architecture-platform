
variable "location" {
  description = "Azure region for the development environment."
  type        = string
  default     = "switzerlandnorth"
}

variable "resource_group_name" {
  description = "Resource Group hosting the Industrial IoT resources."
  type        = string
  default     = "rg-industrial-cloud-dev-ch"
}

variable "iot_hub_name" {
  description = "Name of the Azure IoT Hub."
  type        = string
}

variable "tags" {
  description = "Tags applied to Azure resources."
  type        = map(string)

  default = {
    environment = "dev"
    managed_by  = "terraform"
    project     = "industrial-cloud-architecture"
  }
}

variable "storage_account_name" {
  description = "Globally unique Azure Storage Account name."
  type        = string
}

variable "keyvault_name" {
  description = "Globally unique Azure Key Vault name."
  type        = string
}

variable "application_insights_name" {
  description = "Application Insights resource name."
  type        = string
}

variable "log_analytics_workspace_name" {
  description = "Log Analytics Workspace name."
  type        = string
}

variable "virtual_network_name" {
  description = "Name of the Industrial Cloud virtual network."
  type        = string
  default     = "vnet-indcloud-dev"
}

variable "postgresql_server_name" {
  description = "Globally unique PostgreSQL Flexible Server name."
  type        = string
}

variable "postgresql_database_name" {
  description = "Industrial telemetry database name."
  type        = string
  default     = "industrialcloud"
}

variable "postgresql_admin_login" {
  description = "PostgreSQL administrator login."
  type        = string
  default     = "pgadmin"
}

variable "postgresql_admin_password" {
  description = "PostgreSQL administrator password, supplied through TF_VAR_postgresql_admin_password."
  type        = string
  sensitive   = true
  nullable    = false
}
variable "postgresql_entra_admin_object_id" {
  description = "Object ID of the Entra ID user or group to be assigned as the PostgreSQL Flexible Server Active Directory administrator."
  type        = string
}

variable "postgresql_entra_admin_principal_name" {
  description = "Principal name of the Entra ID user or group to be assigned as the PostgreSQL Flexible Server Active Directory administrator."
  type        = string
}
variable "postgresql_entra_admin_principal_type" {
  description = "Principal type of the Entra ID user or group to be assigned as the PostgreSQL Flexible Server Active Directory administrator. Valid values are 'User' or 'Group'."
  type        = string
}

variable "allowed_ip_addresses" {
  description = "Public IP addresses allowed to access Azure Key Vault."
  type        = list(string)
}


variable "function_app_name" {
  description = "Existing Azure Function App name."
  type        = string
  default     = "func-indcloud-v2-dev-ch"
}

variable "function_plan_name" {
  description = "Existing Flex Consumption service plan name."
  type        = string
  default     = "ASP-rgindustrialclouddevch-a7bd"
}

variable "function_deployment_container_endpoint" {
  description = "Existing Flex Consumption deployment container endpoint."
  type        = string
  default     = "https://stindustrialclouddevch.blob.core.windows.net/app-package-func-indcloud-v2-dev-ch-85ad8c2"
}

variable "function_maximum_instance_count" {
  description = "Maximum number of Flex Consumption instances."
  type        = number
  default     = 100
}
