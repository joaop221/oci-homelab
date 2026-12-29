data "oci_core_images" "nfs" {
  count                    = var.nfs_image_id == null ? 1 : 0
  compartment_id           = var.compartment_ocid
  operating_system         = "Canonical Ubuntu"
  operating_system_version = "22.04"
  shape                    = var.nfs_vm_shape
  sort_by                  = "TIMECREATED"
  sort_order               = "DESC"
}

locals {
  nfs_image_id = var.nfs_image_id != null ? var.nfs_image_id : data.oci_core_images.nfs[0].images[0].id
  free_tier_arm_ocpus = (
    var.system_pool.size * var.system_pool.ocpus +
    var.general_pool.size * var.general_pool.ocpus
  )
  free_tier_arm_memory_gbs = (
    var.system_pool.size * var.system_pool.memory_in_gbs +
    var.general_pool.size * var.general_pool.memory_in_gbs
  )
  free_tier_block_storage_gbs = (
    var.system_pool.size * var.node_boot_volume_size_gbs +
    var.general_pool.size * var.node_boot_volume_size_gbs +
    var.nfs_boot_volume_size_gbs +
    var.nfs_data_volume_size_gbs
  )
}

resource "oci_containerengine_cluster" "main" {
  compartment_id     = var.compartment_ocid
  kubernetes_version = var.kubernetes_version
  name               = var.cluster_name
  type               = "BASIC_CLUSTER"
  vcn_id             = oci_core_vcn.main.id

  cluster_pod_network_options {
    cni_type = "FLANNEL_OVERLAY"
  }

  endpoint_config {
    is_public_ip_enabled = !var.cluster_api_private
    subnet_id            = oci_core_subnet.api.id
  }

  options {
    kubernetes_network_config {
      pods_cidr     = "10.244.0.0/16"
      services_cidr = "10.96.0.0/16"
    }
  }
}

resource "oci_containerengine_node_pool" "system" {
  cluster_id         = oci_containerengine_cluster.main.id
  compartment_id     = var.compartment_ocid
  kubernetes_version = var.kubernetes_version
  name               = "${var.cluster_name}-system"
  node_shape         = "VM.Standard.A1.Flex"
  ssh_public_key     = var.ssh_public_key

  initial_node_labels {
    key   = "homelab/node-pool"
    value = "system"
  }

  node_config_details {
    size = var.system_pool.size

    placement_configs {
      availability_domain = local.availability_domain
      subnet_id           = oci_core_subnet.workers.id
    }
  }

  node_shape_config {
    ocpus         = var.system_pool.ocpus
    memory_in_gbs = var.system_pool.memory_in_gbs
  }

  node_source_details {
    image_id                = var.node_image_id
    source_type             = "IMAGE"
    boot_volume_size_in_gbs = var.node_boot_volume_size_gbs
  }
}

resource "oci_containerengine_node_pool" "general" {
  cluster_id         = oci_containerengine_cluster.main.id
  compartment_id     = var.compartment_ocid
  kubernetes_version = var.kubernetes_version
  name               = "${var.cluster_name}-general"
  node_shape         = "VM.Standard.A1.Flex"
  ssh_public_key     = var.ssh_public_key

  initial_node_labels {
    key   = "homelab/node-pool"
    value = "general"
  }

  node_config_details {
    size = var.general_pool.size

    placement_configs {
      availability_domain = local.availability_domain
      subnet_id           = oci_core_subnet.workers.id
    }
  }

  node_shape_config {
    ocpus         = var.general_pool.ocpus
    memory_in_gbs = var.general_pool.memory_in_gbs
  }

  node_source_details {
    image_id                = var.node_image_id
    source_type             = "IMAGE"
    boot_volume_size_in_gbs = var.node_boot_volume_size_gbs
  }
}

resource "oci_core_instance" "nfs" {
  compartment_id      = var.compartment_ocid
  availability_domain = local.availability_domain
  display_name        = "homelab-oke-v3-nfs"
  shape               = var.nfs_vm_shape

  create_vnic_details {
    subnet_id        = oci_core_subnet.workers.id
    private_ip       = var.nfs_private_ip
    assign_public_ip = false
  }

  source_details {
    source_type             = "image"
    source_id               = local.nfs_image_id
    boot_volume_size_in_gbs = var.nfs_boot_volume_size_gbs
  }

  metadata = {
    ssh_authorized_keys = var.ssh_public_key
    user_data = base64encode(templatefile("${path.module}/cloud-init/nfs.sh", {
      worker_subnet_cidr = var.worker_subnet_cidr
    }))
  }
}

resource "oci_core_volume" "nfs_data" {
  compartment_id      = var.compartment_ocid
  availability_domain = local.availability_domain
  display_name        = "homelab-oke-v3-nfs-data"
  size_in_gbs         = var.nfs_data_volume_size_gbs
}

resource "oci_core_volume_attachment" "nfs_data" {
  attachment_type = "paravirtualized"
  instance_id     = oci_core_instance.nfs.id
  volume_id       = oci_core_volume.nfs_data.id
  device          = "/dev/oracleoci/oraclevdb"
}

resource "oci_bastion_bastion" "main" {
  count                        = var.create_bastion ? 1 : 0
  compartment_id               = var.compartment_ocid
  target_subnet_id             = oci_core_subnet.workers.id
  bastion_type                 = "standard"
  name                         = "${var.cluster_name}-bastion"
  client_cidr_block_allow_list = [var.admin_cidr]
  max_session_ttl_in_seconds   = 10800
}

resource "oci_objectstorage_bucket" "velero" {
  count          = var.create_velero_bucket ? 1 : 0
  compartment_id = var.compartment_ocid
  name           = var.velero_bucket_name
  namespace      = var.object_storage_namespace
  access_type    = "NoPublicAccess"
  storage_tier   = "Standard"
}

resource "terraform_data" "free_tier_guardrails" {
  input = {
    arm_ocpus         = local.free_tier_arm_ocpus
    arm_memory_gbs    = local.free_tier_arm_memory_gbs
    block_storage_gbs = local.free_tier_block_storage_gbs
  }

  lifecycle {
    precondition {
      condition = !var.enforce_free_tier_limits || (
        local.free_tier_arm_ocpus <= 4 && local.free_tier_arm_memory_gbs <= 24
      )
      error_message = "Always Free A1 usage exceeds 4 OCPUs or 24 GB RAM. Reduce both pools or set enforce_free_tier_limits=false after reviewing charges."
    }

    precondition {
      condition     = !var.enforce_free_tier_limits || local.free_tier_block_storage_gbs <= 200
      error_message = "Configured OKE and NFS boot/data volumes exceed the 200 GB Always Free block-storage allowance."
    }
  }
}

output "cluster_id" {
  value = oci_containerengine_cluster.main.id
}

output "region" {
  value = var.region
}

output "cluster_api_endpoint" {
  value = var.cluster_api_private ? oci_containerengine_cluster.main.endpoints[0].private_endpoint : oci_containerengine_cluster.main.endpoints[0].public_endpoint
}

output "worker_subnet_id" {
  value = oci_core_subnet.workers.id
}

output "nfs_instance_id" {
  value = oci_core_instance.nfs.id
}

output "nfs_private_ip" {
  value = oci_core_instance.nfs.private_ip
}

output "nfs_data_volume_gbs" {
  value = oci_core_volume.nfs_data.size_in_gbs
}

output "bastion_id" {
  value = var.create_bastion ? oci_bastion_bastion.main[0].id : null
}

output "velero_bucket_name" {
  value = var.create_velero_bucket ? oci_objectstorage_bucket.velero[0].name : null
}

output "kubeconfig_command" {
  value = "oci ce cluster create-kubeconfig --cluster-id ${oci_containerengine_cluster.main.id} --file ~/.kube/config --region ${var.region} --token-version 2.0.0"
}
