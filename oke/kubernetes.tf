resource "kubernetes_manifest" "retain_pv" {
  for_each = var.persistent_volume_names

  manifest = {
    apiVersion = "v1"
    kind       = "PersistentVolume"
    metadata = {
      name = each.value
    }
    spec = {
      persistentVolumeReclaimPolicy = "Retain"
    }
  }
}

resource "kubernetes_storage_class_v1" "legacy_smb" {
  count = var.remove_smb_storage_class ? 0 : 1

  metadata {
    name = var.smb_storage_class_name
  }

  storage_provisioner = var.smb_storage_provisioner

  lifecycle {
    ignore_changes = all
  }
}

import {
  for_each = var.remove_smb_storage_class ? {} : { legacy = var.smb_storage_class_name }
  to       = kubernetes_storage_class_v1.legacy_smb[0]
  id       = each.value
}

resource "helm_release" "tailscale_operator" {
  name             = "tailscale-operator"
  repository       = "https://pkgs.tailscale.com/helmcharts"
  chart            = "tailscale-operator"
  version          = var.tailscale_chart_version
  namespace        = var.tailscale_namespace
  create_namespace = true

  set_sensitive = [
    {
      name  = "oauth.clientId"
      value = var.tailscale_client_id
    },
    {
      name  = "oauth.clientSecret"
      value = var.tailscale_client_secret
    },
  ]

  set = [
    {
      name  = "operatorConfig.hostname"
      value = var.tailscale_hostname
    },
  ]
}

resource "helm_release" "velero" {
  name             = "velero"
  repository       = "https://vmware-tanzu.github.io/helm-charts"
  chart            = "velero"
  version          = var.velero_chart_version
  namespace        = var.velero_namespace
  create_namespace = true

  values = [
    yamlencode({
      credentials = {
        existingSecret = var.velero_credentials_secret_name
      }
      configuration = {
        backupStorageLocation = [{
          name     = "default"
          provider = "aws"
          bucket   = oci_objectstorage_bucket.velero.name
          config = {
            region           = var.region
            s3Url            = var.velero_s3_endpoint
            s3ForcePathStyle = "true"
          }
        }]
        defaultVolumesToFsBackup = true
      }
      initContainers = [{
        name  = "velero-plugin-for-aws"
        image = var.velero_plugin_image
        volumeMounts = [{
          mountPath = "/target"
          name      = "plugins"
        }]
      }]
      deployNodeAgent = true
      schedules = {
        daily = {
          schedule = var.velero_schedule
          template = {
            ttl = var.velero_backup_ttl
          }
        }
      }
    })
  ]
}
