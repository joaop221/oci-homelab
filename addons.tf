resource "terraform_data" "addons_config" {
  count = var.deploy_addons ? 1 : 0

  input = "Validate required addon settings before installation."

  lifecycle {
    precondition {
      condition = alltrue([
        try(trimspace(var.velero_chart_version), "") != "",
        try(trimspace(var.nfs_csi_chart_version), "") != "",
        try(trimspace(var.velero_plugin_image), "") != "",
        try(trimspace(var.tailscale_chart_version), "") != "",
        try(trimspace(nonsensitive(var.tailscale_client_id)), "") != "",
        try(trimspace(nonsensitive(var.tailscale_client_secret)), "") != ""
      ])
      error_message = "Set the Velero, NFS CSI, and Tailscale chart versions, Velero plugin image, and Tailscale OAuth credentials when deploy_addons=true."
    }
  }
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
  tailscale_chart_version        = var.tailscale_chart_version
  tailscale_client_id            = var.tailscale_client_id
  tailscale_client_secret        = var.tailscale_client_secret
  tailscale_hostname             = var.tailscale_hostname

  depends_on = [
    terraform_data.addons_config,
    oci_containerengine_cluster.main,
    oci_core_instance.nfs,
    oci_objectstorage_bucket.velero
  ]
}
