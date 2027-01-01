data "oci_core_images" "nfs" {
  count                    = var.nfs_image_id == null ? 1 : 0
  compartment_id           = var.compartment_ocid
  operating_system         = "Canonical Ubuntu"
  operating_system_version = "22.04"
  shape                    = var.nfs_vm_shape
  sort_by                  = "TIMECREATED"
  sort_order               = "DESC"
}

locals {
  nfs_image_id = var.nfs_image_id != null ? var.nfs_image_id : data.oci_core_images.nfs[0].images[0].id
}

resource "oci_core_instance" "nfs" {
  compartment_id      = var.compartment_ocid
  availability_domain = var.availability_domain
  display_name        = "homelab-oke-v3-nfs"
  shape               = var.nfs_vm_shape
  freeform_tags       = var.freeform_tags

  create_vnic_details {
    subnet_id        = var.worker_subnet_id
    private_ip       = var.nfs_private_ip
    assign_public_ip = false
    freeform_tags    = var.freeform_tags
  }

  source_details {
    source_type             = "image"
    source_id               = local.nfs_image_id
    boot_volume_size_in_gbs = var.nfs_boot_volume_size_gbs
  }

  metadata = {
    ssh_authorized_keys = var.ssh_public_key
    user_data = base64encode(templatefile("${path.module}/cloud-init/nfs.sh", {
      worker_subnet_cidr = var.worker_subnet_cidr
    }))
  }
}

resource "oci_core_volume" "nfs_data" {
  compartment_id      = var.compartment_ocid
  availability_domain = var.availability_domain
  display_name        = "homelab-oke-v3-nfs-data"
  size_in_gbs         = var.nfs_data_volume_size_gbs
  freeform_tags       = var.freeform_tags
}

resource "oci_core_volume_attachment" "nfs_data" {
  attachment_type = "paravirtualized"
  instance_id     = oci_core_instance.nfs.id
  volume_id       = oci_core_volume.nfs_data.id
  device          = "/dev/oracleoci/oraclevdb"
}
