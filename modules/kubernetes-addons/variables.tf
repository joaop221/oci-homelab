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
  default     = "12.2.6"
  description = "Exact version of the upstream Velero Helm chart."

  validation {
    condition     = can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+(-[0-9A-Za-z.-]+)?(\\+[0-9A-Za-z.-]+)?$", var.velero_chart_version))
    error_message = "velero_chart_version must be an exact semantic version, not a version range."
  }
}

variable "nfs_csi_chart_version" {
  type        = string
  default     = "4.13.6"
  description = "Exact version of the upstream NFS CSI Helm chart."

  validation {
    condition     = can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+(-[0-9A-Za-z.-]+)?(\\+[0-9A-Za-z.-]+)?$", var.nfs_csi_chart_version))
    error_message = "nfs_csi_chart_version must be an exact semantic version, not a version range."
  }
}

variable "velero_plugin_image" {
  type        = string
  default     = "velero/velero-plugin-for-aws:v1.14.5@sha256:10e721576fcdad8b3cf2824015f8bab859d86282bb70f4492be80bec00ff5d84"
  description = "Velero AWS plugin image pinned by sha256 digest."

  validation {
    condition     = can(regex("@sha256:[0-9a-fA-F]{64}$", var.velero_plugin_image))
    error_message = "velero_plugin_image must end in @sha256: followed by a 64-character hexadecimal digest."
  }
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
  default     = "1.106.6"
  description = "Exact version of the Tailscale operator Helm chart."

  validation {
    condition     = can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+(-[0-9A-Za-z.-]+)?(\\+[0-9A-Za-z.-]+)?$", var.tailscale_chart_version))
    error_message = "tailscale_chart_version must be an exact semantic version, not a version range."
  }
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
