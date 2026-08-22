# ☁️ Azure **Network Interface** Terraform Module

> Provisions a single Azure Network Interface (NIC) with one or more typed IP configurations, secure by default, targeting `hashicorp/azurerm ~> 4.0`.

[![Terraform](https://img.shields.io/badge/Terraform-%3E%3D%201.12.0-7B42BC?logo=terraform&logoColor=white)](https://developer.hashicorp.com/terraform)
[![azurerm](https://img.shields.io/badge/azurerm-~%3E%204.0-0078D4?logo=microsoftazure&logoColor=white)](https://registry.terraform.io/providers/hashicorp/azurerm/latest)
[![Module](https://img.shields.io/badge/module-v1.0.0-1F6FEB)](https://github.com/microsoftexpert/terraform-azurerm-network-interface)
[![Type](https://img.shields.io/badge/type-standalone-8957E5)](#-what-this-module-builds)
[![Resources](https://img.shields.io/badge/resources-1-2E7D32)](#-what-this-module-builds)

---

## 🧩 Overview

- 🖧 Creates one `azurerm_network_interface` (the keystone `this`) in an existing resource group and region.
- 🧩 Renders one or more `ip_configuration` blocks from a typed `ip_configurations` list — dynamic or static private IPs, IPv4 or IPv6.
- 🔒 Defaults to a **private** NIC: no public IP, no IP forwarding, no accelerated networking, DNS inherited from the Virtual Network.
- 🌐 Lets the caller opt into a public IP, custom DNS servers, accelerated networking, IP forwarding, edge zones, and the preview auxiliary high-performance modes — each only when explicitly typed.
- 📤 Emits the NIC `id` first for direct wiring into Virtual Machine, VMSS, NSG-association, and load-balancer backend-pool modules.

> 💡 **Why it matters:** the NIC is the join point between a subnet, an optional public IP, and a compute resource. Getting its defaults wrong is how a workload ends up unintentionally reachable from the internet or unable to route. This module makes the private, subnet-bound configuration the effortless path and forces every exposure to be an explicit, reviewable opt-in.

## ❤️ Support this project

If this module saves you time, please consider supporting it:

- ⭐ **Star** the repository on GitHub.
- 🤝 **Connect** on LinkedIn: [linkedin.com/in/microsoftexpert](https://linkedin.com/in/microsoftexpert)
- ☕ **Buy me a coffee**: [buymeacoffee.com/microsoftexpert](https://buymeacoffee.com/microsoftexpert)

## 🗺️ Where this fits in the family

The Network Interface is a downstream primitive: it consumes a resource group, a subnet, and (optionally) a public IP, and it feeds Virtual Machine and scale-set modules that attach it.

```mermaid
flowchart TD
  RG["terraform-azurerm-resource-group"]
  VNET["terraform-azurerm-virtual-network"]
  PIP["terraform-azurerm-public-ip"]
  NIC["terraform-azurerm-network-interface"]
  VM["terraform-azurerm-linux-virtual-machine"]
  VMW["terraform-azurerm-windows-virtual-machine"]
  RG -->|"resource_group_name + location"| NIC
  VNET -->|"subnet_id"| NIC
  PIP -->|"public_ip_address_id (optional)"| NIC
  NIC -->|"network_interface_ids"| VM
  NIC -->|"network_interface_ids"| VMW
  classDef module fill:#0078D4,color:#fff,stroke:#004578,stroke-width:1px;
  classDef keystone fill:#004578,color:#fff,stroke:#002a44,stroke-width:1px;
  classDef neutral fill:#EEF3F8,color:#12324a,stroke:#b9c7d6,stroke-width:1px;
  class NIC module;
  class VM,VMW keystone;
  class RG,VNET,PIP neutral;
```

## 🧬 What this module builds

A single keystone resource fed by identity inputs and one or more IP configurations, emitting the identity and network attributes downstream consumers need.

```mermaid
flowchart LR
  RG["resource_group_name"]
  LOC["location"]
  IPC["ip_configurations[]"]
  SUB["subnet_id (per config)"]
  PUBIP["public_ip_address_id (optional)"]
  NIC["azurerm_network_interface.this"]
  OID["id"]
  ONAME["name"]
  OPIP["private_ip_address / private_ip_addresses"]
  ODNS["applied_dns_servers"]
  OMAC["mac_address"]
  RG -->|"resource group"| NIC
  LOC -->|"region"| NIC
  IPC -->|"one or more IP configs"| NIC
  SUB -->|"subnet binding"| NIC
  PUBIP -->|"opt-in public IP"| NIC
  NIC -->|"emits"| OID
  NIC -->|"emits"| ONAME
  NIC -->|"emits"| OPIP
  NIC -->|"emits"| ODNS
  NIC -->|"emits"| OMAC
  classDef module fill:#0078D4,color:#fff,stroke:#004578,stroke-width:1px;
  classDef keystone fill:#004578,color:#fff,stroke:#002a44,stroke-width:1px;
  classDef neutral fill:#EEF3F8,color:#12324a,stroke:#b9c7d6,stroke-width:1px;
  class NIC keystone;
  class RG,LOC,IPC,SUB,PUBIP,OID,ONAME,OPIP,ODNS,OMAC neutral;
```

**Resource inventory**

| Resource | Name | Cardinality | Role |
|---|---|---|---|
| `azurerm_network_interface` | `this` | 1 | The keystone NIC, with inline `ip_configuration` blocks rendered from `ip_configurations`. |

## ✅ Provider / Versions

| Requirement | Value |
|---|---|
| Terraform floor | `>= 1.12.0` |
| Provider | `hashicorp/azurerm` pinned `~> 4.0` |
| Provider block | **None in this module** — the caller configures `provider "azurerm" { features {} }`, auth, and subscription. |

**Schema notes that bite**

- 🔴 **With several `ip_configurations`, exactly ONE must be primary.** The provider raises "if multiple `ip_configurations` are specified - one must be designated as `primary`" from its EXPAND function, which means at **apply**; this module now checks it at `terraform validate`.
- 🔴 **`Static` allocation requires `private_ip_address`, and supplying an address with `Dynamic` allocation SILENTLY IGNORES it** — Azure assigns one of its own choosing and the written value is discarded. Both were documented in this module's own description and enforced nowhere; both are now checked.
- 🔴 **A NIC OUTLIVES ITS VIRTUAL MACHINE.** Deleting a VM does not delete its interface: the NIC remains, keeps its private IP reserved out of the subnet's range, and loses the only reference to what it was for. A subnet that mysteriously runs out of addresses is usually this.
- 🔴 **Replacing a NIC requires stopping the attached VM.** `name`, `resource_group_name`, `location` and `edge_zone` are force-new, and Azure will not delete an interface still attached to a machine — so a plan that says "must be replaced" cannot complete while the VM runs.
- ⚠️ **`dns_servers` REPLACES the virtual network's DNS for this interface; it does not append.** A NIC pointed only at an on-premises resolver loses Azure-provided DNS, and with it private-endpoint and internal-name resolution — the symptom is a service reachable by IP and not by name. `applied_dns_servers` reports what was actually used.
- ⚠️ **`auxiliary_mode` and `auxiliary_sku` are mutually `RequiredWith`**, a constraint absent from the binary schema. Setting one alone fails at plan with a message about the field you did not touch.
- ⚠️ **Accelerated networking fails on the VIRTUAL MACHINE, not here.** It is supported only on particular VM sizes and cluster hardware, and the NIC is created cleanly regardless — the error names the VM. Changing it on an existing NIC also requires the machine to be deallocated.
- ⚠️ **`ip_forwarding_enabled` is only half an NVA setup.** Traffic must also be routed to the appliance by a route table pointing at this NIC's private address, which is a sibling module's job and invisible to any plan here. (verified against the live provider schema):

- `name`, `resource_group_name`, `location`, and `edge_zone` are **force-new** — changing any of them replaces the NIC.
- At least one `ip_configuration` is **required**; a NIC cannot exist with zero configurations.
- `private_ip_address_allocation = "Static"` requires a `private_ip_address`; `"Dynamic"` ignores any supplied address (Azure assigns one at creation).
- `subnet_id` is **required** when `private_ip_address_version = "IPv4"`.
- When multiple `ip_configurations` are supplied, exactly **one** must set `primary = true`.
- `private_ip_address`, `primary`, and `gateway_load_balancer_frontend_ip_configuration_id` are optional-and-computed — omit them and Azure fills them in.
- `auxiliary_mode` and `auxiliary_sku` are a **Preview** pair and must be set together.
- NSG association is a **separate** resource (`azurerm_network_interface_security_group_association`), not an argument on the NIC.

## 🔑 Required Azure RBAC Roles / Permissions

- `Network Contributor` on the target resource group, **or** a custom role granting `Microsoft.Network/networkInterfaces/*` scoped to the resource group.
- When an IP configuration references a subnet or public IP owned elsewhere, the caller's identity also needs `Microsoft.Network/virtualNetworks/subnets/join/action` on that subnet and `Microsoft.Network/publicIPAddresses/join/action` on that public IP (both are included in `Network Contributor`).

## Azure Prerequisites

- An existing resource group in a supported US Azure region (`eastus`, `eastus2`, `westus2`, `centralus`).
- The `Microsoft.Network` resource provider registered on the target subscription.
- Any referenced subnet (`subnet_id`) and public IP (`public_ip_address_id`) already exist — their IDs are inputs, not created here.
- The caller configures the `provider "azurerm" { features {} }` block, authentication, and subscription; this module declares none of them.

## 📁 Module Structure

```text
terraform-azurerm-network-interface/
├── providers.tf     # required_version >= 1.12.0; azurerm ~> 4.0; no provider block
├── variables.tf     # deeply-typed object() schemas; ip_configurations list; tags + timeouts tail
├── main.tf          # keystone azurerm_network_interface.this; dynamic ip_configuration + try()
├── outputs.tf       # id first, then name, then private IPs, DNS, MAC, VM id
├── README.md        # this document
├── SCOPE.md         # the cross-module contract for this module
├── LICENSE          # MIT, Copyright (c) 2026 Casey Wood
└── .gitignore       # canonical library ignore list
```

## ⚙️ Quick Start

The smallest real call: a private, dynamically-addressed NIC bound to an existing subnet.

```hcl
provider "azurerm" {
  features {}
}

module "nic" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-network-interface.git?ref=v1.0.0"

  name                = "nic-app-eastus-01"
  resource_group_name = "rg-platform-eastus"
  location            = "eastus"

  ip_configurations = [
    {
      name      = "primary"
      subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-platform-eastus/providers/Microsoft.Network/virtualNetworks/vnet-core/subnets/snet-app"
    }
  ]

  tags = {
    environment = "prod"
    owner       = "platform-team"
  }
}
```

> ℹ️ The caller owns the provider: authentication, subscription, region defaults, and the mandatory `features {}` block all live in the root module, never here.

## 🔌 Cross-Module Contract

**Consumes**

| Input | Type | Source module |
|---|---|---|
| `resource_group_name` | `string` | `terraform-azurerm-resource-group` (`name`) |
| `location` | `string` | caller / `terraform-azurerm-resource-group` (`location`) |
| `ip_configurations[*].subnet_id` | `string` | `terraform-azurerm-virtual-network` (`subnet_ids[...]`) |
| `ip_configurations[*].public_ip_address_id` | `string` | `terraform-azurerm-public-ip` (`id`) |

**Emits**

| Output | Description | Consumed by |
|---|---|---|
| `id` | NIC Resource ID (first) | VM / VMSS modules, NSG associations, LB backend pools |
| `name` | NIC name | diagnostics, tagging conventions |
| `private_ip_address` | Primary private IP | DNS records, allow-lists |
| `private_ip_addresses` | All private IPs | multi-configuration topologies |
| `applied_dns_servers` | DNS servers actually applied | troubleshooting |
| `mac_address` | MAC address once attached | inventory / compliance |
| `internal_domain_name_suffix` | Internal DNS suffix within the VNet | intra-VNet name resolution |
| `virtual_machine_id` | Attached VM ID, if any | ownership / drift checks |

## 📚 Example Library

The examples below reference existing resources by ID or name rather than creating them; this module owns only
its own resource. Those references are declared inputs:

```hcl
variable "public_ip_id" {
  description = "id of an existing public ip that these examples reference but do not create."
  type        = string
}
```

<details><summary><strong>1 · Minimal private NIC (dynamic allocation)</strong></summary>

The empty-shaped call: identity plus a single subnet-bound configuration. Azure assigns the private IP.

```hcl
module "nic" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-network-interface.git?ref=v1.0.0"

  name                = "nic-app-01"
  resource_group_name = "rg-platform-eastus"
  location            = "eastus"

  ip_configurations = [
    {
      name      = "primary"
      subnet_id = var.app_subnet_id
    }
  ]
}
```

> 🔒 No public IP, no IP forwarding, no accelerated networking — this is a fully private NIC.

</details>

<details><summary><strong>2 · Static private IP</strong></summary>

Pin a known address for a workload that other systems reference by IP.

```hcl
module "nic" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-network-interface.git?ref=v1.0.0"

  name                = "nic-db-01"
  resource_group_name = "rg-data-eastus"
  location            = "eastus"

  ip_configurations = [
    {
      name                          = "primary"
      subnet_id                     = var.data_subnet_id
      private_ip_address_allocation = "Static"
      private_ip_address            = "10.20.4.10"
    }
  ]
}
```

> ⚠️ `Static` requires `private_ip_address`, and the address must fall inside the subnet's range and be free.

</details>

<details><summary><strong>3 · Attach a public IP (explicit exposure opt-in)</strong></summary>

Associate a standard public IP owned by a sibling module.

```hcl
module "nic" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-network-interface.git?ref=v1.0.0"

  name                = "nic-edge-01"
  resource_group_name = "rg-edge-eastus"
  location            = "eastus"

  ip_configurations = [
    {
      name                 = "primary"
      subnet_id            = var.edge_subnet_id
      public_ip_address_id = var.public_ip_id
    }
  ]
}
```

> ⚠️ Supplying `public_ip_address_id` is the deliberate act of making the interface reachable from the internet. Pair it with an NSG and consider whether a load balancer or Bastion is a better front door.

</details>

<details><summary><strong>4 · Accelerated networking</strong></summary>

Enable SR-IOV for latency-sensitive workloads on supported VM sizes.

```hcl
module "nic" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-network-interface.git?ref=v1.0.0"

  name                = "nic-perf-01"
  resource_group_name = "rg-compute-eastus"
  location            = "eastus"

  accelerated_networking_enabled = true

  ip_configurations = [
    {
      name      = "primary"
      subnet_id = var.compute_subnet_id
    }
  ]
}
```

> ℹ️ Accelerated networking succeeds only on supported VM sizes and cluster hardware; on an unsupported target the failure surfaces when the VM attaches the NIC, not at NIC creation.

</details>

<details><summary><strong>5 · IP forwarding for a network virtual appliance</strong></summary>

Let the interface forward traffic not addressed to itself — required for routers, firewalls, and NVAs.

```hcl
module "nic" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-network-interface.git?ref=v1.0.0"

  name                = "nic-nva-01"
  resource_group_name = "rg-network-eastus"
  location            = "eastus"

  ip_forwarding_enabled = true

  ip_configurations = [
    {
      name      = "primary"
      subnet_id = var.transit_subnet_id
    }
  ]
}
```

> 🔒 `ip_forwarding_enabled` defaults to `false`. Enable it only for appliances that genuinely route traffic; a general workload should leave it off.

</details>

<details><summary><strong>6 · Custom DNS servers</strong></summary>

Override the VNet DNS for this interface only.

```hcl
module "nic" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-network-interface.git?ref=v1.0.0"

  name                = "nic-app-dns-01"
  resource_group_name = "rg-platform-eastus"
  location            = "eastus"

  dns_servers = ["10.0.0.4", "10.0.0.5"]

  ip_configurations = [
    {
      name      = "primary"
      subnet_id = var.app_subnet_id
    }
  ]
}
```

> ℹ️ Leave `dns_servers` empty (the default) to inherit the Virtual Network's DNS — the preferred behavior for most workloads.

</details>

<details><summary><strong>7 · Internal DNS name label</strong></summary>

Assign a relative internal DNS name for intra-VNet resolution.

```hcl
module "nic" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-network-interface.git?ref=v1.0.0"

  name                = "nic-app-02"
  resource_group_name = "rg-platform-eastus"
  location            = "eastus"

  internal_dns_name_label = "app02"

  ip_configurations = [
    {
      name      = "primary"
      subnet_id = var.app_subnet_id
    }
  ]
}
```

> 💡 The resulting name is resolvable by other VMs in the same Virtual Network via `internal_domain_name_suffix`.

</details>

<details><summary><strong>8 · Dual-stack (IPv4 + IPv6)</strong></summary>

Two configurations on one NIC: a primary IPv4 and a secondary IPv6.

```hcl
module "nic" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-network-interface.git?ref=v1.0.0"

  name                = "nic-dualstack-01"
  resource_group_name = "rg-platform-eastus"
  location            = "eastus"

  ip_configurations = [
    {
      name                       = "ipv4"
      subnet_id                  = var.dualstack_subnet_id
      private_ip_address_version = "IPv4"
      primary                    = true
    },
    {
      name                       = "ipv6"
      private_ip_address_version = "IPv6"
    }
  ]
}
```

> ⚠️ `subnet_id` is required on the IPv4 configuration; the subnet must itself carry an IPv6 prefix for the IPv6 configuration to bind.

</details>

<details><summary><strong>9 · Multiple IPv4 configurations with an explicit primary</strong></summary>

Several private IPs on one interface, one flagged primary.

```hcl
module "nic" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-network-interface.git?ref=v1.0.0"

  name                = "nic-multi-01"
  resource_group_name = "rg-platform-eastus"
  location            = "eastus"

  ip_configurations = [
    {
      name                          = "primary"
      subnet_id                     = var.app_subnet_id
      private_ip_address_allocation = "Static"
      private_ip_address            = "10.20.4.20"
      primary                       = true
    },
    {
      name                          = "secondary"
      subnet_id                     = var.app_subnet_id
      private_ip_address_allocation = "Static"
      private_ip_address            = "10.20.4.21"
    }
  ]
}
```

> ⚠️ Exactly one configuration must set `primary = true` when multiple are present, or the apply is rejected.

</details>

<details><summary><strong>10 · Gateway load balancer chaining</strong></summary>

Chain the interface to a Gateway SKU load balancer frontend for transparent inspection.

```hcl
module "nic" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-network-interface.git?ref=v1.0.0"

  name                = "nic-inspect-01"
  resource_group_name = "rg-network-eastus"
  location            = "eastus"

  ip_configurations = [
    {
      name                                               = "primary"
      subnet_id                                          = var.inspect_subnet_id
      gateway_load_balancer_frontend_ip_configuration_id = var.gwlb_frontend_ip_config_id
    }
  ]
}
```

> 💡 Gateway load balancer chaining is how bump-in-the-wire appliances inspect traffic without changing the data path's addressing.

</details>

<details><summary><strong>11 · Auxiliary high-performance mode (Preview)</strong></summary>

Enable the network high-performance feature for a Network Virtual Appliance.

```hcl
module "nic" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-network-interface.git?ref=v1.0.0"

  name                = "nic-nva-perf-01"
  resource_group_name = "rg-network-eastus"
  location            = "eastus"

  auxiliary_mode = "AcceleratedConnections"
  auxiliary_sku  = "A2"

  ip_configurations = [
    {
      name      = "primary"
      subnet_id = var.transit_subnet_id
    }
  ]
}
```

> ⚠️ `auxiliary_mode` and `auxiliary_sku` are a Preview pair and must be set together; enable the Azure preview and confirm the prerequisites before using them.

</details>

<details><summary><strong>12 · Edge zone placement</strong></summary>

Place the interface in an Azure Edge Zone.

```hcl
module "nic" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-network-interface.git?ref=v1.0.0"

  name                = "nic-edgezone-01"
  resource_group_name = "rg-edge-eastus"
  location            = "eastus"
  edge_zone           = "microsoftlosangeles1"

  ip_configurations = [
    {
      name      = "primary"
      subnet_id = var.edge_subnet_id
    }
  ]
}
```

> ⚠️ `edge_zone` is force-new — changing it replaces the NIC. The edge zone must be available in the chosen region.

</details>

<details><summary><strong>13 · Tags and custom timeouts</strong></summary>

Apply governance tags and lengthen operation timeouts.

```hcl
module "nic" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-network-interface.git?ref=v1.0.0"

  name                = "nic-tagged-01"
  resource_group_name = "rg-platform-eastus"
  location            = "eastus"

  ip_configurations = [
    {
      name      = "primary"
      subnet_id = var.app_subnet_id
    }
  ]

  tags = {
    environment = "prod"
    cost_center = "1042"
    owner       = "platform-team"
  }

  timeouts = {
    create = "30m"
    delete = "30m"
  }
}
```

> ℹ️ Any timeout field left unset falls back to the provider default for that operation.

</details>

<details><summary><strong>14 · Many NICs with <code>for_each</code></strong></summary>

Instantiate the module once per entry in a keyed map — stable keys mean adding or removing one NIC never re-indexes the rest.

```hcl
variable "nics" {
  type = map(object({
    subnet_id = string
    static_ip = optional(string)
  }))
}

module "nic" {
  source   = "git::https://github.com/microsoftexpert/terraform-azurerm-network-interface.git?ref=v1.0.0"
  for_each = var.nics

  name                = "nic-${each.key}"
  resource_group_name = "rg-platform-eastus"
  location            = "eastus"

  ip_configurations = [
    {
      name                          = "primary"
      subnet_id                     = each.value.subnet_id
      private_ip_address_allocation = each.value.static_ip == null ? "Dynamic" : "Static"
      private_ip_address            = each.value.static_ip
    }
  ]
}
```

> 💡 Keying the map by a stable name (not an index) keeps the plan diff minimal when the set changes.

</details>

<details><summary><strong>15 · 🏗️ End-to-end composition</strong></summary>

Wire sibling module outputs into the NIC, then attach the NIC to a Virtual Machine.

```hcl
provider "azurerm" {
  features {}
}

module "resource_group" {
  source   = "git::https://github.com/microsoftexpert/terraform-azurerm-resource-group.git?ref=v1.0.0"
  name     = "rg-platform-eastus"
  location = "eastus"
}

module "network" {
  source              = "git::https://github.com/microsoftexpert/terraform-azurerm-virtual-network.git?ref=v1.0.0"
  name                = "vnet-core"
  resource_group_name = module.resource_group.name
  location            = module.resource_group.location
  address_space       = ["10.20.0.0/16"]

  subnets = {
    app = {
      name             = "snet-app"
      address_prefixes = ["10.20.4.0/24"]
    }
  }
}

module "nic" {
  source              = "git::https://github.com/microsoftexpert/terraform-azurerm-network-interface.git?ref=v1.0.0"
  name                = "nic-app-01"
  resource_group_name = module.resource_group.name
  location            = module.resource_group.location

  ip_configurations = [
    {
      name      = "primary"
      subnet_id = module.network.subnet_ids["app"]
    }
  ]

  tags = {
    environment = "prod"
    owner       = "platform-team"
  }
}

module "nic_vm" {
  source              = "git::https://github.com/microsoftexpert/terraform-azurerm-network-interface.git?ref=v1.0.0"
  name                = "nic-vm"
  resource_group_name = module.resource_group.name
  location            = module.resource_group.location

  ip_configurations = [{
    name      = "internal"
    subnet_id = var.vm_subnet_id
  }]
}

module "vm" {
  source                = "git::https://github.com/microsoftexpert/terraform-azurerm-linux-virtual-machine.git?ref=v1.0.0"

  admin_username        = "azureadmin"
  name                  = "vm-app-01"
  resource_group_name   = module.resource_group.name
  location              = module.resource_group.location
  size                  = "Standard_D2s_v5"
  network_interface_ids = [module.nic.id]
}
```

> 💡 The NIC binds to the subnet the network module emits, and its `id` becomes the VM's `network_interface_ids`. No `depends_on` is needed — the attribute references express the ordering.

</details>

## 📥 Inputs

**Identity (required)**

| Name | Type | Description |
|---|---|---|
| `name` | `string` | NIC name (force-new). |
| `resource_group_name` | `string` | Existing resource group (force-new). |
| `location` | `string` | Azure region (force-new). |

**IP configurations (required)**

| Name | Type | Description |
|---|---|---|
| `ip_configurations` | `list(object(...))` | One or more IP configurations; at least one required. |

**Behavior (optional, secure defaults)**

| Name | Type | Default | Description |
|---|---|---|---|
| `accelerated_networking_enabled` | `bool` | `false` | Enable SR-IOV (supported sizes only). |
| `ip_forwarding_enabled` | `bool` | `false` | Forward non-local traffic (NVAs only). |
| `dns_servers` | `list(string)` | `[]` | Custom DNS; empty inherits VNet DNS. |
| `internal_dns_name_label` | `string` | `null` | Relative internal DNS label. |
| `edge_zone` | `string` | `null` | Edge zone placement (force-new). |
| `auxiliary_mode` | `string` | `null` | Preview NVA high-performance mode. |
| `auxiliary_sku` | `string` | `null` | Preview NVA high-performance SKU. |
| `tags` | `map(string)` | `{}` | Tags applied to the NIC. |
| `timeouts` | `object(...)` | `null` | Create/read/update/delete timeouts. |

<details><summary><strong>Full <code>object()</code> schemas</strong></summary>

```hcl
variable "ip_configurations" {
  type = list(object({
    name                                               = string
    private_ip_address_allocation                      = optional(string, "Dynamic") # Dynamic | Static
    subnet_id                                          = optional(string)             # required for IPv4
    private_ip_address                                 = optional(string)             # required when allocation = Static
    private_ip_address_version                         = optional(string, "IPv4")     # IPv4 | IPv6
    public_ip_address_id                               = optional(string)             # opt-in public exposure
    primary                                            = optional(bool)               # exactly one true when multiple
    gateway_load_balancer_frontend_ip_configuration_id = optional(string)
  }))
}

variable "timeouts" {
  type = object({
    create = optional(string)
    read   = optional(string)
    update = optional(string)
    delete = optional(string)
  })
  default = null
}
```

Closed-set validations enforced at parse time:

- `ip_configurations` length `>= 1`.
- `private_ip_address_allocation ∈ {Dynamic, Static}`.
- `private_ip_address_version ∈ {IPv4, IPv6}`.
- `auxiliary_mode ∈ {AcceleratedConnections, Floating, MaxConnections, None}` or null.
- `auxiliary_sku ∈ {A1, A2, A4, A8, None}` or null.

</details>

## 🧾 Outputs

| Output | Description | Notes |
|---|---|---|
| `id` | NIC Resource ID | Emitted first; primary cross-module reference. |
| `name` | NIC name | |
| `location` | Azure region, in the canonical form Azure uses. | Read from the resource, not `var.location`. |
| `private_ip_address` | Primary private IP | Computed after apply. |
| `private_ip_addresses` | All private IPs | Computed; list. |
| `applied_dns_servers` | DNS servers applied | Computed; custom or VNet-inherited. |
| `mac_address` | MAC address | Computed once the NIC attaches to a VM. |
| `internal_domain_name_suffix` | Internal DNS suffix | Computed. |
| `virtual_machine_id` | Attached VM ID | Computed; empty until attached. |

> No output is a secret; a NIC exposes none.

## 🧠 Architecture Notes

- **Single keystone, no children.** This is a standalone primitive: one `azurerm_network_interface.this`. Related concerns — NSG association, load-balancer backend membership, diagnostics — are separate resources owned by sibling modules and consumed here only by `id`.
- **`ip_configuration` as a typed list.** The provider models IP configurations as repeating inline blocks. The module renders them from a `list(object(...))` via a `dynamic` block, with `try(x, null)` on every optional field so an omitted key renders as absent rather than erroring. A list (not a map) matches the provider's ordinal block semantics, where `primary` — not a key — designates the main configuration.
- **Force-new fields bite.** `name`, `resource_group_name`, `location`, and `edge_zone` all force replacement. A NIC replacement detaches and re-attaches to its VM, so plan these changes deliberately.
- **`primary` discipline.** With one configuration, leave `primary` unset. With several, mark exactly one `primary = true` — the provider rejects zero or multiple primaries.
- **Static vs Dynamic.** `Static` needs an in-range, free `private_ip_address`; `Dynamic` (the default) lets Azure assign one and ignores any address you pass. Mixing them across configurations on one NIC is allowed.
- **Attachment-time failures.** Accelerated networking and auxiliary modes validate against the VM size and hardware at attach time, not at NIC creation — a clean apply here does not guarantee a compatible VM.
- **Provider dependence.** The NIC cannot be planned in isolation without the caller's `provider "azurerm" { features {} }` block; that is expected and belongs to the root module.

## 🧱 Design Principles

The empty-shaped call produces a private NIC. Every relaxation below requires the caller to type it.

| Concern | Secure default (this module) | Opt-out (caller types it) |
|---|---|---|
| Public exposure | no `public_ip_address_id` → private NIC | set `public_ip_address_id` per configuration |
| IP forwarding | `ip_forwarding_enabled = false` | set `true` |
| Accelerated networking | `accelerated_networking_enabled = false` | set `true` (supported sizes only) |
| DNS | `dns_servers = []` → inherit VNet DNS | supply explicit servers |
| Private IP allocation | `"Dynamic"` (Azure-managed) | `"Static"` with a supplied address |
| Preview auxiliary modes | `auxiliary_mode` / `auxiliary_sku = null` (off) | set both together |

## 🚀 Runbook

```powershell
# From the module folder — offline, no backend, no cloud calls:
terraform init -backend=false
terraform validate
terraform fmt -check
```

- Pin the module with `?ref=v1.0.0` — never a branch.
- This library is plan-only during authoring; a human runs `terraform plan` / `apply` from CI against real credentials.
- Clean up the working directory (`.terraform/`) so it is never committed.

## 🧪 Testing

The offline proof gate is what this module ships against:

| Check | What it proves | What it does not |
|---|---|---|
| `terraform validate` | The configuration is internally consistent and type-correct against the pinned provider schema — every `object()` typing mistake surfaces here. | Does not call Azure. |
| `terraform fmt -check` | Canonical formatting. | Nothing about behavior. |
| `terraform plan` (human, from CI) | Real ARM reconciliation: subnet/public-IP existence, IP range validity, VM-size compatibility. | Not run during authoring. |

## 💬 Example Output

```text
Apply complete! Resources: 1 added, 0 changed, 0 destroyed.

Outputs:

id                   = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-platform-eastus/providers/Microsoft.Network/networkInterfaces/nic-app-01"
name                 = "nic-app-01"
private_ip_address   = "10.20.4.7"
private_ip_addresses = ["10.20.4.7"]
applied_dns_servers  = []
mac_address          = "00-0D-3A-1B-2C-3D"
internal_domain_name_suffix = "abcd1234.internal.cloudapp.net"
virtual_machine_id   = ""
```

## 🔍 Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `at least one ip_configuration is required` | Empty `ip_configurations` list. | Supply at least one configuration object. |
| `private_ip_address is required when allocation is Static` | `private_ip_address_allocation = "Static"` with no address. | Set `private_ip_address` to a free, in-range IP, or use `"Dynamic"`. |
| `subnet_id is required` | An IPv4 configuration without a `subnet_id`. | Provide `subnet_id` for every IPv4 configuration. |
| Plan wants to replace the NIC | A force-new field (`name`, `resource_group_name`, `location`, `edge_zone`) changed. | Confirm the change is intended; a replacement detaches the NIC from its VM. |
| `only one ip_configuration can be primary` | Zero or multiple `primary = true` across configurations. | Mark exactly one configuration `primary = true`. |
| VM create fails after NIC applies cleanly | Accelerated networking or auxiliary mode on an unsupported VM size. | Choose a supported VM size or disable the feature. |
| Provider fails to initialize | Missing caller-side `features {}` block. | Add `provider "azurerm" { features {} }` to the root module. |

## 🔗 Related Docs

- Provider resource: [`azurerm_network_interface`](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/network_interface)
- Provider data source: [`azurerm_network_interface`](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/data-sources/network_interface)
- Sibling modules: `terraform-azurerm-resource-group`, `terraform-azurerm-virtual-network`, `terraform-azurerm-public-ip`, `terraform-azurerm-network-security-group`, `terraform-azurerm-linux-virtual-machine`, `terraform-azurerm-windows-virtual-machine`
- This module's cross-module contract: [`SCOPE.md`](./SCOPE.md)

---

> 💙 *"Infrastructure as Code should be standardized, consistent, and secure."*
