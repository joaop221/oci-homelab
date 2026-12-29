# OKE v3: private cluster, NFS, and Velero

This repository provisions an OKE cluster, an NFS server, and optional Kubernetes addons through focused Terraform modules: `modules/network` (VCN, subnets, gateways, security lists, and Bastion), `modules/compute` (NFS server and data volume), `modules/oke` (cluster, node pools, and access outputs), and `modules/object-storage` (Velero bucket and IAM access). The former standalone k3s and import-first OKE configurations have been removed.

## What it creates

- A configurable private VCN, worker subnet, private OKE API subnet, NAT egress, and OCI managed Bastion (the latter two can be disabled).
- A basic OKE cluster with a configurable private or public API endpoint and two separately sized ARM Ampere A1 Flex node pools.
- An x86 AMD `VM.Standard.E2.1.Micro` NFS server with a configurable, separately attached block volume.
- A private Object Storage bucket for Velero, which can be disabled if an existing bucket is used.
- When `deploy_addons = true`, a dedicated IAM user, group, bucket-scoped policy, and S3-compatible Customer Secret Key for Velero. The key is passed to the optional local module in `modules/kubernetes-addons/`, which creates the Kubernetes Secret and installs Tailscale, Velero, and the NFS CSI driver plus its `nfs` StorageClass.

The root configuration wires the modules together and retains the public input variables and output names.

## Free-tier sizing and billing

Defaults are intentionally small: two A1 nodes at 1 OCPU/6 GB each, a 1/8-OCPU 1-GB AMD micro VM, 50-GB boot volumes per node and NFS VM, and a 50-GB NFS data volume. This uses 2 of the 4 Always Free A1 OCPUs, 12 of 24 GB A1 memory, and exactly 200 GB of block storage. The plan guardrail checks the configured A1 node pools and these boot/data volumes; it cannot account for resources outside this Terraform state or guarantee that Oracle will classify every resource as free. Leave headroom for other instances and volumes already using your tenancy's free allowances.

`enforce_free_tier_limits` is on by default. Keep it on for the Free Tier configuration. Disabling it only removes Terraform's checks; it does not cap billing. Always Free capacity and eligible shapes vary by region and availability domain. OKE node images, Kubernetes versions, service quotas, and compute capacity must be available in the selected region. Pay As You Go and Free Trial accounts can still incur charges when resources or usage exceed their free allowances. Check Oracle Cloud cost-estimation and usage pages before applying, including Object Storage usage and public IP/NAT traffic.

The private API default means Terraform must run from a machine with network access to the VCN when `deploy_addons = true`. The managed Bastion service only opens SSH sessions to target instances; it does not automatically provide a route or tunnel to the OKE API. If NAT is disabled, configure another egress path before expecting nodes to download images or packages.

## Prerequisites

1. Configure the OCI CLI profile and install Terraform, OCI CLI, `kubectl`, and Helm. Use an OKE node image that matches both the ARM architecture and the selected Kubernetes version.
2. Select an available OKE Kubernetes version and the matching ARM64 OKE node image OCID in the region. Set both in `terraform.tfvars`; the node image must match the cluster version.
3. Configure `terraform.tfvars` from `terraform.tfvars.example`. Set `compartment_ocid`, the tenancy's `tenancy_ocid`, Object Storage namespace, SSH public key, and your current public IP as `admin_cidr`. If reusing a bucket in a different compartment, set `velero_bucket_compartment_ocid` too.
4. To deploy addons, create a Tailscale OAuth client permitted to manage the operator's tagged devices. Keep its credentials in the ignored root `terraform.tfvars`.
5. To deploy addons, the OCI identity used by Terraform needs permission to create IAM users, groups, user-group memberships, customer secret keys, and policies in the tenancy. The generated Velero credentials are stored in Terraform state; configure a protected remote backend and migrate the state before setting `deploy_addons = true`.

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

## Install addons and create Velero credentials

After the cluster is reachable using the kubeconfig, fill the chart versions, plugin image, and Tailscale OAuth credentials in the ignored root `terraform.tfvars`, then set `deploy_addons = true`. Terraform creates a dedicated IAM user and Customer Secret Key, grants access only to the configured backup bucket, creates the `velero-credentials` Kubernetes Secret, and installs the charts:

```sh
terraform plan
terraform apply
```

For a new cluster, this is a second apply from the root after creating the kubeconfig. The OCI identity used by Terraform must be able to create the IAM resources in the tenancy. Change `velero_iam_user_name`, `velero_iam_group_name`, or `velero_iam_policy_name` in `terraform.tfvars` if their defaults conflict with existing tenancy names.

After addons are deployed, changing `deploy_addons` back to `false` removes their Helm releases, Kubernetes Secret, IAM policy, group, user, and Customer Secret Key. Leave it enabled while you want those resources to remain managed.

Velero's `defaultVolumesToFsBackup` and node agent enable file-system backups of pod-mounted volumes, including future PVs. This is not a storage-level snapshot: a volume must be mounted by a running pod for file-system backup. Validate a backup and restore before relying on the schedule. The NFS CSI provisioner creates subdirectories under `/srv/nfs`; `reclaimPolicy = Retain` preserves them when a PVC is removed.

## Bastion access and lifecycle

Use the OCI Console or CLI to create a short-lived managed SSH session targeting the NFS instance or a worker. For the NFS VM, use the `bastion_id` and `nfs_instance_id` outputs with `oci bastion session create-managed-ssh`. The default SSH ingress is limited to the VCN, while the managed Bastion client allow-list uses `admin_cidr`.

The NFS data volume is separate from the VM boot volume. When growing it, extend the filesystem on the NFS VM after applying (for ext4: `sudo resize2fs /dev/oracleoci/oraclevdb`). Tailscale OAuth credentials and the generated Velero Customer Secret Key are retained in the root Terraform state; `sensitive` values are still present in state. OCI only returns a Customer Secret Key when it is created, so losing the state requires replacing the key and updating the Velero Secret. Back up state and data before destroying the infrastructure. No remote Terraform backend is configured; do not enable addons until you have migrated the state to a protected backend with restricted access and encryption at rest.
