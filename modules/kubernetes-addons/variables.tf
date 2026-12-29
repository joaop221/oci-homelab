variable "nfs_server" {
  type        = string
  description = "Private IPv4 address of the NFS VM from the infrastructure root output."
}

variable "nfs_share" {
  type        = string
  description = "Exported NFS path."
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
  description = "OCI S3-compatible endpoint."
}

variable "velero_credentials_secret_name" {
  type        = string
  description = "Kubernetes Secret in the Velero namespace containing the key `cloud`."
}

variable "velero_s3_access_key" {
  type        = string
  sensitive   = true
  description = "OCI Customer Secret Key access key generated for Velero."
}

variable "velero_s3_secret_key" {
  type        = string
  sensitive   = true
  description = "OCI Customer Secret Key secret generated for Velero."
}

variable "velero_chart_version" {
  type        = string
  default     = null
  description = "Optional version of the upstream Velero Helm chart; null selects the latest version."
}

variable "nfs_csi_chart_version" {
  type        = string
  default     = null
  description = "Optional version of the upstream NFS CSI Helm chart; null selects the latest version."
}

variable "velero_plugin_image" {
  type        = string
  description = "Pinned Velero AWS plugin image."
}

variable "velero_schedule" {
  type        = string
  description = "Cron schedule for backups."
}

variable "velero_backup_ttl" {
  type        = string
  description = "Backup retention duration."
}

variable "tailscale_chart_version" {
  type        = string
  default     = null
  description = "Optional version of the Tailscale operator Helm chart; null selects the latest version."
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
  description = "Hostname advertised by the Tailscale operator."
}
