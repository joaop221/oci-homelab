output "vcn_id" {
  value = oci_core_vcn.main.id
}

output "worker_subnet_id" {
  value = oci_core_subnet.workers.id
}

output "api_subnet_id" {
  value = oci_core_subnet.api.id
}

output "bastion_id" {
  value = var.create_bastion ? oci_bastion_bastion.main[0].id : null
}
