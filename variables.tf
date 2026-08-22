###############################################################################
# Primary identity
###############################################################################

variable "name" {
  description = <<-EOT
    Name of the Network Interface. Force-new.

    Renaming replaces the NIC - and a NIC cannot be replaced while it is
    attached to a running virtual machine, so in practice a rename means
    detaching the interface, which means stopping the VM. That is a considerably
    larger operation than the plan suggests.

    The provider applies no validation to this field. Only the unambiguous
    mistakes are caught here: surrounding whitespace, and a Resource ID pasted
    where a name belongs.
  EOT
  type        = string

  validation {
    condition     = length(trimspace(var.name)) > 0 && var.name == trimspace(var.name)
    error_message = "name must be non-empty and must not begin or end with whitespace."
  }

  validation {
    condition     = !startswith(var.name, "/")
    error_message = "name looks like a Resource ID. This argument takes the NIC's short name."
  }
}

variable "resource_group_name" {
  description = <<-EOT
    Resource group that will contain the Network Interface. This module does not
    create it; per this module suite's ownership convention a leaf module accepts
    it as a reference.

    Force-new.

    The NIC need not share a resource group with the subnet it binds to, or with
    the virtual machine that attaches it - all three routinely differ, and the
    subnet is referenced by ID precisely because it may live elsewhere. What the
    NIC MUST share with its subnet is the region.

    The checks below mirror the provider's own resource-group name rule exactly.
  EOT
  type        = string

  validation {
    condition     = length(var.resource_group_name) > 0 && length(var.resource_group_name) <= 90
    error_message = "resource_group_name must be between 1 and 90 characters."
  }

  validation {
    condition     = !endswith(var.resource_group_name, ".") && can(regex("^[-a-zA-Z0-9_.()]+$", var.resource_group_name))
    error_message = "resource_group_name may contain only alphanumeric characters, dashes, underscores, parentheses and periods, and may not end with a period."
  }
}

variable "location" {
  description = <<-EOT
    Azure region for the Network Interface. Force-new.

    IT MUST MATCH THE SUBNET'S REGION. A NIC cannot bind to a subnet in another
    region, and neither the provider nor this module can see where the subnet
    referenced by `subnet_id` actually lives - so a mismatch applies cleanly here
    and fails against Azure. Passing the virtual-network module's `location`
    output rather than typing a region removes the class of mistake entirely.

    It must also match the region of any public IP associated through
    `ip_configurations`, and of the virtual machine that eventually attaches the
    NIC.

    Both the canonical form ("eastus2") and the display form are accepted; the
    provider normalises before sending, which is why this module emits
    `location` from the created resource rather than echoing this back.
  EOT
  type        = string

  validation {
    condition     = length(trimspace(var.location)) > 0
    error_message = "location must be a non-empty Azure region, for example \"eastus2\"."
  }
}

###############################################################################
# Required child collection — IP configurations
#
# The provider models `ip_configuration` as one or more inline blocks (minimum
# one). This suite exposes it as a typed list of objects so a malformed entry is
# a parse-time type error rather than an apply-time surprise.
###############################################################################

variable "ip_configurations" {
  description = <<-EOT
    One or more IP configurations for the Network Interface. At least one is required.
    Each object:
      name                          = (Required) name of the IP configuration.
      private_ip_address_allocation = (Optional) "Dynamic" | "Static". Default "Dynamic"
                                      (Azure assigns the private IP at creation). Use
                                      "Static" only when you also set private_ip_address.
      subnet_id                     = (Optional) resource ID of the subnet this
                                      configuration binds to. Required when
                                      private_ip_address_version is "IPv4".
      private_ip_address            = (Optional) the static private IP to assign. Only
                                      honored when private_ip_address_allocation = "Static".
      private_ip_address_version    = (Optional) "IPv4" | "IPv6". Default "IPv4".
      public_ip_address_id          = (Optional) resource ID of a Public IP to associate.
                                      Omit for a private-only NIC (the secure default);
                                      supplying it is an explicit opt-in to public exposure.
      primary                       = (Optional) whether this is the primary configuration.
                                      Exactly one entry must be primary when multiple are
                                      supplied; leave null for a single-configuration NIC.
      gateway_load_balancer_frontend_ip_configuration_id = (Optional) Gateway SKU load
                                      balancer frontend IP configuration ID to chain to.
  EOT
  type = list(object({
    name                                               = string
    private_ip_address_allocation                      = optional(string, "Dynamic")
    subnet_id                                          = optional(string)
    private_ip_address                                 = optional(string)
    private_ip_address_version                         = optional(string, "IPv4")
    public_ip_address_id                               = optional(string)
    primary                                            = optional(bool)
    gateway_load_balancer_frontend_ip_configuration_id = optional(string)
  }))

  validation {
    condition     = length(var.ip_configurations) >= 1
    error_message = "ip_configurations must contain at least one entry (the provider requires one or more ip_configuration blocks)."
  }

  validation {
    condition = alltrue([
      for c in var.ip_configurations : contains(["Dynamic", "Static"], c.private_ip_address_allocation)
    ])
    error_message = "Each ip_configurations[*].private_ip_address_allocation must be one of: Dynamic, Static."
  }

  validation {
    condition = alltrue([
      for c in var.ip_configurations : contains(["IPv4", "IPv6"], c.private_ip_address_version)
    ])
    error_message = "Each ip_configurations[*].private_ip_address_version must be one of: IPv4, IPv6."
  }

  validation {
    condition = alltrue([
      for c in var.ip_configurations : length(trimspace(c.name)) > 0
    ])
    error_message = "each ip_configurations[*].name must be non-empty - the name identifies the configuration within the NIC and is how a load balancer or VM extension refers to it."
  }

  validation {
    condition = alltrue([
      for c in var.ip_configurations :
      c.private_ip_address_allocation != "Static" || c.private_ip_address != null
    ])
    error_message = "an ip_configurations entry with private_ip_address_allocation \"Static\" must also set private_ip_address. Azure rejects the combination at apply; this module catches it at validate. The address must also fall inside the subnet's range and be free, which nothing here can check."
  }

  validation {
    condition = alltrue([
      for c in var.ip_configurations :
      c.private_ip_address == null || c.private_ip_address_allocation == "Static"
    ])
    error_message = "an ip_configurations entry supplies private_ip_address with allocation \"Dynamic\", where the address is IGNORED - Azure assigns one of its own choosing and the value written here is silently discarded. Set private_ip_address_allocation = \"Static\" to make it bind."
  }

  validation {
    condition = alltrue([
      for c in var.ip_configurations :
      c.private_ip_address_version != "IPv4" || c.subnet_id != null
    ])
    error_message = "an IPv4 ip_configurations entry must set subnet_id."
  }

  validation {
    condition = (
      length(var.ip_configurations) < 2 ||
      length([for c in var.ip_configurations : c if c.primary == true]) == 1
    )
    error_message = "when several ip_configurations are supplied, EXACTLY ONE must set primary = true. The provider raises \"if multiple `ip_configurations` are specified - one must be designated as `primary`\" from its expand function, which means at APPLY; this module checks it at validate. A single-configuration NIC needs no primary flag."
  }

  validation {
    condition = alltrue([
      for c in var.ip_configurations : c.subnet_id == null ? true : can(regex("^/subscriptions/[^/]+/resourceGroups/[^/]+/providers/Microsoft[.]Network/virtualNetworks/[^/]+/subnets/[^/]+$", c.subnet_id))
    ])
    error_message = "each ip_configurations[*].subnet_id must be a full subnet Resource ID ending in /virtualNetworks/<vnet>/subnets/<subnet>. A virtual network ID on its own is the usual mistake and is a prefix of this path, so an unanchored check would accept it."
  }

  validation {
    condition = alltrue([
      for c in var.ip_configurations : c.public_ip_address_id == null ? true : can(regex("^/subscriptions/[^/]+/resourceGroups/[^/]+/providers/Microsoft[.]Network/publicIPAddresses/[^/]+$", c.public_ip_address_id))
    ])
    error_message = "each ip_configurations[*].public_ip_address_id must be a full public IP Resource ID ending in /providers/Microsoft.Network/publicIPAddresses/<name>. Note publicIPAddresses, not publicIPPrefixes - the two paths differ by one segment."
  }
}

###############################################################################
# Optional behavior — secure, locked-down defaults
###############################################################################

variable "accelerated_networking_enabled" {
  description = <<-EOT
    Whether Accelerated Networking (SR-IOV) is enabled. Defaults to false.

    It gives the interface a hardware path that bypasses the host's virtual
    switch, cutting latency and jitter and freeing CPU that would otherwise be
    spent on packet processing. For a latency-sensitive workload the difference
    is large; for most workloads it is not noticeable.

    THE FAILURE LANDS ON THE VIRTUAL MACHINE, NOT HERE. It is supported only on
    particular VM sizes and particular cluster hardware, and neither the provider
    nor this module can see which VM will eventually attach the NIC - so an
    unsupported combination creates the interface cleanly and fails when the VM
    tries to attach it, naming the VM. That is why this defaults to false: a
    caller who wants it has checked the VM size, and a caller who inherited it
    from a copied configuration has not.

    Enabling or disabling it on an existing NIC requires the attached VM to be
    STOPPED (deallocated), which the plan does not say.
  EOT
  type        = bool
  default     = false
}

variable "ip_forwarding_enabled" {
  description = <<-EOT
    Whether the Network Interface forwards IP traffic not addressed to itself.
    Defaults to **false**.

    Azure drops any packet whose destination is not one of the NIC's own
    addresses unless this is on. That is what makes a firewall, router, NAT
    instance or any other network virtual appliance work - and what makes
    enabling it on an ordinary workload a quiet weakening of the boundary,
    because the machine can then relay traffic between subnets it can reach.

    IT IS ONLY HALF OF AN NVA SETUP. Traffic still has to be SENT to the
    appliance, which is a route table pointing at this NIC's private address -
    a sibling `route-table` module's job, and invisible to any plan here. An
    appliance with forwarding enabled and no route pointing at it forwards
    nothing, and reports no error.

    Leave it false for anything that is not deliberately a network appliance.
  EOT
  type        = bool
  default     = false
}

variable "dns_servers" {
  description = <<-EOT
    DNS servers for this Network Interface only. Defaults to an empty list, which
    inherits the virtual network's DNS - the right behaviour for almost every
    workload.

    SETTING IT HERE OVERRIDES THE VNET ENTIRELY for this interface; it does not
    append. So a NIC given a custom resolver stops using the VNet's servers, and
    with them Azure-provided DNS - which is what resolves private endpoint
    records, internal names and `*.internal.cloudapp.net`. A NIC pointed only at
    an on-premises resolver commonly loses private-endpoint resolution, and the
    symptom is a service reachable by IP and not by name.

    The `applied_dns_servers` output reports what the interface actually ended
    up with, custom or inherited, which is the value to check when resolution
    behaves unexpectedly.

    Order matters: Azure tries them in the order given.
  EOT
  type        = list(string)
  default     = []

  validation {
    condition = alltrue([
      for d in var.dns_servers : can(regex("^([0-9]{1,3}[.]){3}[0-9]{1,3}$", d)) || can(regex("^[0-9a-fA-F:]+$", d))
    ])
    error_message = "each dns_servers entry must be an IP ADDRESS, not a hostname - Azure takes resolver addresses here, and a name cannot be resolved before DNS is configured."
  }

  validation {
    condition     = length(var.dns_servers) == length(distinct(var.dns_servers))
    error_message = "dns_servers must not repeat an address - a duplicate resolver adds no redundancy and hides the fact that only one distinct server is configured."
  }
}

variable "internal_dns_name_label" {
  description = <<-EOT
    Relative internal DNS name label, resolvable by other machines in the same
    virtual network. Default null - Azure assigns no internal label.

    It is a LABEL, not a fully-qualified name: Azure appends the virtual
    network's internal suffix, which the `internal_domain_name_suffix` output
    reports after apply. So a label of "app02" resolves as
    `app02.<suffix>.internal.cloudapp.net`.

    It resolves only through Azure-provided DNS, which means it stops working
    for any interface given custom `dns_servers` that do not forward to Azure's
    resolver - the two settings interact, and nothing warns about it.

    Useful for machines that other machines address by name without a private
    DNS zone. Where a stable, controllable name matters, a `private-dns-zone`
    record is the better tool: it survives the NIC being replaced, and this
    label does not.
  EOT
  type        = string
  default     = null
}

variable "edge_zone" {
  description = <<-EOT
    Edge Zone within the region - an Azure extended location, used for Azure
    public MEC and similar edge deployments. Default null, meaning the region
    proper.

    Force-new.

    Leave it null unless you are deliberately deploying to an edge site. An edge
    zone constrains what the NIC can join: the subnet and the virtual machine
    have to live in the same extended location, and most services do not support
    one at all. The provider does not check the name against the edge zones
    available to your subscription, so a typo applies as a nonexistent extended
    location and fails at apply.
  EOT
  type        = string
  default     = null
}

variable "auxiliary_mode" {
  description = <<-EOT
    Auxiliary mode for the network high-performance feature used by Network Virtual Appliances.
    Preview feature; default null (disabled). One of: AcceleratedConnections, Floating,
    MaxConnections, None. Must be set together with auxiliary_sku.
  EOT
  type        = string
  default     = null

  validation {
    condition     = var.auxiliary_mode == null ? true : contains(["AcceleratedConnections", "Floating", "MaxConnections", "None"], var.auxiliary_mode)
    error_message = "auxiliary_mode must be null or one of: AcceleratedConnections, Floating, MaxConnections, None."
  }
}

variable "auxiliary_sku" {
  description = <<-EOT
    Auxiliary SKU for the network high-performance feature used by Network Virtual Appliances.
    Preview feature; default null (disabled). One of: A1, A2, A4, A8, None. Must be set
    together with auxiliary_mode.
  EOT
  type        = string
  default     = null

  validation {
    condition     = var.auxiliary_sku == null ? true : contains(["A1", "A2", "A4", "A8", "None"], var.auxiliary_sku)
    error_message = "auxiliary_sku must be null or one of: A1, A2, A4, A8, None."
  }

  validation {
    condition     = (var.auxiliary_sku == null) == (var.auxiliary_mode == null)
    error_message = "auxiliary_mode and auxiliary_sku must be supplied TOGETHER or both omitted - the provider marks each RequiredWith the other, a constraint that appears nowhere in the binary schema. Setting one alone fails at plan with a message about the field you did not touch."
  }
}

###############################################################################
# Universal tail — tags + timeouts
###############################################################################

variable "tags" {
  description = <<-EOT
    Tags applied to the Network Interface.

    Updates in place - most of this resource does, but the name, resource group,
    location and edge zone are force-new, and replacing a NIC attached to a
    running virtual machine means stopping that machine.

    Worth using: a NIC is one of the resources most likely to be found orphaned.
    It survives the VM it was created for, keeps its private IP reserved, and
    carries no reference back to what it was built for - so "whose is this"
    has nowhere else to live.

    The limits checked below are Azure's own and are not enforced by the
    provider: at most 50 tags per resource, keys up to 512 characters, values up
    to 256.
  EOT
  type        = map(string)
  default     = {}

  validation {
    condition     = length(var.tags) <= 50
    error_message = "tags may contain at most 50 entries (an Azure limit, not enforced by the provider)."
  }

  validation {
    condition     = length([for k, v in var.tags : k if length(k) > 512 || length(v) > 256]) == 0
    error_message = "each tag key may be at most 512 characters and each tag value at most 256 (Azure limits, not enforced by the provider)."
  }
}

variable "timeouts" {
  description = <<-EOT
    Optional operation timeouts, each a Go duration string such as "30m". Any
    omitted field falls back to the provider default for that operation.

    All four operations exist. Creating a NIC is a fast control-plane write;
    DELETING one is where time is actually spent, because Azure will not remove
    an interface that is still attached to a virtual machine or referenced by a
    load balancer backend pool. A delete that appears to hang is almost always
    waiting on that, and a longer timeout only makes the eventual failure
    slower.

    OBJECT-TYPE CONVERSION SILENTLY DISCARDS UNKNOWN KEYS, so a misspelled key
    is dropped with no error and the default applies as though nothing were set.
    This is the one place in the module where a wrong input produces no signal.
  EOT
  type = object({
    create = optional(string)
    read   = optional(string)
    update = optional(string)
    delete = optional(string)
  })
  default = null
}
