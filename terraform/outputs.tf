output "servers" {
  description = "The address of each server."
  value       = { for name, server in var.servers : name => server.address }
}

output "ids" {
  description = "The Proxmox ID of each server."
  value       = { for name, server in var.servers : name => server.id }
}
