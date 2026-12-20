
variable "iot_hub_name" {
  description = "Globally unique name of the IoT Hub."
  type        = string
}

variable "resource_group_name" {
  description = "Resource group hosting the IoT Hub."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "sku_name" {
  description = "IoT Hub pricing tier."
  type        = string

  validation {
    condition     = var.sku_name == "F1"
    error_message = "The IoT Hub pricing tier must be 'F1'."
  }
}

variable "tags" {
  description = "Tags applied to the IoT Hub."
  type        = map(string)
  default     = {}
}
