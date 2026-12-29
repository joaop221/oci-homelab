locals {
  nsg_ingress_rules = {
    for key, rule in var.nsg_ingress_rules : key => rule
  }
  api_rule_is_tcp_6443 = anytrue(concat(
    [
      for key, rule in var.nsg_ingress_rules :
      key == var.api_rule_key && rule.port == 6443
    ],
    flatten([
      for security_list in values(var.security_lists) : [
        for rule in security_list.ingress :
        rule.key == var.api_rule_key &&
        rule.protocol == "6" &&
        try(rule.tcp_options.min == 6443 && rule.tcp_options.max == 6443, false)
      ]
    ]),
  ))
  api_rule_has_current_source = anytrue(concat(
    [
      for key, rule in var.nsg_ingress_rules :
      key == var.api_rule_key && length(trimspace(rule.current_source)) > 0
    ],
    flatten([
      for security_list in values(var.security_lists) : [
        for rule in security_list.ingress :
        rule.key == var.api_rule_key && try(length(trimspace(rule.current_source)) > 0, false)
      ]
    ]),
  ))
  security_list_rule_keys = flatten([
    for security_list in values(var.security_lists) : [
      for rule in security_list.ingress : rule.key
    ]
  ])
}

resource "oci_core_network_security_group_security_rule" "ingress" {
  for_each = local.nsg_ingress_rules

  direction                 = "INGRESS"
  network_security_group_id = each.value.network_group_id
  protocol                  = "6"
  source                    = each.key == var.api_rule_key && !var.restrict_api_access ? each.value.current_source : each.value.target_source
  source_type               = "CIDR_BLOCK"
  stateless                 = each.value.stateless

  tcp_options {
    destination_port_range {
      min = each.value.port
      max = each.value.port
    }
  }
}

import {
  for_each = local.nsg_ingress_rules
  to       = oci_core_network_security_group_security_rule.ingress[each.key]
  id       = each.value.id
}

resource "oci_core_security_list" "existing" {
  for_each = var.security_lists

  compartment_id = var.compartment_ocid
  vcn_id         = each.value.vcn_id
  display_name   = each.value.display_name

  dynamic "ingress_security_rules" {
    for_each = [
      for rule in each.value.ingress : rule
      if !(var.retire_smb_security_list_rule && rule.key == var.smb_security_list_rule_key)
    ]
    content {
      protocol    = ingress_security_rules.value.protocol
      source      = ingress_security_rules.value.key == var.api_rule_key && !var.restrict_api_access && ingress_security_rules.value.current_source != null ? ingress_security_rules.value.current_source : ingress_security_rules.value.source
      source_type = ingress_security_rules.value.source_type
      stateless   = ingress_security_rules.value.stateless

      dynamic "tcp_options" {
        for_each = ingress_security_rules.value.tcp_options == null ? [] : [ingress_security_rules.value.tcp_options]
        content {
          min = tcp_options.value.min
          max = tcp_options.value.max
        }
      }

      dynamic "udp_options" {
        for_each = ingress_security_rules.value.udp_options == null ? [] : [ingress_security_rules.value.udp_options]
        content {
          min = udp_options.value.min
          max = udp_options.value.max
        }
      }

      dynamic "icmp_options" {
        for_each = ingress_security_rules.value.icmp_options == null ? [] : [ingress_security_rules.value.icmp_options]
        content {
          type = icmp_options.value.type
          code = icmp_options.value.code
        }
      }
    }
  }

  dynamic "egress_security_rules" {
    for_each = each.value.egress
    content {
      protocol         = egress_security_rules.value.protocol
      destination      = egress_security_rules.value.destination
      destination_type = egress_security_rules.value.destination_type
      stateless        = egress_security_rules.value.stateless

      dynamic "tcp_options" {
        for_each = egress_security_rules.value.tcp_options == null ? [] : [egress_security_rules.value.tcp_options]
        content {
          min = tcp_options.value.min
          max = tcp_options.value.max
        }
      }

      dynamic "udp_options" {
        for_each = egress_security_rules.value.udp_options == null ? [] : [egress_security_rules.value.udp_options]
        content {
          min = udp_options.value.min
          max = udp_options.value.max
        }
      }

      dynamic "icmp_options" {
        for_each = egress_security_rules.value.icmp_options == null ? [] : [egress_security_rules.value.icmp_options]
        content {
          type = icmp_options.value.type
          code = icmp_options.value.code
        }
      }
    }
  }

  lifecycle {
    prevent_destroy = true
  }
}

import {
  for_each = var.security_lists
  to       = oci_core_security_list.existing[each.key]
  id       = each.value.id
}

resource "oci_core_network_security_group_security_rule" "legacy_smb" {
  count = var.retire_smb_nsg_rule ? 0 : (var.smb_nsg_rule == null ? 0 : 1)

  direction                 = "INGRESS"
  network_security_group_id = try(var.smb_nsg_rule.network_group_id, null)
  protocol                  = "6"
  source                    = try(var.smb_nsg_rule.source, null)
  source_type               = "CIDR_BLOCK"

  tcp_options {
    destination_port_range {
      min = 445
      max = 445
    }
  }

  lifecycle {
    ignore_changes = all
  }
}

import {
  for_each = var.retire_smb_nsg_rule || var.smb_nsg_rule == null ? {} : { legacy = var.smb_nsg_rule.id }
  to       = oci_core_network_security_group_security_rule.legacy_smb[0]
  id       = each.value
}

