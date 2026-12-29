resource "terraform_data" "addons_config" {
  count = var.deploy_addons ? 1 : 0

  input = "Validate required addon settings before installation."

  lifecycle {
    precondition {
      condition = alltrue([
        try(trimspace(var.tenancy_ocid), "") != "",
        try(trimspace(var.velero_chart_version), "") != "",
        try(trimspace(var.nfs_csi_chart_version), "") != "",
        try(trimspace(var.velero_plugin_image), "") != "",
        try(trimspace(var.tailscale_chart_version), "") != "",
        try(trimspace(nonsensitive(var.tailscale_client_id)), "") != "",
        try(trimspace(nonsensitive(var.tailscale_client_secret)), "") != ""
      ])
      error_message = "Set tenancy_ocid, the Velero/NFS CSI/Tailscale chart versions, the Velero plugin image, and Tailscale OAuth credentials when deploy_addons=true."
    }
  }
}

resource "oci_identity_user" "velero" {
  count          = var.deploy_addons ? 1 : 0
  compartment_id = coalesce(var.tenancy_ocid, var.compartment_ocid)
  name           = var.velero_iam_user_name
  description    = "Dedicated Object Storage user for Velero backups."

  depends_on = [terraform_data.addons_config]
}

resource "oci_identity_user_capabilities_management" "velero" {
  count                        = var.deploy_addons ? 1 : 0
  user_id                      = oci_identity_user.velero[0].id
  can_use_api_keys             = false
  can_use_auth_tokens          = false
  can_use_console_password     = false
  can_use_customer_secret_keys = true
  can_use_smtp_credentials     = false
}

resource "oci_identity_group" "velero" {
  count          = var.deploy_addons ? 1 : 0
  compartment_id = coalesce(var.tenancy_ocid, var.compartment_ocid)
  name           = var.velero_iam_group_name
  description    = "Restricted Object Storage access for Velero backups."

  depends_on = [terraform_data.addons_config]
}

resource "oci_identity_user_group_membership" "velero" {
  count    = var.deploy_addons ? 1 : 0
  group_id = oci_identity_group.velero[0].id
  user_id  = oci_identity_user.velero[0].id
}

resource "oci_identity_policy" "velero" {
  count          = var.deploy_addons ? 1 : 0
  compartment_id = coalesce(var.tenancy_ocid, var.compartment_ocid)
  name           = var.velero_iam_policy_name
  description    = "Limit Velero Object Storage access to its backup bucket."
  statements = [
    format(
      "Allow group %s to read buckets in compartment id %s where target.bucket.name = '%s'",
      var.velero_iam_group_name,
      coalesce(var.velero_bucket_compartment_ocid, var.compartment_ocid),
      var.velero_bucket_name
    ),
    format(
      "Allow group %s to manage objects in compartment id %s where target.bucket.name = '%s'",
      var.velero_iam_group_name,
      coalesce(var.velero_bucket_compartment_ocid, var.compartment_ocid),
      var.velero_bucket_name
    )
  ]

  depends_on = [oci_identity_user_group_membership.velero]
}

resource "oci_identity_customer_secret_key" "velero" {
  count        = var.deploy_addons ? 1 : 0
  display_name = "velero-object-storage"
  user_id      = oci_identity_user.velero[0].id

  depends_on = [
    oci_identity_policy.velero,
    oci_identity_user_capabilities_management.velero
  ]
}

module "kubernetes_addons" {
  count  = var.deploy_addons ? 1 : 0
  source = "./modules/kubernetes-addons"

  nfs_server                     = oci_core_instance.nfs.private_ip
  nfs_share                      = var.nfs_share
  region                         = var.region
  velero_bucket_name             = var.velero_bucket_name
  velero_s3_endpoint             = var.velero_s3_endpoint != null ? var.velero_s3_endpoint : "https://${var.object_storage_namespace}.compat.objectstorage.${var.region}.oraclecloud.com"
  velero_credentials_secret_name = var.velero_credentials_secret_name
  velero_chart_version           = var.velero_chart_version
  nfs_csi_chart_version          = var.nfs_csi_chart_version
  velero_plugin_image            = var.velero_plugin_image
  velero_schedule                = var.velero_schedule
  velero_backup_ttl              = var.velero_backup_ttl
  velero_s3_access_key           = sensitive(try(oci_identity_customer_secret_key.velero[0].id, null))
  velero_s3_secret_key           = sensitive(try(oci_identity_customer_secret_key.velero[0].key, null))
  tailscale_chart_version        = var.tailscale_chart_version
  tailscale_client_id            = var.tailscale_client_id
  tailscale_client_secret        = var.tailscale_client_secret
  tailscale_hostname             = var.tailscale_hostname

  depends_on = [
    terraform_data.addons_config,
    oci_containerengine_cluster.main,
    oci_core_instance.nfs,
    oci_objectstorage_bucket.velero,
    oci_identity_policy.velero,
    oci_identity_customer_secret_key.velero
  ]
}
