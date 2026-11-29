terraform {
  required_providers {
    libvirt = {
      source  = "dmacvicar/libvirt"
      version = "~> 0.9"
    }
  }
}

locals {
  # factory.talos.dev/<flavour>/<schematic>:<version>
  image_parts = regex("^factory\\.talos\\.dev/([^/]+)/([0-9a-f]{64}):(v[0-9]+\\.[0-9]+\\.[0-9]+)$", var.image)
  flavour     = local.image_parts[0]
  schematic   = local.image_parts[1]
  version     = local.image_parts[2]
  secureboot  = strcontains(local.flavour, "secureboot")
  iso_url     = "https://factory.talos.dev/image/${local.schematic}/${local.version}/metal-amd64${local.secureboot ? "-secureboot" : ""}.iso"

  ip = [
    for a in flatten(data.libvirt_domain_interface_addresses.this.interfaces[*].addrs) : a.addr if a.type == "ipv4"
  ][0]
}

resource "libvirt_volume" "iso" {
  name = "${var.name}.iso"
  pool = var.pool
  # No target format: libvirt detects it as "iso".
  create = {
    content = {
      url = local.iso_url
    }
  }
}

resource "libvirt_volume" "disk" {
  name     = "${var.name}.qcow2"
  pool     = var.pool
  capacity = var.disk_gb * 1024 * 1024 * 1024
  target = {
    format = {
      type = "qcow2"
    }
  }
}

resource "libvirt_domain" "this" {
  name        = var.name
  type        = "kvm"
  vcpu        = var.vcpus
  memory      = var.memory_mib
  memory_unit = "MiB"
  running     = true
  autostart   = true

  cpu = {
    mode = "host-passthrough"
  }

  os = {
    type         = "hvm"
    type_arch    = "x86_64"
    type_machine = "q35"
    # A blank disk falls through to the ISO; after Talos installs, the disk boots.
    boot_devices = [{ dev = "hd" }, { dev = "cdrom" }]
    # SecureBoot images: UEFI with Secure Boot on and no keys enrolled (setup
    # mode), so the Talos ISO enrolls its own keys.
    firmware = local.secureboot ? "efi" : null
    firmware_info = local.secureboot ? {
      # Listed in the order libvirt sorts them, or the provider reports a diff.
      features = [
        { name = "enrolled-keys", enabled = "no" },
        { name = "secure-boot", enabled = "yes" },
      ]
    } : null
  }

  features = {
    acpi = true
    smm  = local.secureboot ? { state = "on" } : null
  }

  devices = {
    disks = [
      {
        source = {
          volume = {
            pool   = libvirt_volume.disk.pool
            volume = libvirt_volume.disk.name
          }
        }
        target = {
          dev = "vda"
          bus = "virtio"
        }
        driver = {
          type = "qcow2"
        }
      },
      {
        device = "cdrom"
        source = {
          volume = {
            pool   = libvirt_volume.iso.pool
            volume = libvirt_volume.iso.name
          }
        }
        target = {
          dev = "sda"
          bus = "sata"
        }
        read_only = true
      },
    ]

    interfaces = [
      {
        model = {
          type = "virtio"
        }
        source = {
          network = {
            network = var.network
          }
        }
        wait_for_ip = {
          source  = "lease"
          timeout = 600
        }
      },
    ]

    # Console for debugging boot (virsh domdisplay / virt-viewer), host-local only.
    graphics = [
      {
        vnc = {
          auto_port = true
          listen    = "127.0.0.1"
        }
      },
    ]
    videos = [
      {
        model = {
          type    = "virtio"
          primary = "yes"
        }
      },
    ]

    rngs = [
      {
        model = "virtio"
        backend = {
          random = "/dev/urandom"
        }
      },
    ]

    # TPM for disk encryption (sealed against Secure Boot state)
    tpms = local.secureboot ? [
      {
        model = "tpm-crb"
        backend = {
          emulator = {
            version = "2.0"
          }
        }
      },
    ] : null
  }
}

data "libvirt_domain_interface_addresses" "this" {
  domain = libvirt_domain.this.uuid
  source = "lease"
}
