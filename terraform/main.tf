# The official Debian 13 image, downloaded once by Proxmox and checked.
resource "proxmox_download_file" "debian" {
  node_name          = var.node
  datastore_id       = var.datastore
  content_type       = "import"
  url                = "https://cloud.debian.org/images/cloud/trixie/20261217-2695/debian-13-genericcloud-amd64-20261217-2695.qcow2"
  checksum_algorithm = "sha512"
  checksum           = "95353a3ba8480eb3560ccbb6cff82738d9d0fb066cc30fff9ce8d6978468f8cb82d5b935b8f150d3f481f33dba62be6b2236e7a79111e33569762269867a2e42"
}

resource "proxmox_virtual_environment_vm" "server" {
  for_each = var.servers

  name        = each.key
  description = "Managed by Terraform"
  tags        = ["terraform"]
  node_name   = var.node
  vm_id       = each.value.id

  # The image has no guest agent, so Proxmox cannot ask it to shut down nicely.
  stop_on_destroy = true

  scsi_hardware = "virtio-scsi-single"
  boot_order    = ["scsi0"]

  cpu {
    cores = each.value.cores
    type  = "host" # needs hardware virtualization, and is about 6 times faster
  }

  memory {
    dedicated = each.value.memory
  }

  disk {
    interface    = "scsi0"
    datastore_id = var.datastore
    import_from  = proxmox_download_file.debian.id
    size         = each.value.disk
    discard      = "on"
    cache        = var.disk_cache
    iothread     = true
  }

  network_device {
    bridge = "vmbr0"
  }

  operating_system {
    type = "l26"
  }

  # Debian's cloud image writes its console to the serial port.
  serial_device {}

  # cloud-init: what the server needs to know the first time it starts.
  initialization {
    datastore_id = var.datastore
    upgrade      = false # updates are Ansible's job

    ip_config {
      ipv4 {
        address = "${each.value.address}/24"
        gateway = "10.10.10.1"
      }
    }

    dns {
      servers = var.dns_servers
    }

    user_account {
      username = "debian"
      keys     = [trimspace(var.ssh_public_key)]
    }
  }
}
