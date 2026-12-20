resource "azurerm_key_vault" "keyvault" {
  name                = var.keyvault_name
  location            = var.location
  resource_group_name = var.resource_group_name

  tenant_id = var.tenant_id
  sku_name  = "standard"

  rbac_authorization_enabled = true
  soft_delete_retention_days = 7
  purge_protection_enabled   = true

  # Allow public access temporarily. Network restrictions will be configured separately.
  public_network_access_enabled = true

  # Configure network access rules to allow only specified IP addresses
  network_acls {
    bypass         = "None"
    default_action = "Deny"
    ip_rules       = var.allowed_ip_addresses
  }

  tags = var.tags
}
