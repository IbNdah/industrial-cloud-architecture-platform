
# Resource Group
resource "azurerm_resource_group" "industrial" {
  name     = var.resource_group_name
  location = var.location
  tags     = var.tags
}

# Current Azure subscription and tenant context.
data "azurerm_client_config" "current" {}

# Azure IoT Hub F1
module "iot_hub" {
  source = "../../modules/iot_hub"

  iot_hub_name        = var.iot_hub_name
  resource_group_name = azurerm_resource_group.industrial.name
  location            = azurerm_resource_group.industrial.location
  sku_name            = "F1"
  tags                = var.tags
}

# Storage Account
module "storage_account" {
  source = "../../modules/storage_account"

  storage_account_name = var.storage_account_name
  resource_group_name  = azurerm_resource_group.industrial.name
  location             = azurerm_resource_group.industrial.location
  tags                 = var.tags
}

# Key Vault
module "keyvault" {
  source = "../../modules/keyvault"

  keyvault_name        = var.keyvault_name
  resource_group_name  = azurerm_resource_group.industrial.name
  location             = azurerm_resource_group.industrial.location
  tenant_id            = data.azurerm_client_config.current.tenant_id
  allowed_ip_addresses = var.allowed_ip_addresses

  tags = var.tags
}

# Monitoring
module "monitoring" {
  source = "../../modules/monitoring"

  application_insights_name    = var.application_insights_name
  log_analytics_workspace_name = var.log_analytics_workspace_name
  resource_group_name          = azurerm_resource_group.industrial.name
  location                     = azurerm_resource_group.industrial.location
  tags                         = var.tags
}

# Network
module "network" {
  source = "../../modules/network"

  virtual_network_name = var.virtual_network_name
  resource_group_name  = azurerm_resource_group.industrial.name
  location             = azurerm_resource_group.industrial.location
  tags                 = var.tags
}

# PostgreSQL
module "postgresql" {
  source = "../../modules/postgresql"

  server_name            = var.postgresql_server_name
  database_name          = var.postgresql_database_name
  resource_group_name    = azurerm_resource_group.industrial.name
  location               = azurerm_resource_group.industrial.location
  administrator_login    = var.postgresql_admin_login
  administrator_password = var.postgresql_admin_password

  tenant_id                  = data.azurerm_client_config.current.tenant_id
  entra_admin_object_id      = var.postgresql_entra_admin_object_id
  entra_admin_principal_name = var.postgresql_entra_admin_principal_name
  entra_admin_principal_type = var.postgresql_entra_admin_principal_type

  delegated_subnet_id = module.network.postgresql_subnet_id
  private_dns_zone_id = module.network.postgresql_private_dns_zone_id
  tags                = var.tags
}


# Private Endpoint for Azure Key Vault.
resource "azurerm_private_endpoint" "keyvault" {
  name                = "${var.keyvault_name}-pe"
  location            = azurerm_resource_group.industrial.location
  resource_group_name = azurerm_resource_group.industrial.name
  subnet_id           = module.network.private_endpoint_subnet_id

  private_service_connection {
    name                           = "${var.keyvault_name}-psc"
    private_connection_resource_id = module.keyvault.keyvault_id
    subresource_names              = ["vault"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name = "keyvault-dns-zone-group"

    private_dns_zone_ids = [
      module.network.keyvault_private_dns_zone_id
    ]
  }

  depends_on = [
    module.network
  ]
  tags = var.tags
}

# Store the IoT Hub Event Hubs connection string in Key Vault.
resource "azurerm_key_vault_secret" "iot_hub_event_connection" {
  name         = "IoTHubEventConnection"
  value        = module.iot_hub.event_hub_connection_string
  key_vault_id = module.keyvault.keyvault_id

  depends_on = [
    azurerm_private_endpoint.keyvault
  ]
}

# Store the PostgreSQL connection string in Key Vault.
resource "azurerm_key_vault_secret" "postgresql_connection_string" {
  name         = "PostgreSQLConnectionString"
  key_vault_id = module.keyvault.keyvault_id

  value = "postgresql://${var.postgresql_admin_login}:${urlencode(var.postgresql_admin_password)}@${module.postgresql.server_fqdn}:5432/${var.postgresql_database_name}?sslmode=require"

  content_type = "PostgreSQL connection string for the Industrial Cloud Function App"

  depends_on = [
    azurerm_private_endpoint.keyvault
  ]
}
