
resource "azurerm_service_plan" "function" {
  name                = var.function_plan_name
  resource_group_name = var.resource_group_name
  location            = var.location

  os_type  = "Linux"
  sku_name = "FC1"

  tags = var.tags
}

resource "azurerm_function_app_flex_consumption" "function" {
  name                = var.function_app_name
  resource_group_name = var.resource_group_name
  location            = var.location
  service_plan_id     = azurerm_service_plan.function.id
  https_only          = true

  # Flex Consumption deployment storage
  storage_container_type      = "blobContainer"
  storage_container_endpoint  = var.storage_container_endpoint
  storage_authentication_type = "SystemAssignedIdentity"

  virtual_network_subnet_id = var.virtual_network_subnet_id

  # Runtime
  runtime_name    = "python"
  runtime_version = "3.12"

  maximum_instance_count = var.maximum_instance_count
  instance_memory_in_mb  = 2048

  # System-assigned managed identity
  identity {
    type = "SystemAssigned"
  }

  site_config {
    application_insights_connection_string = var.application_insights_connection_string
  }

  # Application settings
  app_settings = {
    "AzureWebJobsFeatureFlags" = "EnableWorkerIndexing"

    # Runtime storage using managed identity
    "AzureWebJobsStorage__accountName" = var.storage_account_name
    "AzureWebJobsStorage__credential"  = "managedidentity"

    # IoT Hub Event Hubs trigger
    "IOT_HUB_EVENT_HUB_NAME" = var.iot_hub_event_hub_name
    "IoTHubEventConnection"  = "@Microsoft.KeyVault(SecretUri=${var.keyvault_uri}secrets/IoTHubEventConnection/)"

    # PostgreSQL connection
    "POSTGRESQL_CONNECTION_STRING" = "@Microsoft.KeyVault(SecretUri=${var.keyvault_uri}secrets/PostgreSQLConnectionString/)"

    # Application Insights authentication
    "APPLICATIONINSIGHTS_AUTHENTICATION_STRING" = "Authorization=AAD"
  }

  webdeploy_publish_basic_authentication_enabled = false

  tags = var.tags

  lifecycle {
    ignore_changes = [
      tags["hidden-link: /app-insights-resource-id"]
    ]
  }
}
