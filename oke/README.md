# Existing OKE cluster

This is an independent Terraform root for adopting and hardening an existing OKE cluster. It does not share state with the parent k3s/NFS root. It uses explicit imports for existing OCI resources and Kubernetes objects; review every plan before applying.

## What it manages

- OKE control-plane version and imported node pools. Node image IDs are inputs so pool upgrades can be staged.
- Imported ingress rules in OCI NSGs and imported security lists. Security-list inputs must include **all** current ingress and egress rules.
- `Retain` policy on the named PersistentVolumes.
- A daily Velero backup schedule and an OCI Object Storage bucket, using the OCI S3-compatible endpoint and a pre-created Kubernetes credentials Secret.
- Tailscale operator Helm release.
- Optional deletion of the old TCP/445 NSG rule and unused `smb` StorageClass.

The 6443 rule is left unchanged by default. The source only changes when `restrict_api_access = true`; do that only after confirming the operator works and the remaining administration path will continue to reach the API.

## Before planning

1. Confirm the current cluster and node-pool versions, shapes, node counts, images, placement subnets/ADs, NSGs, and every rule in each security list to be managed. `oci ce cluster get` and `oci ce node-pool get` are read-only inventory commands.
2. Confirm whether each rule lives in an NSG or a security list. Populate only the matching inputs. Do not import a security list unless its complete current rule set is represented.
3. Confirm no PV references the legacy `smb` StorageClass before removing it.
4. Create the Tailscale OAuth client described in the repository's main README.
5. Create the Velero namespace and S3-compatible credentials Secret before the first Helm install. The Secret must contain a key named `cloud` with the AWS-compatible access-key configuration. Do not put Object Storage keys in this repository.
6. Configure a remote, encrypted Terraform backend before using this root in a shared or production workflow. The Tailscale OAuth secret is still recorded in Terraform/Helm state.

Copy `terraform.tfvars.example` to `terraform.tfvars` and fill it from the inventory. The sample values are placeholders.

## Import and review

```sh
cd oke
terraform init
terraform validate
terraform plan
```

The import blocks adopt the cluster, pools, security lists/rules, and `smb` StorageClass. The first plan may also include the intended control-plane version and ingress-source changes. Verify that it contains no replacement or unrelated rule removal before applying. Do not use the parent directory's Terraform state or apply its plan to this cluster.

## Staged node-pool upgrade

1. Back up and test a restore before upgrading.
2. Set `cluster.target_version` and the `arm-system` pool's matching `node_image_id`; keep the workload pool's current image ID. Review the cycling settings and plan.
3. Apply only after reviewing the plan. Wait for the system pool to become healthy.
4. Set the `arm-workloads` pool's matching image ID and plan/apply that change separately.
5. Preserve current shape, count, placement, and network settings. An image ID must match the target OKE version and node shape. A surge node can consume additional quota/cost.

The node pool's Kubernetes version is derived by OCI from its image; the provider exposes it as computed. Select the correct node image for each pool rather than trying to set a pool version directly.
Use `cycle_modes` supported by the target OKE region and node shape. Compare all imported settings in the plan before applying.

## Destructive/conditional changes

- **TCP/445 rule:** first import with both retirement flags `false`, review/apply the import, then enable the matching flag and review/apply the deletion. For a security-list rule, set `smb_security_list_rule_key` to its key in the complete rule inventory before enabling `retire_smb_security_list_rule`.
- **SMB StorageClass:** import with `remove_smb_storage_class = false`; confirm no PV/PVC uses it; then set it to `true` and review/apply the deletion.
- **API 6443:** set `api_rule_key` to the exact imported rule key and `restrict_api_access = true` only after verifying Tailscale API access. Use the intended trusted source in that rule's target `source`/`target_source`.
- **PV retention:** configure `persistent_volume_names` with PV names (not PVC names). The manifest updates only `spec.persistentVolumeReclaimPolicy`.

Velero file-system backup only covers volumes mounted by running pods. Stopped game workloads still need to be started for a backup; validate the schedule with a test backup and restore.
