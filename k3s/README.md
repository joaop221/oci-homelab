# Homelab on Oracle Cloud

This directory contains the legacy k3s + NFS Terraform configuration. The repository root now provisions the OKE v3 environment. For a separately state-managed, import-first OKE configuration, see [`oke/`](../oke/README.md). Do not apply this configuration to the OKE account.

The k3s and NFS instances run in a private subnet with no public IPs or inbound Internet access. Outbound Internet traffic (package installation and Tailscale) uses an OCI NAT Gateway. SSH access is provided by the managed OCI Bastion service; it does not require a Bastion VM.

Disks: 2 x 50 GB boot volumes + 100 GB NFS data volume = 200 GB.

## Prerequisites

1. In your Tailscale policy file:

       "tagOwners": {
         "tag:k8s-operator": [],
         "tag:k8s": ["tag:k8s-operator"]
       }

2. Create an OAuth client with the `tag:k8s-operator` tag and write access to Devices Core, Auth Keys and Services.
3. Configure `~/.oci/config` (`oci setup config`) and install the OCI CLI.
4. Set `region`, `compartment_ocid`, `ssh_public_key`, `admin_cidr`, `tailscale_client_id` and `tailscale_client_secret` in `terraform.tfvars`. `admin_cidr` must be your current public IP with a `/32`.
5. Remove the obsolete `game_udp_ports` entry from an existing `terraform.tfvars`.

## Deploy

    terraform init
    terraform plan
    terraform apply

The plan removes the old public Bastion instance/subnet and creates the managed Bastion and NAT Gateway. Review the plan before applying, especially when migrating an existing deployment. Cloud-init takes a few minutes.

## SSH access

Create a short-lived managed SSH session to k3s (the public key file must match `ssh_public_key`):

    SESSION_ID=$(oci bastion session create-managed-ssh \
      --bastion-id "$(terraform output -raw bastion_id)" \
      --target-resource-id "$(terraform output -raw k8s_instance_id)" \
      --target-os-username ubuntu \
      --ssh-public-key-file ~/.ssh/id_ed25519.pub \
      --session-ttl 3600 \
      --query 'data.id' --raw-output)
    oci bastion session get --session-id "$SESSION_ID" \
      --query 'data."ssh-metadata".command' --raw-output

Use the SSH command returned by the final command. To administer NFS, replace `k8s_instance_id` with `nfs_instance_id`. Managed SSH requires the OpenSSH server and Oracle Cloud Agent on the target.

## k3s and NFS

After connecting to k3s, wait for cloud-init. Copy `k8s/examples.yaml` to the instance, replace `YOUR_ARM64_IMAGE`, then apply it:

    cloud-init status --wait
    sudo k3s kubectl get pods -A
    sudo k3s kubectl apply -f examples.yaml

The NFS share is private to the VCN, and OCI security rules allow NFS traffic only from the k3s node. The Tailscale operator is useful for exposing Kubernetes Services to your tailnet, but it is not the right place to host this standalone NFS server. If remote tailnet clients need NFS mounts, install Tailscale directly on the NFS VM and explicitly allow tailnet clients in the NFS export and OCI security rules. That avoids routing NFS through the Kubernetes cluster and its availability boundary.

When expanding an existing NFS volume, run `sudo resize2fs /dev/oracleoci/oraclevdb` on the NFS VM after Terraform applies the new size so ext4 can use the added capacity.

## Caveats

- The Tailscale secret is stored in the Terraform state and in the k3s VM user data. Protect your state.
- No game UDP ports are exposed to the Internet. The example game Service is available through Tailscale only.
- NFS is a single point of failure: keep backups.
- Chart versions are not pinned. After the first deploy, add `version:` to each HelmChart.
- "Out of host capacity" on A1: try another `ad_index` (if your region has one) or retry later.
