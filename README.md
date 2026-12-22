# Homelab on Oracle Cloud

Bastion (x86, also doing NAT) in the public subnet; k3s (A1 ARM, 2 OCPU/12 GB) and NFS (x86) in the private subnet.
Disks: 3 x 50 GB boot volumes + 50 GB data volume = 200 GB.

## Prerequisites
1. In your Tailscale policy file:

       "tagOwners": {
         "tag:k8s-operator": [],
         "tag:k8s": ["tag:k8s-operator"]
       }

2. Create an OAuth client with the `tag:k8s-operator` tag and write access to Devices Core, Auth Keys and Services.
3. Configure `~/.oci/config` (`oci setup config`).

## Deploy
    cp terraform.tfvars.example terraform.tfvars   # edit it
    terraform init
    terraform plan
    terraform apply

cloud-init takes a few minutes. To check (connect with the `ssh_k8s` output command):

    cloud-init status --wait
    sudo k3s kubectl get pods -A
    sudo k3s kubectl apply -f examples.yaml   # after copying k8s/examples.yaml over and setting the image

## Caveats
- The Tailscale secret is stored in the tfstate and in the VM user_data. Protect your state.
- Changing `game_udp_ports` changes cloud-init and may recreate the bastion. Review the plan.
- NFS is a single point of failure: keep backups.
- Chart versions are not pinned. After the first deploy, add `version:` to each HelmChart.
- "Out of host capacity" on A1: try another `ad_index` (if your region has one) or retry later.
