output "ip" {
  description = "IPv4 address the VM got from libvirt's DHCP"
  value       = local.ip
}
