variable "region" {
  type        = string
  description = "OCI region where the OKE cluster and Object Storage bucket reside."
}

variable "compartment_ocid" {
  type        = string
  description = "OCI compartment containing the cluster, node pools, and backup bucket."
}

variable "cluster" {
  description = "Current OKE cluster identity and desired control-plane version."
  type = object({
    id             = string
    name           = string
    vcn_id         = string
    target_version = string
  })
}

variable "node_pools" {
  description = "Complete desired node-pool settings. Keep untargeted pool image IDs unchanged during a staged upgrade."
  type = map(object({
    id               = string
    name             = string
    node_shape       = string
    node_source_type = string
    node_image_id    = string
    size             = number
    nsg_ids          = list(string)
    placement_configs = list(object({
      availability_domain = string
      subnet_id           = string
      fault_domains       = optional(list(string), [])
    }))
    shape_config = optional(object({
      ocpus         = number
      memory_in_gbs = number
    }))
    boot_volume_size_in_gbs = number
    cycle_modes             = list(string)
    is_node_cycling_enabled = bool
    maximum_surge           = string
    maximum_unavailable     = string
  }))
}

variable "kubeconfig_path" {
  type        = string
  description = "Path to a kubeconfig with access to the target OKE cluster."
}

variable "kube_context" {
  type        = string
  default     = null
  description = "Optional kubeconfig context. Leave null to use the current context."
}

variable "nsg_ingress_rules" {
  description = "Existing TCP ingress rules to import and manage. Keys must be unique across all managed ingress rules."
  type = map(object({
    id               = string
    network_group_id = string
    port             = number
    current_source   = string
    target_source    = string
    stateless        = bool
  }))
  default = {}
}

variable "api_rule_key" {
  type        = string
  default     = null
  description = "Key of the 6443 rule in nsg_ingress_rules or security_lists. Used only when restricting the API endpoint."
}

variable "restrict_api_access" {
  type        = bool
  default     = false
  description = "Restrict the configured API ingress rule to its target source. Enable only after testing Tailscale access."
}

variable "security_lists" {
  description = "Complete desired configuration for each imported OCI security list. Include every existing rule to preserve it."
  type = map(object({
    id           = string
    display_name = string
    vcn_id       = string
    ingress = list(object({
      key            = string
      protocol       = string
      source         = string
      current_source = optional(string)
      source_type    = optional(string)
      stateless      = optional(bool)
      tcp_options    = optional(object({ min = number, max = number }))
      udp_options    = optional(object({ min = number, max = number }))
      icmp_options   = optional(object({ type = number, code = optional(number) }))
    }))
    egress = list(object({
      protocol         = string
      destination      = string
      destination_type = optional(string)
      stateless        = optional(bool)
      tcp_options      = optional(object({ min = number, max = number }))
      udp_options      = optional(object({ min = number, max = number }))
      icmp_options     = optional(object({ type = number, code = optional(number) }))
    }))
  }))
  default = {}
}

variable "retire_smb_nsg_rule" {
  type        = bool
  default     = false
  description = "Delete the imported legacy TCP/445 NSG rule after the first import/plan review."
}

variable "retire_smb_security_list_rule" {
  type        = bool
  default     = false
  description = "Remove the identified TCP/445 ingress rule from its imported security list."
}

variable "smb_security_list_rule_key" {
  type        = string
  default     = null
  description = "Key assigned to the legacy TCP/445 ingress rule in the security_lists input."
}

variable "smb_nsg_rule" {
  description = "Identity of the existing TCP/445 NSG rule to retire."
  type = object({
    id               = string
    network_group_id = string
    source           = string
  })
  default = null
}

variable "persistent_volume_names" {
  type        = set(string)
  default     = []
  description = "Existing PersistentVolume names whose reclaim policy should be Retain."
}

variable "smb_storage_class_name" {
  type        = string
  default     = "smb"
  description = "Name of the legacy SMB StorageClass to import before optional removal."
}

variable "smb_storage_provisioner" {
  type        = string
  description = "Provisioner reported by the existing legacy SMB StorageClass."
}

variable "remove_smb_storage_class" {
  type        = bool
  default     = false
  description = "Delete the imported SMB StorageClass after confirming that no PV/PVC uses it."
}

variable "object_storage_namespace" {
  type        = string
  description = "OCI Object Storage namespace."
}

variable "velero_bucket_name" {
  type        = string
  description = "Globally unique name for the Velero backup bucket."
}

variable "velero_s3_endpoint" {
  type        = string
  description = "OCI Object Storage S3-compatible endpoint for the selected region."
}

variable "velero_credentials_secret_name" {
  type        = string
  default     = "velero-credentials"
  description = "Pre-created Kubernetes Secret in the Velero namespace containing the AWS-compatible cloud credentials."
}

variable "velero_chart_version" {
  type        = string
  description = "Pinned version of the upstream Velero Helm chart."
}

variable "velero_plugin_image" {
  type        = string
  description = "Pinned Velero AWS plugin image, for example velero/velero-plugin-for-aws:<version>."
}

variable "velero_namespace" {
  type        = string
  default     = "velero"
  description = "Namespace for Velero."
}

variable "velero_schedule" {
  type        = string
  default     = "0 2 * * *"
  description = "Cron schedule for daily backups."
}

variable "velero_backup_ttl" {
  type        = string
  default     = "168h"
  description = "Backup retention period."
}

variable "tailscale_chart_version" {
  type        = string
  description = "Pinned version of the Tailscale operator Helm chart."
}

variable "tailscale_namespace" {
  type        = string
  default     = "tailscale"
  description = "Namespace for the Tailscale operator."
}

variable "tailscale_hostname" {
  type        = string
  default     = "oci-k8s-operator"
  description = "Hostname advertised by the Tailscale operator."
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
