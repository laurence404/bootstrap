output "talosconfig" {
  value     = module.talos.talosconfig
  sensitive = true
}

output "luks_passphrase" {
  value     = module.talos.luks_passphrase
  sensitive = true
}

output "node_ip" {
  description = "IP of the Talos node (local_ip, or the libvirt VM's address)"
  value       = local.local_ip
}
