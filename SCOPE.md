# SCOPE — terraform-azurerm-network-interface

## Design intent
Manages an Azure Network Interface (NIC). The single resource `azurerm_network_interface` is named `this`. The NIC's `ip_configuration` is an inline provider block; this suite exposes it as a typed list of objects (`ip_configurations`) so a malformed entry fails at parse time rather than during an apply. Secure by default: the empty-shaped call — identity plus one private IP configuration — yields a private NIC with no public IP, no IP forwarding, and no accelerated networking, and every relaxation is an explicit caller opt-in. This is a standalone primitive; cross-cutting concerns (diagnostics, NSG association, load-balancer/backend-pool membership) are composed from sibling modules and consumed by `id`.

## In scope
- `azurerm_network_interface` — a single resource named `this`, including its inline `ip_configuration` blocks rendered from the `ip_configurations` list.

## 🔑 Required Azure RBAC Roles / Permissions
- `Network Contributor` on the target resource group, **or** a custom role granting
  `Microsoft.Network/networkInterfaces/*` scoped to the resource group.
- When an `ip_configuration` references a subnet or a public IP owned elsewhere, the caller's identity also
  needs `Microsoft.Network/virtualNetworks/subnets/join/action` on that subnet and
  `Microsoft.Network/publicIPAddresses/join/action` on that public IP (both included in `Network Contributor`).

## Azure Prerequisites
- An existing resource group in a supported US Azure region.
- The `Microsoft.Network` resource provider registered on the target subscription.
- Any referenced subnet (`subnet_id`) and public IP (`public_ip_address_id`) already exist; their IDs are inputs.
- The caller configures the `provider "azurerm" { features {} }` block, auth, and subscription; the module declares none of these.

## Emits
| Output | Description | Consumed by |
|---|---|---|
| `id` | Network Interface Resource ID (first) | VM / VMSS modules (`network_interface_ids`), NSG associations, LB backend pools |
| `name` | Network Interface name | diagnostics / tagging conventions |
| `location` | Azure region, in the canonical form Azure uses. | compositions placing dependent resources |
| `private_ip_address` | Primary private IP | DNS records, allow-lists, documentation |
| `private_ip_addresses` | All private IPs on the NIC | multi-config topologies |
| `applied_dns_servers` | DNS servers actually applied | troubleshooting, documentation |
| `mac_address` | MAC address once attached | inventory / compliance |
| `internal_domain_name_suffix` | Internal DNS suffix within the VNet | intra-VNet name resolution |
| `virtual_machine_id` | Attached VM ID, if any | ownership / drift checks |

> No plaintext secret is emitted; a NIC exposes none. Any unavoidable secret output elsewhere in the suite is marked `sensitive = true`.

## Provider gotchas
- `name`, `resource_group_name`, `location`, and `edge_zone` are force-new — changing any of them replaces the Network Interface (confirmed against the live provider schema).
- At least one `ip_configuration` is mandatory; the `ip_configurations` list enforces this with a length validation.
- `private_ip_address_allocation = "Static"` requires a `private_ip_address`; `"Dynamic"` ignores any supplied address and lets Azure assign one at creation.
- `subnet_id` is required when `private_ip_address_version` is `IPv4`; an IPv6 configuration is typically paired with an IPv4 configuration on the same NIC.
- When multiple `ip_configurations` are supplied, exactly one must have `primary = true`.
- Accelerated networking succeeds only on supported VM sizes and cluster hardware; enabling it on an unsupported target fails at attachment, not at NIC creation.
- Associating an NSG is a separate resource (`azurerm_network_interface_security_group_association`) owned by a sibling module — it is not an argument on the NIC.
- The provider will not initialize without a caller-side `features {}` block; that belongs to the root module, not here.

## Design decisions
- Per this module suite's single-primary-resource convention, the resource is named `this`.
- Per this suite's convention of making the type the contract, the repeating `ip_configuration` block is a typed `list(object(...))` with `validation {}` on its closed enums (`private_ip_address_allocation`, `private_ip_address_version`).
- Per this suite's secure-by-default convention, the empty-shaped call produces a private NIC; each relaxation (a public IP, IP forwarding, accelerated networking, preview auxiliary modes) is an explicit caller opt-out.
- These are this module suite's conventions; all argument facts are confirmed against the live provider schema.
