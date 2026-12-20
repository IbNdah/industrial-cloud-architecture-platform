resource "azurerm_virtual_network" "industrial" {
  name                = var.virtual_network_name
  resource_group_name = var.resource_group_name
  location            = var.location
  address_space       = var.address_space

  tags = var.tags
}

resource "azurerm_subnet" "function_integration" {
  name                 = var.function_subnet_name
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.industrial.name
  address_prefixes     = var.function_subnet_prefixes

  delegation {
    name = "function-app-flex-consumption"

    service_delegation {
      name = "Microsoft.App/environments"
      actions = [
        "Microsoft.Network/virtualNetworks/subnets/join/action",
      ]
    }
  }
}

resource "azurerm_subnet" "postgresql" {
  name                 = var.postgresql_subnet_name
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.industrial.name
  address_prefixes     = var.postgresql_subnet_prefixes

  delegation {
    name = "postgresql-flexible-server"

    service_delegation {
      name = "Microsoft.DBforPostgreSQL/flexibleServers"
      actions = [
        "Microsoft.Network/virtualNetworks/subnets/join/action",
      ]
    }
  }
}

resource "azurerm_subnet" "private_endpoints" {
  name                 = var.private_endpoint_subnet_name
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.industrial.name
  address_prefixes     = var.private_endpoint_subnet_prefixes
}

resource "azurerm_private_dns_zone" "postgresql" {
  name                = var.postgresql_private_dns_zone_name
  resource_group_name = var.resource_group_name

  tags = var.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "postgresql" {
  name                  = "${var.virtual_network_name}-postgresql-dns"
  resource_group_name   = var.resource_group_name
  private_dns_zone_name = azurerm_private_dns_zone.postgresql.name
  virtual_network_id    = azurerm_virtual_network.industrial.id
  registration_enabled  = false

  tags = var.tags
}

# Private DNS zone for Azure Key Vault Private Endpoint.
resource "azurerm_private_dns_zone" "keyvault" {
  name                = "privatelink.vaultcore.azure.net"
  resource_group_name = var.resource_group_name

  tags = var.tags
}

# Link the Key Vault private DNS zone to the Industrial Cloud VNet.
resource "azurerm_private_dns_zone_virtual_network_link" "keyvault" {
  name                  = "${var.virtual_network_name}-keyvault-dns"
  resource_group_name   = var.resource_group_name
  private_dns_zone_name = azurerm_private_dns_zone.keyvault.name
  virtual_network_id    = azurerm_virtual_network.industrial.id
  registration_enabled  = false

  tags = var.tags
}
