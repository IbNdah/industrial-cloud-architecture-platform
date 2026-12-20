
variable "resource_group_name" {
  description = "Name of the Azure Resource Group."
  type        = string
}

variable "location" {
  description = "Azure region."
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

variable "tags" {
  description = "Tags applied to monitoring resources."
  type        = map(string)
  default     = {}
}
