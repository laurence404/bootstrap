terraform {
  required_providers {
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 5"
    }
    github = {
      source  = "integrations/github"
      version = "~> 6.0"
    }
    libvirt = {
      source  = "dmacvicar/libvirt"
      version = "~> 0.9"
    }
  }
}

provider "cloudflare" {
  api_key = var.cloudflare_api_key
  email   = var.cloudflare_account_email
}

provider "random" {
}

provider "github" {
  token = var.github_token
  owner = var.github_owner
}

# Only used when libvirt_vm is set; with no libvirt resources the provider is never configured.
provider "libvirt" {
  uri = try(var.libvirt_vm.uri, "qemu:///system")
}
