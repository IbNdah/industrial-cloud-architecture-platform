output "iot_hub_id" {
  description = "Resource ID of the IoT Hub."
  value       = azurerm_iothub.iot_hub.id
}

output "iot_hub_name" {
  description = "Name of the IoT Hub."
  value       = azurerm_iothub.iot_hub.name
}

output "iot_hub_hostname" {
  description = "Hostname of the IoT Hub."
  value       = azurerm_iothub.iot_hub.hostname
}

output "event_hub_connection_string" {
  description = "Event Hubs-compatible connection string for the IoT Hub built-in events endpoint."
  value = join("", [
    "Endpoint=", azurerm_iothub.iot_hub.event_hub_events_endpoint,
    ";SharedAccessKeyName=", azurerm_iothub_shared_access_policy.function_event_reader.name,
    ";SharedAccessKey=", azurerm_iothub_shared_access_policy.function_event_reader.primary_key,
    ";EntityPath=", azurerm_iothub.iot_hub.event_hub_events_path
  ])
  sensitive = true
}

output "event_hub_events_path" {
  description = "Name of the IoT Hub built-in Event Hubs-compatible endpoint."
  value       = azurerm_iothub.iot_hub.event_hub_events_path
}
