# OCI Homelab

An infrastructure project for students and small projects that want to use Oracle Cloud Infrastructure efficiently, at low cost and possibly within Oracle's Always Free allowances, without sacrificing a sophisticated setup.

This repository uses Terraform to provision a private Oracle Kubernetes Engine (OKE) cluster, a networked NFS server, and optional Kubernetes backups and private connectivity addons.

## Features

- Private VCN with configurable worker and OKE API subnets
- Private or public OKE API endpoint
- Two configurable ARM Flex node pools
- Managed OCI Bastion for private instance access
- NAT gateway for private instance egress
- Optional Service Gateway for private access to regional Object Storage (enabled by default)
- Dedicated NFS server and block storage volume
- Optional private Object Storage bucket for Velero backups
- Optional Tailscale Kubernetes operator
- Optional NFS CSI StorageClass
- Optional Velero backups with scheduled daily backups
- Optional Terraform guardrails for Always Free CPU, memory, and block storage limits

## Architecture

- **OCI network:** VCN, worker subnet, private OKE API subnet, security lists, route tables, NAT gateway, Object Storage Service Gateway, and optional managed Bastion
- **OKE:** Private or public Kubernetes control-plane endpoint and two ARM A1 Flex node pools
- **NFS server:** x86 AMD Always Free-compatible micro VM with separate boot and data volumes
- **Object Storage:** Private bucket used as the Velero backup destination
- **Kubernetes addons:** Tailscale operator, NFS CSI driver, and Velero
- **Terraform:** Modules the infrastructure and addon lifecycle

```mermaid
flowchart TB
    Admin[Administrator]

    subgraph OCI[Oracle Cloud Infrastructure]
        Bastion[Managed Bastion]

        subgraph VCN[VCN]
            NAT[NAT Gateway]
            ServiceGateway[Object Storage Service Gateway]

            subgraph WorkerSubnet[Worker Subnet]
                OKE1[OKE system pool]
                OKE2[OKE general pool]
                NFS[NFS server]
            end

            APISubnet[OKE API subnet]

            subgraph K8s[OKE cluster]
                Tailscale[Tailscale operator]
                CSI[NFS CSI driver]
                Velero[Velero]
            end
        end

        ObjectStorage[Object Storage<br/>Velero bucket]
    end

    Admin --> Bastion
    Bastion --> NFS
    Bastion --> OKE1
    APISubnet --> K8s
    NFS --> WorkerSubnet
    NAT --> VCN
    CSI --> NFS
    Velero --> ServiceGateway --> ObjectStorage
```

## Prerequisites

- An OCI account and either an existing compartment or permission to create a dedicated compartment
- OCI CLI configured with a usable profile
- Terraform
- `kubectl`
- Helm
- A supported OKE Kubernetes version and matching ARM64 node image OCID
- An SSH public key
- Network access to the private OKE API if the private API endpoint is retained

Addon charts and the Velero plugin image have fixed, pinned defaults. Override them only when intentionally testing or upgrading to new artifacts.

## Quick start

1. Copy the example configuration:

```sh
cp terraform.tfvars.example terraform.tfvars
```

2. Update `terraform.tfvars` with your OCI values:

- `region`
- `tenancy_ocid`
- `compartment_parent_ocid` (tenancy OCID or an existing parent compartment OCID)
- `object_storage_namespace` (optional; discovered automatically from OCI when omitted)
- `ssh_public_key`
- `admin_cidr`
- A globally unique `velero_bucket_name`

The configuration applies the `freeform_tags` map to all created OCI resources that support tagging. Its defaults identify Terraform management, the project, and its homelab purpose; override the map in `terraform.tfvars` to suit your inventory. Tags can be assigned only to OCI resources whose service supports them, so Terraform helper objects, volume attachments, IAM membership/capability/customer-key objects, and Kubernetes/Helm addon resources are not tagged by OCI tags. OCI also creates some resources implicitly, such as the NFS VM boot volume and OKE worker infrastructure, which these Terraform resource schemas do not expose for tagging. When creating a dedicated compartment, `compartment_freeform_tags` can add or override tags on that compartment only.

The example creates a dedicated `oci-homelab` compartment, tagged as Terraform-managed. The identity used by Terraform needs permission to create compartments under the selected parent and permission to manage the infrastructure resources in the new compartment. Terraform blocks compartment destruction by default and errors if the configured name already exists, rather than implicitly adopting an existing compartment. To continue using an existing compartment, set `create_compartment = false` and provide its OCID in `compartment_ocid`.

The Velero bucket uses the created compartment by default, or the configured existing compartment when compartment creation is disabled. Set `velero_bucket_compartment_ocid` only to place the bucket in a different compartment; the bucket and its IAM policy use the same selected compartment.

Use your current public IP as `admin_cidr`, for example `203.0.113.10/32`.
Terraform selects the latest OKE-supported Kubernetes version and a compatible ARM64 Oracle Linux node image for the configured region. Set `kubernetes_version` and `node_image_id` explicitly in `terraform.tfvars` if you want to pin them.

3. Initialize and validate Terraform:

```sh
terraform init
terraform validate
terraform plan
```

4. Keep `deploy_addons = false` for the initial infrastructure deployment and apply:

```sh
terraform apply
```

Review the plan carefully, especially CPU, memory, volume sizes, node images, and network settings.

5. Create kubeconfig access:

```sh
oci ce cluster create-kubeconfig \
  --cluster-id "$(terraform output -raw cluster_id)" \
  --file ~/.kube/config \
  --region "$(terraform output -raw region)" \
  --token-version 2.0.0
```

When `cluster_api_private = true`, run Terraform and `kubectl` from a machine that can route to the private OKE API endpoint.

## Install addons

The infrastructure is deployed in a first phase with `deploy_addons = false`. After the cluster is reachable, configure the addon values in `terraform.tfvars`:

```hcl
deploy_addons             = true
kubeconfig_path           = "~/.kube/config"
velero_plugin_image       = "velero/velero-plugin-for-aws:v1.14.5@sha256:10e721576fcdad8b3cf2824015f8bab859d86282bb70f4492be80bec00ff5d84"
velero_chart_version      = "12.2.6"
nfs_csi_chart_version     = "4.13.6"
tailscale_chart_version   = "1.106.6"
tailscale_client_id       = "SET_LOCALLY"
tailscale_client_secret   = "SET_LOCALLY"
```

The defaults pin Velero chart 12.2.6 (Velero 1.18.2), NFS CSI chart 4.13.6, Tailscale chart 1.106.6, and Velero AWS plugin v1.14.5 by multi-platform image digest. Chart variables accept exact semantic versions only, and the NFS CSI chart is fetched from the matching upstream release tag.

Create a Tailscale OAuth client authorized to manage the operator's tagged devices, then apply:

```sh
terraform plan
terraform apply
```

The addon phase creates:

- A dedicated IAM user and group for Velero
- A bucket-scoped IAM policy
- A Customer Secret Key for OCI Object Storage's S3-compatible API
- The `velero-credentials` Kubernetes Secret
- The Tailscale operator
- The NFS CSI driver and `nfs` StorageClass
- Velero with daily backups and pod-volume file-system backups

Changing `deploy_addons` back to `false` removes the addons and their generated IAM and Kubernetes resources.

## Cost and Always Free limits

The defaults use up to:

- 2 OCPUs and 12 GB memory across two ARM A1 Flex worker nodes
- Two 50 GB worker boot volumes
- 50 GB for the NFS VM boot volume
- 50 GB for the separate NFS data volume

This remains within the project's configured 4-OCPU, 24-GB, and 200-GB free-tier guardrails, subject to OCI regional availability and existing tenancy usage.

`enforce_free_tier_limits = true` prevents Terraform from planning beyond these A1 and block-storage thresholds. It is not a billing cap and does not account for resources outside this Terraform state. Always Free eligibility, capacity, and quotas vary by region and availability domain. Check the OCI cost, usage, and quota pages before applying.

Regional Object Storage traffic uses a Service Gateway by default, keeping it on Oracle's network instead of sending it through the NAT Gateway. This does not remove Object Storage storage or request charges. The NAT Gateway remains available for internet access such as downloading images and updates. Set `create_object_storage_service_gateway = false` to disable this route.

## Outputs and access

Useful Terraform outputs include:

- `compartment_ocid`
- `cluster_id`
- `cluster_api_endpoint`
- `kubeconfig_command`
- `nfs_instance_id`
- `nfs_private_ip`
- `nfs_data_volume_gbs`
- `bastion_id`
- `velero_bucket_name`

Use the OCI Console or OCI CLI to create a short-lived managed SSH session targeting the NFS instance or an OKE worker. Bastion access is limited by `admin_cidr`.

The NFS data volume is separate from the NFS VM boot volume. After extending the data volume, resize the filesystem on the NFS VM where necessary:

```sh
sudo resize2fs /dev/oracleoci/oraclevdb
```

## Backup and storage notes

- Velero is configured with `defaultVolumesToFsBackup = true`.
- The default backup schedule is `0 2 * * *`, and the default retention period is 168 hours.
- Pod-mounted volumes must be accessible by a running pod for file-system backup.
- Test a backup and restore before relying on the schedule.
- The NFS CSI provisioner creates subdirectories under `/srv/nfs`.
- NFS root requests are squashed to the unprivileged `65534` account; recreate or manually update existing NFS instances to apply this export change.
- The `nfs` StorageClass uses `reclaimPolicy = Retain`.

## Terraform state

No backend is configured, so Terraform uses local state by default. To use remote state, configure a backend supported by Terraform (for example, OCI Object Storage, S3, or HCP Terraform)

When migrating existing local state, run `terraform init -migrate-state`. Create the remote bucket or workspace separately, restrict access, enable encryption and versioning, and keep the backend outside the resources managed by this project.

Terraform state contains sensitive addon values and Velero credentials. OCI returns a Customer Secret Key only when it is created, so losing state after enabling addons requires replacing the key and updating the Kubernetes Secret.

Compartment creation is enabled by default. For an existing deployment that uses an existing compartment, explicitly set `create_compartment = false` and provide its OCID in `compartment_ocid`; changing the compartment used by existing resources can recreate them, so review the plan and handle any state migration explicitly. The managed compartment uses Terraform's `prevent_destroy` safeguard; remove that lifecycle guard only for an intentional teardown after reviewing the destroy plan.

## Destroy

Back up infrastructure data and Terraform state before destroying the project. The managed compartment has a `prevent_destroy` lifecycle guard, so remove that guard from `oci_identity_compartment.homelab` only when intentionally deleting the compartment after its resources are removed.

```sh
terraform destroy
```
