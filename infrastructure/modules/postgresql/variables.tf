variable "server_name" {
  description = "Globally unique PostgreSQL Flexible Server name."
  type        = string
}

variable "database_name" {
  description = "Application database name."
  type        = string
  default     = "industrial_telemetry"
}

variable "resource_group_name" {
  description = "Existing Azure Resource Group name."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "postgresql_version" {
  description = "PostgreSQL major version."
  type        = string
  default     = "16"
}

variable "administrator_login" {
  description = "PostgreSQL administrator login."
  type        = string
  default     = "pgadmin_indcloud"
}

variable "administrator_password" {
  description = "PostgreSQL administrator password. Supply through TF_VAR_postgresql_admin_password."
  type        = string
  sensitive   = true
  nullable    = false
}

variable "sku_name" {
  description = "PostgreSQL Flexible Server compute SKU for the development environment."
  type        = string
  default     = "B_Standard_B1ms"
}

variable "storage_mb" {
  description = "Initial PostgreSQL storage in MiB. 32768 represents 32 GiB."
  type        = number
  default     = 32768
}

variable "backup_retention_days" {
  description = "Backup retention period in days."
  type        = number
  default     = 7

  validation {
    condition     = var.backup_retention_days >= 7 && var.backup_retention_days <= 35
    error_message = "PostgreSQL backup retention must be between 7 and 35 days."
  }
}

variable "delegated_subnet_id" {
  description = "Delegated subnet ID from the network module."
  type        = string
}

variable "private_dns_zone_id" {
  description = "Private DNS zone ID from the network module."
  type        = string
}

variable "tags" {
  description = "Azure resource tags."
  type        = map(string)
  default     = {}
}

variable "tenant_id" {
  description = "Microsoft Entra tenant ID."
  type        = string
}

variable "entra_admin_object_id" {
  description = "Object ID of the Microsoft Entra administrator."
  type        = string
}

variable "entra_admin_principal_name" {
  description = "Display name of the Microsoft Entra administrator."
  type        = string
}

variable "entra_admin_principal_type" {
  description = "Type of Microsoft Entra administrator."
  type        = string

  validation {
    condition = contains(
      ["User", "Group", "ServicePrincipal"],
      var.entra_admin_principal_type
    )
    error_message = "Principal type must be User, Group or ServicePrincipal."
  }
}
