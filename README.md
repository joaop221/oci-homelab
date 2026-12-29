# OKE v3: private cluster, NFS, and Velero

This repository provisions a new OKE cluster, an NFS server, and optional Kubernetes addons, all managed from the repository root. The former standalone k3s and import-first OKE configurations have been removed.

## What it creates

- A configurable private VCN, worker subnet, private OKE API subnet, NAT egress, and OCI managed Bastion (the latter two can be disabled).
- A basic OKE cluster with a configurable private or public API endpoint and two separately sized ARM Ampere A1 Flex node pools.
- An x86 AMD `VM.Standard.E2.1.Micro` NFS server with a configurable, separately attached block volume.
- A private Object Storage bucket for Velero, which can be disabled if an existing bucket is used.
- An optional local module in `modules/kubernetes-addons/` installs Helm releases for Tailscale, Velero with filesystem backups and a daily schedule, and the NFS CSI driver plus its `nfs` StorageClass. Set `deploy_addons = true` to include it in the root Terraform state and apply.

## Free-tier sizing and billing

Defaults are intentionally small: two A1 nodes at 1 OCPU/6 GB each, a 1/8-OCPU 1-GB AMD micro VM, 50-GB boot volumes per node and NFS VM, and a 50-GB NFS data volume. This uses 2 of the 4 Always Free A1 OCPUs, 12 of 24 GB A1 memory, and exactly 200 GB of block storage. The plan guardrail checks the configured A1 node pools and these boot/data volumes; it cannot account for resources outside this Terraform state or guarantee that Oracle will classify every resource as free. Leave headroom for other instances and volumes already using your tenancy's free allowances.

`enforce_free_tier_limits` is on by default. Keep it on for the Free Tier configuration. Disabling it only removes Terraform's checks; it does not cap billing. Always Free capacity and eligible shapes vary by region and availability domain. OKE node images, Kubernetes versions, service quotas, and compute capacity must be available in the selected region. Pay As You Go and Free Trial accounts can still incur charges when resources or usage exceed their free allowances. Check Oracle Cloud cost-estimation and usage pages before applying, including Object Storage usage and public IP/NAT traffic.

The private API default means Terraform must run from a machine with network access to the VCN when `deploy_addons = true`. The managed Bastion service only opens SSH sessions to target instances; it does not automatically provide a route or tunnel to the OKE API. If NAT is disabled, configure another egress path before expecting nodes to download images or packages.

## Prerequisites

1. Configure the OCI CLI profile and install Terraform, OCI CLI, `kubectl`, and Helm. Use an OKE node image that matches both the ARM architecture and the selected Kubernetes version.
2. Select an available OKE Kubernetes version and the matching ARM64 OKE node image OCID in the region. Set both in `terraform.tfvars`; the node image must match the cluster version.
3. Configure `terraform.tfvars` from `terraform.tfvars.example`. Set the Object Storage namespace, SSH public key, and your current public IP as `admin_cidr`.
4. To deploy addons, create a Tailscale OAuth client permitted to manage the operator's tagged devices. Keep its credentials in the ignored root `terraform.tfvars`.
5. Create OCI S3-compatible customer secret keys for Object Storage. Keep them out of source control and Terraform state.

## Deploy infrastructure

```sh
cp terraform.tfvars.example terraform.tfvars
terraform init
terraform validate
terraform plan
terraform apply
```

Keep `deploy_addons = false` for the first apply of a new cluster. Inspect the entire plan, particularly volume sizes, node shapes/counts, the private route table, and the selected images. Wait for the OKE nodes and NFS cloud-init to become ready before proceeding. `nfs_private_ip`, `bastion_id`, and `cluster_id` are Terraform outputs.

Create the kubeconfig:

```sh
oci ce cluster create-kubeconfig \
  --cluster-id "$(terraform output -raw cluster_id)" \
  --file ~/.kube/config \
  --region "$(terraform output -raw region)" \
  --token-version 2.0.0
```

If `cluster_api_private = true`, run this command and any apply with `deploy_addons = true` from a machine that can route to the private API endpoint. `region` is also present in the input tfvars.

## Set up Velero credentials and install charts

Before enabling `deploy_addons`, create the `velero-credentials` secret in the target cluster. The secret's `cloud` key must contain the AWS-compatible credentials file for OCI's S3-compatible API, for example:

```ini
[default]
aws_access_key_id=YOUR_CUSTOMER_SECRET_KEY_ACCESS_KEY
aws_secret_access_key=YOUR_CUSTOMER_SECRET_KEY_SECRET
```

Keep the file outside the repository. Fill the chart versions, plugin image, and Tailscale OAuth credentials in the ignored root `terraform.tfvars`, set `deploy_addons = true`, and apply from the repository root:

```sh
kubectl create namespace velero --dry-run=client -o yaml | kubectl apply -f -
kubectl -n velero create secret generic velero-credentials \
  --from-file=cloud=/secure/path/velero-cloud-credentials

terraform plan
terraform apply
```

For a new cluster, this is a second apply from the root: the cluster and kubeconfig must exist, and the Velero credentials Secret must be created first. If the cluster is already reachable and the kubeconfig and Secret exist, enable `deploy_addons` to include the addons in the same root apply as other infrastructure changes.

Velero's `defaultVolumesToFsBackup` and node agent enable file-system backups of pod-mounted volumes, including future PVs. This is not a storage-level snapshot: a volume must be mounted by a running pod for file-system backup. Validate a backup and restore before relying on the schedule. The NFS CSI provisioner creates subdirectories under `/srv/nfs`; `reclaimPolicy = Retain` preserves them when a PVC is removed.

## Bastion access and lifecycle

Use the OCI Console or CLI to create a short-lived managed SSH session targeting the NFS instance or a worker. For the NFS VM, use the `bastion_id` and `nfs_instance_id` outputs with `oci bastion session create-managed-ssh`. The default SSH ingress is limited to the VCN, while the managed Bastion client allow-list uses `admin_cidr`.

The NFS data volume is separate from the VM boot volume. When growing it, extend the filesystem on the NFS VM after applying (for ext4: `sudo resize2fs /dev/oracleoci/oraclevdb`). Tailscale OAuth credentials can be retained in the root Terraform state. Back up state and data before destroying the infrastructure. No remote Terraform backend is configured; protect and back up the local state file.
