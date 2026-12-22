resource "oci_core_instance" "bastion" {
  compartment_id      = var.compartment_ocid
  availability_domain = local.ad
  display_name        = "bastion"
  shape               = "VM.Standard.E2.1.Micro"

  create_vnic_details {
    subnet_id              = oci_core_subnet.public.id
    private_ip             = local.bastion_ip
    assign_public_ip       = true
    skip_source_dest_check = true
  }
  source_details {
    source_type             = "image"
    source_id               = data.oci_core_images.x86.images[0].id
    boot_volume_size_in_gbs = 50
  }
  metadata = {
    ssh_authorized_keys = var.ssh_public_key
    user_data = base64encode(templatefile("${path.module}/cloud-init/bastion.sh", {
      private_cidr = local.private_cidr
      k8s_ip       = local.k8s_ip
      udp_ports    = local.udp_open
    }))
  }
  lifecycle { ignore_changes = [source_details[0].source_id] }
}

resource "oci_core_instance" "nfs" {
  compartment_id      = var.compartment_ocid
  availability_domain = local.ad
  display_name        = "nfs"
  shape               = "VM.Standard.E2.1.Micro"

  create_vnic_details {
    subnet_id        = oci_core_subnet.private.id
    private_ip       = local.nfs_ip
    assign_public_ip = false
  }
  source_details {
    source_type             = "image"
    source_id               = data.oci_core_images.x86.images[0].id
    boot_volume_size_in_gbs = 50
  }
  metadata = {
    ssh_authorized_keys = var.ssh_public_key
    user_data = base64encode(templatefile("${path.module}/cloud-init/nfs.sh", {
      private_cidr = local.private_cidr
    }))
  }
  lifecycle { ignore_changes = [source_details[0].source_id] }
}

resource "oci_core_volume" "nfs" {
  compartment_id      = var.compartment_ocid
  availability_domain = local.ad
  display_name        = "nfs-data"
  size_in_gbs         = 50
}

resource "oci_core_volume_attachment" "nfs" {
  attachment_type = "paravirtualized"
  instance_id     = oci_core_instance.nfs.id
  volume_id       = oci_core_volume.nfs.id
  device          = "/dev/oracleoci/oraclevdb"
}

resource "oci_core_instance" "k8s" {
  compartment_id      = var.compartment_ocid
  availability_domain = local.ad
  display_name        = "k8s"
  shape               = "VM.Standard.A1.Flex"

  shape_config {
    ocpus         = 2
    memory_in_gbs = 12
  }
  create_vnic_details {
    subnet_id        = oci_core_subnet.private.id
    private_ip       = local.k8s_ip
    assign_public_ip = false
  }
  source_details {
    source_type             = "image"
    source_id               = data.oci_core_images.arm.images[0].id
    boot_volume_size_in_gbs = 50
  }
  metadata = {
    ssh_authorized_keys = var.ssh_public_key
    user_data = base64encode(templatefile("${path.module}/cloud-init/k8s.sh", {
      k8s_ip           = local.k8s_ip
      nfs_ip           = local.nfs_ip
      ts_client_id     = var.tailscale_client_id
      ts_client_secret = var.tailscale_client_secret
    }))
  }
  lifecycle { ignore_changes = [source_details[0].source_id] }
}

output "bastion_public_ip" {
  value = oci_core_instance.bastion.public_ip
}
output "ssh_k8s" {
  value = "ssh -J ubuntu@${oci_core_instance.bastion.public_ip} ubuntu@${local.k8s_ip}"
}
