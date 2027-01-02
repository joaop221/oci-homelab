variable "region" {
  type        = string
  description = "OCI home region."
}

variable "compartment_ocid" {
  type        = string
  default     = null
  description = "Existing compartment OCID when create_compartment is false."
}

variable "create_compartment" {
  type        = bool
  default     = true
  description = "Create a dedicated compartment for this deployment instead of using compartment_ocid."
}

variable "compartment_parent_ocid" {
  type        = string
  default     = null
  description = "Tenancy or parent compartment OCID under which the dedicated homelab compartment is created."
}

variable "compartment_name" {
  type        = string
  default     = "oci-homelab"
  description = "Name of the dedicated compartment created when create_compartment is true."
}

variable "compartment_description" {
  type        = string
  default     = "Compartment for OCI homelab infrastructure managed by Terraform."
  description = "Description of the dedicated compartment."
}

variable "freeform_tags" {
  type = map(string)
  default = {
    ManagedBy = "Terraform"
    Project   = "oci-homelab"
    Purpose   = "homelab"
  }
  description = "Default OCI freeform tags applied to all taggable resources created by this configuration."
}

variable "compartment_freeform_tags" {
  type        = map(string)
  default     = {}
  description = "Additional freeform tags applied only to the dedicated compartment."
}

variable "tenancy_ocid" {
  type        = string
  default     = null
  description = "Tenancy OCID required when deploy_addons creates the dedicated Velero IAM identity."
}

variable "object_storage_namespace" {
  type        = string
  default     = null
  description = "Optional Object Storage namespace for the Velero bucket. When null, discover it from OCI."
}

variable "ssh_public_key" {
  type        = string
  description = "SSH public key installed on the NFS VM."
}

variable "admin_cidr" {
  type        = string
  description = "Public client CIDR allowed to open managed Bastion sessions, usually your IP with /32."
}

variable "ad_index" {
  type        = number
  default     = 0
  description = "Zero-based availability-domain index for the NFS VM and OKE nodes."

  validation {
    condition     = var.ad_index >= 0 && floor(var.ad_index) == var.ad_index
    error_message = "ad_index must be a non-negative integer."
  }
}

variable "vcn_cidr" {
  type        = string
  default     = "10.0.0.0/16"
  description = "Private VCN IPv4 range."
}

variable "worker_subnet_cidr" {
  type        = string
  default     = "10.0.1.0/24"
  description = "Private subnet for OKE worker nodes and the NFS VM."
}

variable "api_subnet_cidr" {
  type        = string
  default     = "10.0.2.0/24"
  description = "Private subnet for the OKE control-plane endpoint."
}

variable "cluster_api_private" {
  type        = bool
  default     = true
  description = "Use a private OKE API endpoint. Terraform for addons must run from inside the VCN when enabled."
}

variable "create_bastion" {
  type        = bool
  default     = true
  description = "Create an OCI managed Bastion service targeting the private worker subnet."
}

variable "create_nat_gateway" {
  type        = bool
  default     = true
  description = "Create the NAT gateway required for private instances to download updates and container images."
}

variable "create_object_storage_service_gateway" {
  type        = bool
  default     = true
  description = "Route regional Object Storage traffic through a private OCI service gateway."
}

variable "create_velero_bucket" {
  type        = bool
  default     = true
  description = "Create a private Object Storage bucket for Velero."
}

variable "velero_bucket_name" {
  type        = string
  default     = "homelab-velero-backups"
  description = "Bucket name unique within the Object Storage namespace."
}

variable "velero_bucket_compartment_ocid" {
  type        = string
  default     = null
  description = "Optional compartment OCID for the Velero bucket; defaults to the created or configured homelab compartment."
}

variable "cluster_name" {
  type        = string
  default     = "homelab-oke"
  description = "OKE cluster name."
}

variable "kubernetes_version" {
  type        = string
  default     = null
  description = "Optional Kubernetes version. When null, use the latest version available in the selected region."
}

variable "node_image_id" {
  type        = string
  default     = null
  description = "Optional OKE-compatible ARM64 node image OCID. When null, use an Oracle Linux image available for the selected Kubernetes version."
}

variable "node_boot_volume_size_gbs" {
  type        = number
  default     = 50
  description = "Boot volume size in GB for each OKE worker node."

  validation {
    condition     = var.node_boot_volume_size_gbs >= 50
    error_message = "OKE node boot volumes must be at least 50 GB."
  }
}

variable "system_pool" {
  description = "ARM Flex system pool sizing. The default is suitable for Always Free when combined with the default general pool."
  type = object({
    size          = number
    ocpus         = number
    memory_in_gbs = number
  })
  default = {
    size          = 1
    ocpus         = 1
    memory_in_gbs = 4
  }

  validation {
    condition     = var.system_pool.size >= 1 && floor(var.system_pool.size) == var.system_pool.size && var.system_pool.ocpus >= 1 && var.system_pool.memory_in_gbs >= 4
    error_message = "The system pool needs at least one node, 1 OCPU, and 4 GB memory per node."
  }
}

variable "general_pool" {
  description = "ARM Flex general-workload pool sizing."
  type = object({
    size          = number
    ocpus         = number
    memory_in_gbs = number
  })
  default = {
    size          = 1
    ocpus         = 1
    memory_in_gbs = 8
  }

  validation {
    condition     = var.general_pool.size >= 1 && floor(var.general_pool.size) == var.general_pool.size && var.general_pool.ocpus >= 1 && var.general_pool.memory_in_gbs >= 4
    error_message = "The general pool needs at least one node, 1 OCPU, and 4 GB memory per node."
  }
}

variable "nfs_boot_volume_size_gbs" {
  type        = number
  default     = 50
  description = "NFS VM boot volume size in GB."

  validation {
    condition     = var.nfs_boot_volume_size_gbs >= 50
    error_message = "The NFS VM boot volume must be at least 50 GB."
  }
}

variable "nfs_data_volume_size_gbs" {
  type        = number
  default     = 50
  description = "Dedicated NFS data volume size in GB."

  validation {
    condition     = var.nfs_data_volume_size_gbs >= 50
    error_message = "The NFS data volume must be at least 50 GB."
  }
}

variable "nfs_private_ip" {
  type        = string
  default     = "10.0.1.10"
  description = "Reserved private IPv4 address for the NFS VM; keep it inside worker_subnet_cidr and outside OCI's reserved addresses."

  validation {
    condition     = can(cidrhost("${var.nfs_private_ip}/32", 0))
    error_message = "nfs_private_ip must be a valid IPv4 address; verify manually that it is inside worker_subnet_cidr."
  }
}

variable "enforce_free_tier_limits" {
  type        = bool
  default     = true
  description = "Fail planning when the configured A1 pools exceed 4 OCPUs/24 GB or configured block volumes exceed 200 GB."
}

variable "nfs_image_id" {
  type        = string
  default     = null
  description = "Optional Ubuntu 22.04 x86 image OCID. When null, the newest matching E2.1.Micro image is selected."
}

variable "nfs_vm_shape" {
  type        = string
  default     = "VM.Standard.E2.1.Micro"
  description = "x86 shape for the NFS server. E2.1.Micro is an Always Free eligible shape where available."
}

variable "deploy_addons" {
  type        = bool
  default     = false
  description = "Whether to install Kubernetes addons from this Terraform root."
}

variable "kubeconfig_path" {
  type        = string
  default     = "~/.kube/config"
  description = "Kubeconfig path used by the Kubernetes and Helm providers when deploy_addons is enabled."
}

variable "nfs_share" {
  type        = string
  default     = "/srv/nfs"
  description = "NFS export path used by the NFS CSI StorageClass."
}

variable "velero_s3_endpoint" {
  type        = string
  default     = null
  description = "Optional OCI S3-compatible endpoint override. Defaults to the regional namespace endpoint."
}

variable "velero_credentials_secret_name" {
  type        = string
  default     = "velero-credentials"
  description = "Kubernetes Secret in the Velero namespace containing the key `cloud`."
}

variable "velero_iam_user_name" {
  type        = string
  default     = "homelab-velero"
  description = "Unique tenancy-wide IAM user name for Velero's S3-compatible credentials."
}

variable "velero_iam_group_name" {
  type        = string
  default     = "homelab-velero"
  description = "Unique tenancy-wide IAM group name for Velero's bucket policy."
}

variable "velero_iam_policy_name" {
  type        = string
  default     = "homelab-velero-object-storage"
  description = "Unique tenancy-wide policy name for Velero's bucket access."
}

variable "velero_chart_version" {
  type        = string
  default     = "12.2.6"
  description = "Pinned Velero Helm chart version."

  validation {
    condition     = var.velero_chart_version == null ? true : can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+(-[0-9A-Za-z.-]+)?(\\+[0-9A-Za-z.-]+)?$", var.velero_chart_version))
    error_message = "velero_chart_version must be an exact semantic version, not a version range."
  }
}

variable "nfs_csi_chart_version" {
  type        = string
  default     = "4.13.6"
  description = "Pinned NFS CSI Helm chart version."

  validation {
    condition     = var.nfs_csi_chart_version == null ? true : can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+(-[0-9A-Za-z.-]+)?(\\+[0-9A-Za-z.-]+)?$", var.nfs_csi_chart_version))
    error_message = "nfs_csi_chart_version must be an exact semantic version, not a version range."
  }
}

variable "velero_plugin_image" {
  type        = string
  default     = "velero/velero-plugin-for-aws:v1.14.5@sha256:10e721576fcdad8b3cf2824015f8bab859d86282bb70f4492be80bec00ff5d84"
  description = "Velero AWS plugin image pinned by sha256 digest."

  validation {
    condition     = var.velero_plugin_image == null ? true : can(regex("@sha256:[0-9a-fA-F]{64}$", var.velero_plugin_image))
    error_message = "velero_plugin_image must end in @sha256: followed by a 64-character hexadecimal digest."
  }
}

variable "velero_schedule" {
  type        = string
  default     = "0 2 * * *"
  description = "Cron schedule for Velero backups."
}

variable "velero_backup_ttl" {
  type        = string
  default     = "168h"
  description = "Velero backup retention duration."
}

variable "tailscale_chart_version" {
  type        = string
  default     = "1.106.6"
  description = "Pinned Tailscale operator Helm chart version."

  validation {
    condition     = var.tailscale_chart_version == null ? true : can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+(-[0-9A-Za-z.-]+)?(\\+[0-9A-Za-z.-]+)?$", var.tailscale_chart_version))
    error_message = "tailscale_chart_version must be an exact semantic version, not a version range."
  }
}

variable "tailscale_client_id" {
  type        = string
  default     = null
  sensitive   = true
  description = "Tailscale OAuth client ID, required when deploy_addons is enabled."
}

variable "tailscale_client_secret" {
  type        = string
  default     = null
  sensitive   = true
  description = "Tailscale OAuth client secret, required when deploy_addons is enabled."
}

variable "tailscale_hostname" {
  type        = string
  default     = "oci-oke-operator"
  description = "Hostname advertised by the Tailscale operator."
}
