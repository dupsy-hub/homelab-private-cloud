variable "servers" {
  description = "The servers (LXC containers) to create. The key is the server's name."
  type = map(object({
    id      = number
    address = string
    cores   = number
    memory  = number # MB
    disk    = number # GB
  }))
  default = {
    identity = { id = 110, address = "10.10.10.10", cores = 2, memory = 4096, disk = 20 }
    apps     = { id = 111, address = "10.10.10.11", cores = 2, memory = 2048, disk = 20 }
  }

  validation {
    condition     = length(distinct([for s in var.servers : s.address])) == length(var.servers)
    error_message = "Two servers have the same address."
  }
  validation {
    condition     = alltrue([for s in var.servers : startswith(s.address, "10.10.10.") && s.address != "10.10.10.1"])
    error_message = "Addresses must be in 10.10.10.0/24, and 10.10.10.1 is Proxmox itself."
  }
}

variable "node" {
  description = "The Proxmox server to use."
  type        = string
  default     = "pve"
}

variable "datastore" {
  description = "The Proxmox storage for the image and the disks."
  type        = string
  default     = "local"
}

variable "dns_servers" {
  description = "DNS servers the servers use."
  type        = list(string)
  default     = ["1.1.1.1", "9.9.9.9"]
}
