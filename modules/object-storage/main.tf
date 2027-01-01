resource "oci_objectstorage_bucket" "velero" {
  count          = var.create_velero_bucket ? 1 : 0
  compartment_id = coalesce(var.velero_bucket_compartment_ocid, var.compartment_ocid)
  name           = var.velero_bucket_name
  namespace      = var.object_storage_namespace
  access_type    = "NoPublicAccess"
  storage_tier   = "Standard"
  freeform_tags  = var.freeform_tags
}

resource "oci_identity_user" "velero" {
  count          = var.deploy_addons ? 1 : 0
  compartment_id = coalesce(var.tenancy_ocid, var.compartment_ocid)
  name           = var.velero_iam_user_name
  description    = "Dedicated Object Storage user for Velero backups."
  freeform_tags  = var.freeform_tags
}

resource "oci_identity_user_capabilities_management" "velero" {
  count                        = var.deploy_addons ? 1 : 0
  user_id                      = oci_identity_user.velero[0].id
  can_use_api_keys             = false
  can_use_auth_tokens          = false
  can_use_console_password     = false
  can_use_customer_secret_keys = true
  can_use_smtp_credentials     = false
}

resource "oci_identity_group" "velero" {
  count          = var.deploy_addons ? 1 : 0
  compartment_id = coalesce(var.tenancy_ocid, var.compartment_ocid)
  name           = var.velero_iam_group_name
  description    = "Restricted Object Storage access for Velero backups."
  freeform_tags  = var.freeform_tags
}

resource "oci_identity_user_group_membership" "velero" {
  count    = var.deploy_addons ? 1 : 0
  group_id = oci_identity_group.velero[0].id
  user_id  = oci_identity_user.velero[0].id
}

resource "oci_identity_policy" "velero" {
  count          = var.deploy_addons ? 1 : 0
  compartment_id = coalesce(var.tenancy_ocid, var.compartment_ocid)
  name           = var.velero_iam_policy_name
  description    = "Limit Velero Object Storage access to its backup bucket."
  freeform_tags  = var.freeform_tags
  statements = [
    format(
      "Allow group %s to read buckets in compartment id %s where target.bucket.name = '%s'",
      var.velero_iam_group_name,
      coalesce(var.velero_bucket_compartment_ocid, var.compartment_ocid),
      var.velero_bucket_name
    ),
    format(
      "Allow group %s to manage objects in compartment id %s where target.bucket.name = '%s'",
      var.velero_iam_group_name,
      coalesce(var.velero_bucket_compartment_ocid, var.compartment_ocid),
      var.velero_bucket_name
    )
  ]

  depends_on = [oci_identity_user_group_membership.velero]
}

resource "oci_identity_customer_secret_key" "velero" {
  count        = var.deploy_addons ? 1 : 0
  display_name = "velero-object-storage"
  user_id      = oci_identity_user.velero[0].id

  depends_on = [
    oci_identity_policy.velero,
    oci_identity_user_capabilities_management.velero
  ]
}
