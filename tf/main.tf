module "libvirt" {
  source     = "./modules/libvirt"
  count      = var.libvirt_vm == null ? 0 : 1
  name       = var.libvirt_vm.name
  pool       = var.libvirt_vm.pool
  network    = var.libvirt_vm.network
  vcpus      = var.libvirt_vm.vcpus
  memory_mib = var.libvirt_vm.memory_mib
  disk_gb    = var.libvirt_vm.disk_gb
  image      = var.image
}

locals {
  local_ip = var.libvirt_vm == null ? var.local_ip : module.libvirt[0].ip
  disk     = var.libvirt_vm == null ? var.disk : "/dev/vda"

  # Keyed by the app's subdomain
  webhooks = merge(var.github_webhooks, {
    argocd = {
      path   = "/api/webhook"
      events = ["push"]
    }
    argocd-applicationset = {
      path   = "/api/webhook"
      events = ["push"]
    }
  })
}

module "cloudflare" {
  source                     = "./modules/cloudflare"
  account_id                 = var.cloudflare_account_id
  domain                     = var.domain
  local_ip                   = local.local_ip
  github_oauth_client_id     = var.github_oauth_client_id
  github_oauth_client_secret = var.github_oauth_client_secret
  allowed_email_addresses    = var.allowed_email_addresses
  apex_redirect_url          = var.apex_redirect_url
  webhooks                   = local.webhooks
}

module "github" {
  source             = "./modules/github"
  github_token       = var.github_token
  repo_name          = var.github_repo
  domain             = var.domain
  webhook_secret     = module.cloudflare.webhook_secret
  webhooks           = local.webhooks
  dockerhub_username = var.dockerhub_username
  dockerhub_pat      = var.dockerhub_pat
}

module "talos" {
  source                        = "./modules/talos"
  cloudflare_tunnel_token       = module.cloudflare.tunnel_token
  cloudflare_cert_manager_token = module.cloudflare.cert_manager_token
  cloudflare_aud                = module.cloudflare.aud
  cloudflare_team_name          = module.cloudflare.team_name
  ssh_deploy_key                = module.github.ssh_deploy_key
  ssh_clone_url                 = module.github.ssh_clone_url
  default_pss_profile           = var.default_pss_profile
  domain                        = var.domain
  local_ip                      = local.local_ip
  cluster_name                  = var.cluster_name
  disk                          = local.disk
  disk_encryption               = var.disk_encryption
  image                         = var.image
  talos_api_access              = var.talos_api_access
}