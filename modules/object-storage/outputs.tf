output "velero_bucket_name" {
  value = var.create_velero_bucket ? oci_objectstorage_bucket.velero[0].name : null
}

output "velero_s3_access_key" {
  value     = var.deploy_addons ? oci_identity_customer_secret_key.velero[0].id : null
  sensitive = true
}

output "velero_s3_secret_key" {
  value     = var.deploy_addons ? oci_identity_customer_secret_key.velero[0].key : null
  sensitive = true
}
