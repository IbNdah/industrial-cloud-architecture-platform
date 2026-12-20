resource "azurerm_iothub" "iot_hub" {
  name                = var.iot_hub_name
  location            = var.location
  resource_group_name = var.resource_group_name

  event_hub_partition_count    = 2
  local_authentication_enabled = true

  sku {
    name     = var.sku_name
    capacity = 1
  }

  cloud_to_device {
    default_ttl        = "PT1H"
    max_delivery_count = 10

    feedback {
      lock_duration      = "PT1M"
      time_to_live       = "PT1H"
      max_delivery_count = 10
    }
  }

  fallback_route {
    enabled        = true
    condition      = "true"
    source         = "DeviceMessages"
    endpoint_names = ["events"]

  }

  tags = var.tags
}

# Dedicated service policy for the Function App Event Hubs trigger.
# It can consume cloud-side events without registry or device permissions.
resource "azurerm_iothub_shared_access_policy" "function_event_reader" {
  name                = "function-event-reader"
  resource_group_name = var.resource_group_name
  iothub_name         = azurerm_iothub.iot_hub.name

  service_connect = true
}

resource "azurerm_iothub_consumer_group" "function" {
  name                   = "func-telemetry"
  iothub_name            = azurerm_iothub.iot_hub.name
  eventhub_endpoint_name = "events"
  resource_group_name    = azurerm_iothub.iot_hub.resource_group_name
}
