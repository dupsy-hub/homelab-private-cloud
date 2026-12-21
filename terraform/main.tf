# The servers are LXC containers: they share Proxmox's kernel, so they run at
# nearly full speed even when Proxmox itself is a virtual machine.

# Proxmox's official Debian 13 container image, downloaded once and checked.
resource "proxmox_download_file" "debian" {
  node_name          = var.node
  datastore_id       = var.datastore
  content_type       = "vztmpl"
  url                = "http://download.proxmox.com/images/system/debian-13-standard_13.6-1_amd64.tar.zst"
  checksum_algorithm = "sha512"
  checksum           = "4c0c27ca6ceab5ef0b84db57825a00f26157ef1854bafe97297813e1cbe8ecb8cc9c453cab6b3b0efe1ba193a50c47ece1e41d950e411b8730b835b71e9e754b"
}

resource "proxmox_virtual_environment_container" "server" {
  for_each = var.servers

  description   = "Managed by Terraform"
  tags          = ["terraform"]
  node_name     = var.node
  vm_id         = each.value.id
  start_on_boot = true

  # Root in the container is not root on Proxmox.
  unprivileged = true
  features {
    nesting = true # lets Docker run inside
  }

  operating_system {
    template_file_id = proxmox_download_file.debian.id
    type             = "debian"
  }

  cpu {
    cores = each.value.cores
  }

  memory {
    dedicated = each.value.memory
    swap      = 512
  }

  disk {
    datastore_id = var.datastore
    size         = each.value.disk
  }

  network_interface {
    name   = "eth0"
    bridge = "vmbr0"
  }

  # No login is set here. prepare-servers.sh adds the user Ansible logs in as.
  initialization {
    hostname = each.key

    ip_config {
      ipv4 {
        address = "${each.value.address}/24"
        gateway = "10.10.10.1"
      }
    }

    dns {
      servers = var.dns_servers
    }
  }
}
