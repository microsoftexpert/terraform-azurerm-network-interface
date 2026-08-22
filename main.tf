###############################################################################
# Keystone: azurerm_network_interface
#
# A thin, total renderer of variables.tf. The empty-shaped call (identity plus a
# single private IP configuration) produces a private NIC: no public IP, no IP
# forwarding, no accelerated networking, and DNS inherited from the VNet.
###############################################################################

resource "azurerm_network_interface" "this" {
  name                = var.name
  resource_group_name = var.resource_group_name
  location            = var.location

  accelerated_networking_enabled = var.accelerated_networking_enabled
  ip_forwarding_enabled          = var.ip_forwarding_enabled
  dns_servers                    = var.dns_servers
  internal_dns_name_label        = var.internal_dns_name_label
  edge_zone                      = var.edge_zone
  auxiliary_mode                 = var.auxiliary_mode
  auxiliary_sku                  = var.auxiliary_sku

  dynamic "ip_configuration" {
    for_each = var.ip_configurations
    content {
      name                                               = ip_configuration.value.name
      private_ip_address_allocation                      = ip_configuration.value.private_ip_address_allocation
      private_ip_address_version                         = try(ip_configuration.value.private_ip_address_version, null)
      subnet_id                                          = try(ip_configuration.value.subnet_id, null)
      private_ip_address                                 = try(ip_configuration.value.private_ip_address, null)
      public_ip_address_id                               = try(ip_configuration.value.public_ip_address_id, null)
      primary                                            = try(ip_configuration.value.primary, null)
      gateway_load_balancer_frontend_ip_configuration_id = try(ip_configuration.value.gateway_load_balancer_frontend_ip_configuration_id, null)
    }
  }

  tags = var.tags

  dynamic "timeouts" {
    for_each = var.timeouts != null ? [var.timeouts] : []
    content {
      create = try(timeouts.value.create, null)
      read   = try(timeouts.value.read, null)
      update = try(timeouts.value.update, null)
      delete = try(timeouts.value.delete, null)
    }
  }
}
