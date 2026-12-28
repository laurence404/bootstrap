variable "cloudflare_api_key" {
  description = "Cloudflare global API key from https://dash.cloudflare.com/profile/api-tokens"
  type        = string
  sensitive   = true
}

variable "cloudflare_account_email" {
  description = "Cloudflare account email address"
  type        = string
}

variable "cloudflare_account_id" {
  description = "Account ID for your Cloudflare account"
  sensitive   = true
}

variable "domain" {
  description = "Domain name"
  type        = string
}

variable "apex_redirect_url" {
  description = "URL to redirect apex to (path and query string in $1)"
  type        = string
  default     = ""
}

variable "local_ip" {
  description = "Local IP of server. Leave unset when libvirt_vm is set"
  type        = string
  default     = null

  validation {
    condition     = (var.local_ip == null) != (var.libvirt_vm == null)
    error_message = "Set exactly one of local_ip (an existing node) or libvirt_vm (create the node as a VM)."
  }
}

variable "github_oauth_client_id" {
  description = "GitHub OAuth client ID"
  type        = string
}

variable "github_oauth_client_secret" {
  description = "GitHub OAuth client secret"
  type        = string
  sensitive   = true
}

variable "github_token" {
  description = "GitHub PAT"
  type        = string
  sensitive   = true
}

variable "dockerhub_username" {
  description = "Docker Hub username (used by Dependabot)"
  type        = string
  default     = ""
}

variable "dockerhub_pat" {
  description = "Docker Hub PAT (used by Dependabot)"
  type        = string
  sensitive   = true
  default     = ""
}

variable "github_repo" {
  description = "Name of git repo"
  type        = string
  default     = "gitops"
}

variable "allowed_email_addresses" {
  description = "Email addresses allowed to access the Kubernetes apps"
  type        = list(string)
}

variable "default_pss_profile" {
  description = "Default pod security standard policy on namespaces"
  type        = string
  default     = "privileged"
}

variable "cluster_name" {
  description = "Name of Kubernetes cluster"
  type        = string
  default     = "homecloudlab"
}

variable "disk" {
  description = "Device to install talos onto. Ignored when libvirt_vm is set (the VM's disk is /dev/vda)"
  type        = string
  default     = null

  validation {
    condition     = var.disk != null || var.libvirt_vm != null
    error_message = "disk is required unless libvirt_vm is set."
  }
}

variable "disk_encryption" {
  description = "If true, encrypt disks with TPM sealed key"
  type        = bool
  default     = false

  validation {
    condition     = !var.disk_encryption || strcontains(var.image, "secureboot")
    error_message = "disk_encryption = true needs a SecureBoot installer image (TPM unlock is only supported with SecureBoot)."
  }
}

variable "image" {
  description = "Talos install image"
  type        = string
  # The empty schematic (machine without customizations)
  default = "factory.talos.dev/metal-installer/376567988ad370138ad8b2698212367b8edcb69b5fd68c80be1f2ec7d603b4ba:v1.14.6"
}

variable "libvirt_vm" {
  description = "If set, create the Talos node as a libvirt VM and use the address it gets from libvirt's DHCP instead of local_ip"
  type = object({
    name       = optional(string, "homecloudlab")
    uri        = optional(string, "qemu:///system")
    pool       = optional(string, "default")
    network    = optional(string, "default")
    vcpus      = optional(number, 4)
    memory_mib = optional(number, 8192)
    disk_gb    = optional(number, 40)
  })
  default = null
}

variable "github_owner" {
  description = "GitHub organization (or user) to create repos in. Defaults to the token's own account."
  type        = string
  default     = null
}