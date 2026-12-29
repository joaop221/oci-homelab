resource "helm_release" "tailscale_operator" {
  name             = "tailscale-operator"
  repository       = "https://pkgs.tailscale.com/helmcharts"
  chart            = "tailscale-operator"
  version          = var.tailscale_chart_version
  namespace        = "tailscale"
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

resource "helm_release" "nfs_csi" {
  name             = "csi-driver-nfs"
  repository       = "https://raw.githubusercontent.com/kubernetes-csi/csi-driver-nfs/master/charts"
  chart            = "csi-driver-nfs"
  version          = var.nfs_csi_chart_version
  namespace        = "kube-system"
  create_namespace = false
}

resource "kubernetes_storage_class_v1" "nfs" {
  metadata {
    name = "nfs"
  }

  storage_provisioner = "nfs.csi.k8s.io"
  reclaim_policy      = "Retain"
  mount_options       = ["nfsvers=4.1"]

  parameters = {
    server = var.nfs_server
    share  = var.nfs_share
  }

  depends_on = [helm_release.nfs_csi]
}

resource "helm_release" "velero" {
  name             = "velero"
  repository       = "https://vmware-tanzu.github.io/helm-charts"
  chart            = "velero"
  version          = var.velero_chart_version
  namespace        = "velero"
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
          bucket   = var.velero_bucket_name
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
