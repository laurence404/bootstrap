variable "name" {
  description = "Name of the libvirt domain (also prefixes its volumes)"
  type        = string
}

variable "pool" {
  description = "libvirt storage pool for the ISO and the disk"
  type        = string
}

variable "network" {
  description = "libvirt network to attach the VM to. It must be libvirt-managed with DHCP, so the VM's address can be read from its lease"
  type        = string
}

variable "vcpus" {
  description = "Number of virtual CPUs"
  type        = number
}

variable "memory_mib" {
  description = "Memory in MiB"
  type        = number
}

variable "disk_gb" {
  description = "System disk size in GiB"
  type        = number
}

variable "image" {
  description = "Talos installer image (factory.talos.dev/<flavour>/<schematic>:<version>); the matching ISO is booted"
  type        = string
}
