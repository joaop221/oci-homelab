resource "terraform_data" "compartment_config" {
  input = var.create_compartment

  lifecycle {
    precondition {
      condition     = local.compartment_config_valid
      error_message = "Set compartment_parent_ocid and leave compartment_ocid unset when creating a compartment; otherwise set only compartment_ocid for an existing compartment."
    }
  }
}

resource "oci_identity_compartment" "homelab" {
  count = var.create_compartment ? 1 : 0

  compartment_id = var.compartment_parent_ocid
  description    = var.compartment_description
  enable_delete  = true
  freeform_tags  = merge(var.freeform_tags, var.compartment_freeform_tags)
  name           = var.compartment_name

  lifecycle {
    prevent_destroy = true
  }

  depends_on = [terraform_data.compartment_config]
}

locals {
  compartment_config_valid = (
    var.create_compartment &&
    var.compartment_parent_ocid != null && trimspace(var.compartment_parent_ocid) != "" &&
    trimspace(var.compartment_name) != "" &&
    (var.compartment_ocid == null || trimspace(var.compartment_ocid) == "")
    ) || (
    !var.create_compartment &&
    var.compartment_ocid != null && trimspace(var.compartment_ocid) != "" &&
    (var.compartment_parent_ocid == null || trimspace(var.compartment_parent_ocid) == "")
  )
  effective_compartment_ocid = var.create_compartment ? oci_identity_compartment.homelab[0].id : var.compartment_ocid
}

data "oci_identity_availability_domains" "ads" {
  compartment_id = local.effective_compartment_ocid

  depends_on = [terraform_data.compartment_config]
}

data "oci_objectstorage_namespace" "current" {
  compartment_id = local.effective_compartment_ocid
}

data "oci_containerengine_cluster_option" "available" {
  count = var.kubernetes_version == null ? 1 : 0

  cluster_option_id              = "all"
  compartment_id                 = local.effective_compartment_ocid
  should_list_all_patch_versions = true

  depends_on = [terraform_data.compartment_config]
}

data "oci_containerengine_node_pool_option" "available" {
  count = var.node_image_id == null ? 1 : 0

  compartment_id                 = local.effective_compartment_ocid
  node_pool_k8s_version          = local.kubernetes_version
  node_pool_option_id            = "all"
  node_pool_os_arch              = "aarch64"
  node_pool_os_type              = "OL8"
  should_list_all_patch_versions = true

  depends_on = [terraform_data.compartment_config]
}

locals {
  availability_domain      = data.oci_identity_availability_domains.ads.availability_domains[var.ad_index].name
  object_storage_namespace = var.object_storage_namespace != null && trimspace(var.object_storage_namespace) != "" ? var.object_storage_namespace : data.oci_objectstorage_namespace.current.namespace
  # Zero-padding makes lexical sorting select the numerically latest semantic version.
  kubernetes_version = var.kubernetes_version != null ? var.kubernetes_version : split("|", reverse(sort([
    for version in data.oci_containerengine_cluster_option.available[0].kubernetes_versions :
    format(
      "%03d.%03d.%03d|%s",
      tonumber(split(".", trimprefix(version, "v"))[0]),
      tonumber(split(".", trimprefix(version, "v"))[1]),
      tonumber(split(".", trimprefix(version, "v"))[2]),
      version
    )
  ]))[0])[1]
  node_image_id = var.node_image_id != null ? var.node_image_id : [
    for source in data.oci_containerengine_node_pool_option.available[0].sources :
    source.image_id if source.source_type == "IMAGE"
  ][0]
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

resource "terraform_data" "addons_config" {
  count = var.deploy_addons ? 1 : 0

  input = "Validate required addon settings before installation."

  lifecycle {
    precondition {
      condition = alltrue([
        try(trimspace(var.tenancy_ocid), "") != "",
        try(trimspace(var.velero_chart_version), "") != "",
        try(trimspace(var.nfs_csi_chart_version), "") != "",
        try(trimspace(var.tailscale_chart_version), "") != "",
        try(trimspace(var.velero_plugin_image), "") != "",
        can(regex("@sha256:[0-9a-fA-F]{64}$", var.velero_plugin_image)),
        try(trimspace(nonsensitive(var.tailscale_client_id)), "") != "",
        try(trimspace(nonsensitive(var.tailscale_client_secret)), "") != ""
      ])
      error_message = "Set tenancy_ocid, exact Helm chart versions, a Velero plugin image pinned by sha256 digest, and Tailscale OAuth credentials when deploy_addons=true."
    }
  }
}

module "network" {
  source = "./modules/network"

  compartment_ocid                      = local.effective_compartment_ocid
  vcn_cidr                              = var.vcn_cidr
  worker_subnet_cidr                    = var.worker_subnet_cidr
  api_subnet_cidr                       = var.api_subnet_cidr
  cluster_api_private                   = var.cluster_api_private
  create_nat_gateway                    = var.create_nat_gateway
  create_object_storage_service_gateway = var.create_object_storage_service_gateway
  create_bastion                        = var.create_bastion
  admin_cidr                            = var.admin_cidr
  cluster_name                          = var.cluster_name
  freeform_tags                         = var.freeform_tags

  depends_on = [terraform_data.compartment_config]
}

module "compute" {
  source = "./modules/compute"

  compartment_ocid         = local.effective_compartment_ocid
  availability_domain      = local.availability_domain
  worker_subnet_id         = module.network.worker_subnet_id
  worker_subnet_cidr       = var.worker_subnet_cidr
  ssh_public_key           = var.ssh_public_key
  nfs_image_id             = var.nfs_image_id
  nfs_vm_shape             = var.nfs_vm_shape
  nfs_private_ip           = var.nfs_private_ip
  nfs_boot_volume_size_gbs = var.nfs_boot_volume_size_gbs
  nfs_data_volume_size_gbs = var.nfs_data_volume_size_gbs
  freeform_tags            = var.freeform_tags

  depends_on = [terraform_data.compartment_config]
}

module "oke" {
  source = "./modules/oke"

  compartment_ocid          = local.effective_compartment_ocid
  availability_domain       = local.availability_domain
  cluster_name              = var.cluster_name
  kubernetes_version        = local.kubernetes_version
  cluster_api_private       = var.cluster_api_private
  node_image_id             = local.node_image_id
  ssh_public_key            = var.ssh_public_key
  system_pool               = var.system_pool
  general_pool              = var.general_pool
  node_boot_volume_size_gbs = var.node_boot_volume_size_gbs
  region                    = var.region
  vcn_id                    = module.network.vcn_id
  api_subnet_id             = module.network.api_subnet_id
  worker_subnet_id          = module.network.worker_subnet_id
  freeform_tags             = var.freeform_tags

  depends_on = [terraform_data.compartment_config]
}

module "object_storage" {
  source = "./modules/object-storage"

  compartment_ocid               = local.effective_compartment_ocid
  tenancy_ocid                   = var.tenancy_ocid
  object_storage_namespace       = local.object_storage_namespace
  create_velero_bucket           = var.create_velero_bucket
  velero_bucket_name             = var.velero_bucket_name
  velero_bucket_compartment_ocid = var.velero_bucket_compartment_ocid
  deploy_addons                  = var.deploy_addons
  velero_iam_user_name           = var.velero_iam_user_name
  velero_iam_group_name          = var.velero_iam_group_name
  velero_iam_policy_name         = var.velero_iam_policy_name
  freeform_tags                  = var.freeform_tags

  depends_on = [
    terraform_data.compartment_config,
    terraform_data.addons_config
  ]
}

module "kubernetes_addons" {
  count  = var.deploy_addons ? 1 : 0
  source = "./modules/kubernetes-addons"

  nfs_server                     = module.compute.nfs_private_ip
  nfs_share                      = var.nfs_share
  region                         = var.region
  velero_bucket_name             = var.velero_bucket_name
  velero_s3_endpoint             = var.velero_s3_endpoint != null ? var.velero_s3_endpoint : "https://${local.object_storage_namespace}.compat.objectstorage.${var.region}.oraclecloud.com"
  velero_credentials_secret_name = var.velero_credentials_secret_name
  velero_chart_version           = var.velero_chart_version
  nfs_csi_chart_version          = var.nfs_csi_chart_version
  velero_plugin_image            = var.velero_plugin_image
  velero_schedule                = var.velero_schedule
  velero_backup_ttl              = var.velero_backup_ttl
  velero_s3_access_key           = module.object_storage.velero_s3_access_key
  velero_s3_secret_key           = module.object_storage.velero_s3_secret_key
  tailscale_chart_version        = var.tailscale_chart_version
  tailscale_client_id            = var.tailscale_client_id
  tailscale_client_secret        = var.tailscale_client_secret
  tailscale_hostname             = var.tailscale_hostname

  depends_on = [
    terraform_data.addons_config,
    module.oke,
    module.compute,
    module.object_storage
  ]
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
  value = module.oke.cluster_id
}

output "compartment_ocid" {
  value = local.effective_compartment_ocid
}

output "region" {
  value = var.region
}

output "cluster_api_endpoint" {
  value = module.oke.cluster_api_endpoint
}

output "worker_subnet_id" {
  value = module.network.worker_subnet_id
}

output "nfs_instance_id" {
  value = module.compute.nfs_instance_id
}

output "nfs_private_ip" {
  value = module.compute.nfs_private_ip
}

output "nfs_data_volume_gbs" {
  value = module.compute.nfs_data_volume_gbs
}

output "bastion_id" {
  value = module.network.bastion_id
}

output "velero_bucket_name" {
  value = module.object_storage.velero_bucket_name
}

output "kubeconfig_command" {
  value = module.oke.kubeconfig_command
}
