
variable "function_app_name" {
  description = "Name of the Azure Function App."
  type        = string
}

variable "function_plan_name" {
  description = "Existing Flex Consumption service plan name."
  type        = string
}

variable "resource_group_name" {
  description = "Resource group hosting the Function App."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "storage_container_endpoint" {
  description = "Existing Flex Consumption deployment container endpoint."
  type        = string
}

variable "storage_account_name" {
  description = "Existing storage account name for runtime storage."
  type        = string
}

variable "keyvault_uri" {
  description = "Key Vault URI used for application setting references."
  type        = string
}

variable "application_insights_connection_string" {
  description = "Application Insights connection string."
  type        = string
  sensitive   = true
}

variable "maximum_instance_count" {
  description = "Maximum number of Flex Consumption instances."
  type        = number
  default     = 100

  validation {
    condition     = var.maximum_instance_count >= 1 && var.maximum_instance_count <= 100
    error_message = "maximum_instance_count must be between 1 and 100."
  }
}

variable "iot_hub_event_hub_name" {
  description = "IoT Hub built-in Event Hubs-compatible endpoint name."
  type        = string
}

variable "virtual_network_subnet_id" {
  description = "Subnet used for Function App VNet integration."
  type        = string
}

variable "tags" {
  description = "Resource tags."
  type        = map(string)
  default     = {}
}
