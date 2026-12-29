output "nfs_instance_id" {
  value = oci_core_instance.nfs.id
}

output "nfs_private_ip" {
  value = oci_core_instance.nfs.private_ip
}

output "nfs_data_volume_gbs" {
  value = oci_core_volume.nfs_data.size_in_gbs
}
