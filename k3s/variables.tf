variable "region" { type = string }
variable "compartment_ocid" { type = string }
variable "ssh_public_key" { type = string }

variable "admin_cidr" {
  type        = string
  description = "Your public IP with /32, allowed to create OCI Bastion sessions"
}

variable "ad_index" {
  type    = number
  default = 0
}

variable "tailscale_client_id" { type = string }
variable "tailscale_client_secret" {
  type      = string
  sensitive = true
}
