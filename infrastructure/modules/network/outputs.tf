output "virtual_network_id" {
  description = "Resource ID of the Industrial Cloud virtual network."
  value       = azurerm_virtual_network.industrial.id
}

output "virtual_network_name" {
  description = "Name of the Industrial Cloud virtual network."
  value       = azurerm_virtual_network.industrial.name
}

output "function_subnet_id" {
  description = "Subnet ID used by Azure Functions Flex Consumption VNet integration."
  value       = azurerm_subnet.function_integration.id
}

output "postgresql_subnet_id" {
  description = "Delegated subnet ID used by PostgreSQL Flexible Server."
  value       = azurerm_subnet.postgresql.id
}

output "postgresql_private_dns_zone_id" {
  description = "Private DNS zone ID used by PostgreSQL Flexible Server."
  value       = azurerm_private_dns_zone.postgresql.id
}

output "private_endpoint_subnet_id" {
  description = "Subnet ID used for private endpoints."
  value       = azurerm_subnet.private_endpoints.id
}

output "keyvault_private_dns_zone_id" {
  description = "Private DNS zone ID used by Azure Key Vault Private Endpoint."
  value       = azurerm_private_dns_zone.keyvault.id
}
