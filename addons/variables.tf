variable "kubeconfig_path" {
  type        = string
  default     = "~/.kube/config"
  description = "Kubeconfig for the newly created OKE cluster."
}

variable "nfs_server" {
  type        = string
  description = "Private IPv4 address of the NFS VM from oke-v3 Terraform output."
}

variable "nfs_share" {
  type        = string
  default     = "/srv/nfs"
  description = "Exported NFS path."
}

variable "object_storage_namespace" {
  type        = string
  description = "OCI Object Storage namespace."
}

variable "region" {
  type        = string
  description = "OCI region containing the Object Storage bucket."
}

variable "velero_bucket_name" {
  type        = string
  description = "Private Object Storage bucket name created by the infrastructure root."
}

variable "velero_s3_endpoint" {
  type        = string
  description = "OCI S3-compatible endpoint, e.g. https://<namespace>.compat.objectstorage.<region>.oraclecloud.com."
}

variable "velero_credentials_secret_name" {
  type        = string
  default     = "velero-credentials"
  description = "Kubernetes Secret in the Velero namespace containing the key `cloud`."
}

variable "velero_chart_version" {
  type        = string
  description = "Pinned version of the upstream Velero Helm chart."
}

variable "nfs_csi_chart_version" {
  type        = string
  description = "Pinned version of the upstream NFS CSI Helm chart."
}

variable "velero_plugin_image" {
  type        = string
  description = "Pinned Velero AWS plugin image, for example velero/velero-plugin-for-aws:<version>."
}

variable "velero_schedule" {
  type        = string
  default     = "0 2 * * *"
  description = "Cron schedule for backups."
}

variable "velero_backup_ttl" {
  type        = string
  default     = "168h"
  description = "Backup retention duration."
}

variable "tailscale_chart_version" {
  type        = string
  description = "Pinned version of the Tailscale operator Helm chart."
}

variable "tailscale_client_id" {
  type        = string
  sensitive   = true
  description = "Tailscale OAuth client ID."
}

variable "tailscale_client_secret" {
  type        = string
  sensitive   = true
  description = "Tailscale OAuth client secret."
}

variable "tailscale_hostname" {
  type        = string
  default     = "oci-oke-operator"
  description = "Hostname advertised by the Tailscale operator."
}
