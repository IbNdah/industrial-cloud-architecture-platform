variable "virtual_network_name" {
  description = "Name of the Industrial Cloud virtual network."
  type        = string
}

variable "resource_group_name" {
  description = "Existing Azure Resource Group name."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "address_space" {
  description = "Address space assigned to the virtual network."
  type        = list(string)
  default     = ["10.40.0.0/16"]
}

variable "function_subnet_name" {
  description = "Dedicated subnet for Flex Consumption VNet integration."
  type        = string
  default     = "snet-functions-integration"
}

variable "function_subnet_prefixes" {
  description = "CIDR prefixes for the Function App integration subnet. Use at least /27."
  type        = list(string)
  default     = ["10.40.1.0/27"]
}

variable "postgresql_subnet_name" {
  description = "Dedicated delegated subnet for PostgreSQL Flexible Server."
  type        = string
  default     = "snet-postgresql"
}

variable "postgresql_subnet_prefixes" {
  description = "CIDR prefixes for the PostgreSQL delegated subnet."
  type        = list(string)
  default     = ["10.40.2.0/28"]
}

variable "postgresql_private_dns_zone_name" {
  description = "Private DNS zone name ending in postgres.database.azure.com."
  type        = string
  default     = "private.postgres.database.azure.com"

  validation {
    condition     = endswith(var.postgresql_private_dns_zone_name, ".postgres.database.azure.com")
    error_message = "The PostgreSQL private DNS zone must end with .postgres.database.azure.com."
  }
}

variable "tags" {
  description = "Azure resource tags."
  type        = map(string)
  default     = {}
}

variable "private_endpoint_subnet_name" {
  description = "Dedicated subnet for Azure Private Endpoints."
  type        = string
  default     = "snet-private-endpoints"
}

variable "private_endpoint_subnet_prefixes" {
  description = "CIDR prefixes for Azure Private Endpoints."
  type        = list(string)
  default     = ["10.40.3.0/27"]
}
