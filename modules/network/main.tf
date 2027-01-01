resource "oci_core_vcn" "main" {
  compartment_id = var.compartment_ocid
  cidr_blocks    = [var.vcn_cidr]
  display_name   = "homelab-oke-v3"
  dns_label      = "homelabv3"
  freeform_tags  = var.freeform_tags
}

resource "oci_core_nat_gateway" "main" {
  count          = var.create_nat_gateway ? 1 : 0
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.main.id
  display_name   = "homelab-oke-v3-nat"
  freeform_tags  = var.freeform_tags
}

data "oci_core_services" "object_storage" {
  count = var.create_object_storage_service_gateway ? 1 : 0

  filter {
    name   = "name"
    values = ["OCI .* Object Storage"]
    regex  = true
  }
}

resource "oci_core_service_gateway" "object_storage" {
  count          = var.create_object_storage_service_gateway ? 1 : 0
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.main.id
  display_name   = "homelab-oke-v3-object-storage"
  freeform_tags  = var.freeform_tags

  services {
    service_id = data.oci_core_services.object_storage[0].services[0].id
  }
}

resource "oci_core_internet_gateway" "api" {
  count          = var.cluster_api_private ? 0 : 1
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.main.id
  display_name   = "homelab-oke-v3-api-igw"
  enabled        = true
  freeform_tags  = var.freeform_tags
}

resource "oci_core_route_table" "private" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.main.id
  display_name   = "homelab-oke-v3-private-routes"
  freeform_tags  = var.freeform_tags

  dynamic "route_rules" {
    for_each = var.create_nat_gateway ? [1] : []
    content {
      destination       = "0.0.0.0/0"
      destination_type  = "CIDR_BLOCK"
      network_entity_id = oci_core_nat_gateway.main[0].id
    }
  }

  dynamic "route_rules" {
    for_each = var.create_object_storage_service_gateway ? [1] : []
    content {
      destination       = data.oci_core_services.object_storage[0].services[0].cidr_block
      destination_type  = "SERVICE_CIDR_BLOCK"
      network_entity_id = oci_core_service_gateway.object_storage[0].id
    }
  }
}

resource "oci_core_route_table" "api_public" {
  count          = var.cluster_api_private ? 0 : 1
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.main.id
  display_name   = "homelab-oke-v3-api-public-routes"
  freeform_tags  = var.freeform_tags

  route_rules {
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
    network_entity_id = oci_core_internet_gateway.api[0].id
  }
}

resource "oci_core_security_list" "workers" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.main.id
  display_name   = "homelab-oke-v3-workers"
  freeform_tags  = var.freeform_tags

  egress_security_rules {
    destination      = "0.0.0.0/0"
    destination_type = "CIDR_BLOCK"
    protocol         = "all"
  }

  ingress_security_rules {
    source      = var.worker_subnet_cidr
    source_type = "CIDR_BLOCK"
    protocol    = "all"
  }

  ingress_security_rules {
    source      = var.vcn_cidr
    source_type = "CIDR_BLOCK"
    protocol    = "6"
    tcp_options {
      min = 22
      max = 22
    }
  }

  ingress_security_rules {
    source      = var.api_subnet_cidr
    source_type = "CIDR_BLOCK"
    protocol    = "6"
    tcp_options {
      min = 6443
      max = 6443
    }
  }
}

resource "oci_core_security_list" "api" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.main.id
  display_name   = "homelab-oke-v3-api"
  freeform_tags  = var.freeform_tags

  egress_security_rules {
    destination      = "0.0.0.0/0"
    destination_type = "CIDR_BLOCK"
    protocol         = "all"
  }

  dynamic "ingress_security_rules" {
    for_each = var.cluster_api_private ? [var.vcn_cidr] : [var.admin_cidr, var.worker_subnet_cidr]
    content {
      source      = ingress_security_rules.value
      source_type = "CIDR_BLOCK"
      protocol    = "6"
      tcp_options {
        min = 6443
        max = 6443
      }
    }
  }
}

resource "oci_core_subnet" "workers" {
  compartment_id             = var.compartment_ocid
  vcn_id                     = oci_core_vcn.main.id
  cidr_block                 = var.worker_subnet_cidr
  display_name               = "homelab-oke-v3-workers"
  dns_label                  = "workers"
  prohibit_public_ip_on_vnic = true
  route_table_id             = oci_core_route_table.private.id
  security_list_ids          = [oci_core_security_list.workers.id]
  freeform_tags              = var.freeform_tags
}

resource "oci_core_subnet" "api" {
  compartment_id             = var.compartment_ocid
  vcn_id                     = oci_core_vcn.main.id
  cidr_block                 = var.api_subnet_cidr
  display_name               = "homelab-oke-v3-api"
  dns_label                  = "api"
  prohibit_public_ip_on_vnic = var.cluster_api_private
  route_table_id             = var.cluster_api_private ? oci_core_route_table.private.id : oci_core_route_table.api_public[0].id
  security_list_ids          = [oci_core_security_list.api.id]
  freeform_tags              = var.freeform_tags
}

resource "oci_bastion_bastion" "main" {
  count                        = var.create_bastion ? 1 : 0
  compartment_id               = var.compartment_ocid
  target_subnet_id             = oci_core_subnet.workers.id
  bastion_type                 = "standard"
  name                         = "${var.cluster_name}-bastion"
  client_cidr_block_allow_list = [var.admin_cidr]
  max_session_ttl_in_seconds   = 10800
  freeform_tags                = var.freeform_tags
}
