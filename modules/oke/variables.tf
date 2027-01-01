variable "compartment_ocid" { type = string }
variable "availability_domain" { type = string }
variable "cluster_name" { type = string }
variable "kubernetes_version" { type = string }
variable "cluster_api_private" { type = bool }
variable "node_image_id" { type = string }
variable "ssh_public_key" { type = string }
variable "system_pool" {
  type = object({
    size          = number
    ocpus         = number
    memory_in_gbs = number
  })
}
variable "general_pool" {
  type = object({
    size          = number
    ocpus         = number
    memory_in_gbs = number
  })
}
variable "node_boot_volume_size_gbs" { type = number }
variable "region" { type = string }
variable "vcn_id" { type = string }
variable "api_subnet_id" { type = string }
variable "worker_subnet_id" { type = string }
variable "freeform_tags" { type = map(string) }
