output "resource_group_name" {
  description = "Name of the Azure Resource Group."
  value       = azurerm_resource_group.industrial.name
}

output "iot_hub_name" {
  description = "Name of the Azure IoT Hub."
  value       = module.iot_hub.iot_hub_name
}

output "iot_hub_hostname" {
  description = "Hostname of the Azure IoT Hub."
  value       = module.iot_hub.iot_hub_hostname
}

output "iot_hub_id" {
  description = "Resource ID of the Azure IoT Hub."
  value       = module.iot_hub.iot_hub_id
}

output "iot_hub_sku" {
  description = "Pricing tier of the Azure IoT Hub."
  value       = "F1"
}
