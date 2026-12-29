resource "oci_containerengine_cluster" "existing" {
  compartment_id     = var.compartment_ocid
  kubernetes_version = var.cluster.target_version
  name               = var.cluster.name
  vcn_id             = var.cluster.vcn_id

  lifecycle {
    prevent_destroy = true
    ignore_changes = [
      cluster_pod_network_options,
      defined_tags,
      endpoint_config,
      freeform_tags,
      image_policy_config,
      options,
    ]

    precondition {
      condition     = !var.restrict_api_access || (var.api_rule_key != null && local.api_rule_is_tcp_6443)
      error_message = "Set api_rule_key to the imported TCP/6443 rule before enabling restrict_api_access."
    }

    precondition {
      condition     = var.api_rule_key == null || local.api_rule_has_current_source
      error_message = "Provide the current source of the API rule so it remains unchanged until restrict_api_access is enabled."
    }

    precondition {
      condition     = !var.retire_smb_security_list_rule || (var.smb_security_list_rule_key != null && contains(local.security_list_rule_keys, var.smb_security_list_rule_key))
      error_message = "Set smb_security_list_rule_key to the imported TCP/445 security-list rule before enabling its removal."
    }
  }
}

import {
  to = oci_containerengine_cluster.existing
  id = var.cluster.id
}

resource "oci_containerengine_node_pool" "existing" {
  for_each = var.node_pools

  cluster_id     = var.cluster.id
  compartment_id = var.compartment_ocid
  name           = each.value.name
  node_shape     = each.value.node_shape

  node_config_details {
    size    = each.value.size
    nsg_ids = each.value.nsg_ids

    dynamic "placement_configs" {
      for_each = each.value.placement_configs
      content {
        availability_domain = placement_configs.value.availability_domain
        subnet_id           = placement_configs.value.subnet_id
        fault_domains       = placement_configs.value.fault_domains
      }
    }
  }

  dynamic "node_shape_config" {
    for_each = each.value.shape_config == null ? [] : [each.value.shape_config]
    content {
      ocpus         = node_shape_config.value.ocpus
      memory_in_gbs = node_shape_config.value.memory_in_gbs
    }
  }

  node_source_details {
    image_id                = each.value.node_image_id
    source_type             = each.value.node_source_type
    boot_volume_size_in_gbs = each.value.boot_volume_size_in_gbs
  }

  node_pool_cycling_details {
    cycle_modes             = each.value.cycle_modes
    is_node_cycling_enabled = each.value.is_node_cycling_enabled
    maximum_surge           = each.value.maximum_surge
    maximum_unavailable     = each.value.maximum_unavailable
  }

  lifecycle {
    prevent_destroy = true
    ignore_changes = [
      defined_tags,
      freeform_tags,
      initial_node_labels,
      node_config_details,
      node_eviction_node_pool_settings,
      node_metadata,
      node_shape_config,
      node_source_details[0].boot_volume_size_in_gbs,
      primary_vnic,
      secondary_vnics,
      ssh_public_key,
    ]
  }
}

import {
  for_each = var.node_pools
  to       = oci_containerengine_node_pool.existing[each.key]
  id       = each.value.id
}

resource "oci_objectstorage_bucket" "velero" {
  compartment_id = var.compartment_ocid
  name           = var.velero_bucket_name
  namespace      = var.object_storage_namespace
  access_type    = "NoPublicAccess"
  storage_tier   = "Standard"

  lifecycle {
    prevent_destroy = true
  }
}
