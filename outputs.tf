output "id" {
  description = "The Azure Resource ID of the Network Interface."
  value       = azurerm_network_interface.this.id
}

output "name" {
  description = "The name of the Network Interface."
  value       = azurerm_network_interface.this.name
}


output "location" {
  description = "Azure region the resource is deployed in, in the canonical form Azure uses. Read from the resource rather than echoed back from var.location: the provider normalises region names, so a caller writing East US and a caller writing eastus both get eastus here. Emitted so a composition can place dependent resources in the same region without re-deriving it."
  value       = azurerm_network_interface.this.location
}
output "private_ip_address" {
  description = "The primary private IP address assigned to the Network Interface."
  value       = azurerm_network_interface.this.private_ip_address
}

output "private_ip_addresses" {
  description = "The list of private IP addresses assigned to the Network Interface."
  value       = azurerm_network_interface.this.private_ip_addresses
}

output "applied_dns_servers" {
  description = "The DNS servers actually applied to the Network Interface (custom values, or the VNet-inherited set)."
  value       = azurerm_network_interface.this.applied_dns_servers
}

output "mac_address" {
  description = "The MAC address assigned to the Network Interface once attached."
  value       = azurerm_network_interface.this.mac_address
}

output "internal_domain_name_suffix" {
  description = "The internal domain name suffix resolvable within the Virtual Network."
  value       = azurerm_network_interface.this.internal_domain_name_suffix
}

output "virtual_machine_id" {
  description = "The ID of the Virtual Machine the Network Interface is attached to, if any."
  value       = azurerm_network_interface.this.virtual_machine_id
}

output "resource_group_name" {
  description = "The resource group containing the NIC. Force-new. Note the NIC need not share it with the subnet it binds to or the virtual machine that attaches it - all three routinely differ. What it MUST share with the subnet is the region."
  value       = azurerm_network_interface.this.resource_group_name
}

output "ip_configuration_count" {
  description = "How many IP configurations the NIC carries. Emitted because the count changes the rules: with two or more, exactly one must be marked primary - the provider raises that from its expand function, which means at apply, and this module now checks it at validate."
  value       = length(azurerm_network_interface.this.ip_configuration)
}

output "is_publicly_exposed" {
  description = <<-EOT
    True when any IP configuration has a public IP associated - which is the
    deliberate act of making this interface reachable from the internet.

    Emitted as a single boolean because the answer is otherwise buried in a list
    of configuration objects, and because it is the question a security review
    asks first. The module's default produces false: no `public_ip_address_id`
    anywhere means a fully private NIC.

    It is not the whole exposure picture. A network security group, applied to
    the subnet or to this NIC by a sibling module, governs what may actually
    reach it - and a NIC with a public IP and a deny-all NSG is not exposed,
    while a NIC without one can still be reached through a load balancer.
  EOT
  value = length([
    for c in var.ip_configurations : c
    if c.public_ip_address_id != null
  ]) > 0
}

output "has_static_private_ip" {
  description = "True when any IP configuration pins a static private address. A static address is what other systems can safely reference by IP - and is also what makes a NIC awkward to move, because the address is reserved from the subnet and must be free at the destination. Dynamic addresses, the default, are stable while the NIC exists but are not guaranteed across a replacement."
  value = length([
    for c in var.ip_configurations : c
    if c.private_ip_address_allocation == "Static"
  ]) > 0
}

output "accelerated_networking_enabled" {
  description = "Whether SR-IOV is enabled on the interface. Read from the resource. Note the constraint is not checked here: it is supported only on particular VM sizes and cluster hardware, so an unsupported combination creates the NIC cleanly and fails when a virtual machine attaches it - naming the VM, not this resource."
  value       = azurerm_network_interface.this.accelerated_networking_enabled
}

output "ip_forwarding_enabled" {
  description = "Whether the interface forwards traffic not addressed to itself. False by default. Stated positively: this reports that forwarding is permitted, which is what a network virtual appliance needs and what an ordinary workload should not have. Enabling it is only half an NVA setup - a route table must also point traffic at this NIC's address."
  value       = azurerm_network_interface.this.ip_forwarding_enabled
}

output "uses_custom_dns" {
  description = "True when this interface overrides the virtual network's DNS. The override REPLACES the VNet's servers rather than appending to them, so a NIC pointed only at an on-premises resolver loses Azure-provided DNS - and with it private-endpoint, internal-name and *.internal.cloudapp.net resolution. Compare with `applied_dns_servers`, which reports what the interface actually ended up using."
  value       = length(azurerm_network_interface.this.dns_servers) > 0
}

output "a_nic_outlives_its_virtual_machine" {
  description = <<-EOT
    Constant true, and the reason NICs accumulate.

    Deleting a virtual machine does NOT delete its network interface. The NIC
    remains, keeps its private IP reserved out of the subnet's range, keeps
    accruing no cost but consuming address space, and carries no reference back
    to the machine it was built for once `virtual_machine_id` empties.

    Where the NIC and the VM are managed by the same configuration Terraform
    removes both. Where the VM was created elsewhere - by a scale set, by hand,
    by a different state file - the NIC is left behind, and a subnet that
    mysteriously runs out of addresses is usually this.

    Tag them. It is the only place ownership can be recorded.
  EOT
  value       = true
}

output "replacing_this_nic_requires_stopping_the_vm" {
  description = <<-EOT
    Constant true. `name`, `resource_group_name`, `location` and `edge_zone` are
    force-new, and Azure will not delete a network interface that is still
    attached to a virtual machine.

    So a plan that replaces this NIC cannot complete while the VM is running:
    the destroy half fails, and what looked like a rename becomes an outage
    negotiation. Detaching means deallocating the machine.

    Nothing in the plan says this. It reports "must be replaced" exactly as it
    would for a standalone resource, and the dependency that makes it expensive
    lives on the virtual machine, which may be in another module or another
    state file entirely.
  EOT
  value       = true
}
