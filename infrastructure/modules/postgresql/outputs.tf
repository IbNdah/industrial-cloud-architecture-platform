output "server_id" {
  description = "Resource ID of PostgreSQL Flexible Server."
  value       = azurerm_postgresql_flexible_server.industrial.id
}

output "server_name" {
  description = "Name of PostgreSQL Flexible Server."
  value       = azurerm_postgresql_flexible_server.industrial.name
}

output "server_fqdn" {
  description = "Private FQDN of PostgreSQL Flexible Server."
  value       = azurerm_postgresql_flexible_server.industrial.fqdn
}

output "database_name" {
  description = "Name of the application database."
  value       = azurerm_postgresql_flexible_server_database.industrial.name
}

output "administrator_login" {
  description = "PostgreSQL administrator login."
  value       = var.administrator_login
}
