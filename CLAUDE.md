# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this repo is

OpenTofu/Terraform that bootstraps a single-node Talos Kubernetes "home cloud lab" exposed through Cloudflare Zero Trust (GitHub OAuth login, no VPN). It is a one-off bootstrap: after the first apply, apps are managed by ArgoCD from a separate gitops repo, created from the `laurence404/gitops-template` template. The Markdown docs (README, INSTALL, UPGRADE, THREAT-MODEL, SECURITY, MOBILE-APPS) are user-facing guides, so keep them in sync when behaviour or variables change. INSTALL.md's example `terraform.tfvars` documents every input variable.

## Commands

All commands run from `tf/`. The tooling is `tofu` (OpenTofu); the docs also allow Terraform.

```
tofu init
tofu fmt -recursive      # run before committing
tofu validate
tofu plan
tofu apply --auto-approve
tofu output -raw talosconfig > talosconfig
```

There are no unit tests. Check a change with `fmt`, `validate` and `plan`.

`terraform.tfvars`, `*.tfstate` and `talosconfig` are gitignored, but they exist locally and hold live credentials and the real cluster's state. `apply` reconfigures the user's running node.

To see what a change would do without touching the real directory's state, copy `tf/` (including `.terraform`, state and tfvars) to a scratch directory and run `tofu plan -lock=false -refresh=false` there. To isolate the effect of one change from changes that are committed but not yet applied, plan HEAD and the modified tree the same way and diff the two outputs. Delete the copies afterwards, because they contain secrets.

## Architecture

`tf/main.tf` wires the modules together, and outputs flow (libvirt →) cloudflare → github → talos. The node's address is `local.local_ip`: either `var.local_ip`, or the address of the VM the optional libvirt module creates. Exactly one of `local_ip` and `libvirt_vm` must be set.

- **`modules/libvirt`** (only when `libvirt_vm` is set, `count = 1`): uses the `dmacvicar/libvirt` 0.9 provider, whose schema follows libvirt's domain XML. It streams the Talos ISO matching `var.image` from factory.talos.dev into a pool volume, creates a blank qcow2 disk (Talos installs to `/dev/vda`), and boots a q35 domain. SecureBoot images add UEFI in setup mode, SMM and an emulated TPM. The IP comes from the DHCP lease (`wait_for_ip` plus `libvirt_domain_interface_addresses`, keyed by the domain's `uuid`, not its `id`), so the network must be libvirt-managed.

- **`modules/cloudflare`**: looks up the zone and Zero Trust org, then creates a cloudflared tunnel, DNS (`local.<domain>` / `*.local.<domain>` A records to the node's private IP for LAN access), a GitHub identity provider, Access applications and policies, and a Worker (`github-webhook.js`). The Worker verifies GitHub's HMAC webhook signature before forwarding to the webhook endpoints behind Access. It also creates a scoped API token for cert-manager (DNS-01).
- **`modules/github`**: creates the private gitops repo from the template (with issues enabled), webhooks (using the Cloudflare module's shared secret), an SSH deploy key, and optional Dependabot Docker Hub secrets.
- **Webhooks**: `local.webhooks` in `tf/main.tf` merges the built-in ArgoCD webhooks with `var.github_webhooks`, keyed by app subdomain. Both modules `for_each` over it: Cloudflare creates the Access bypass and Worker route, and GitHub the repo webhook. Add new webhooks (such as Claude's) in `terraform.tfvars`, not in the modules.
- **`modules/talos`**: generates machine secrets and the controlplane config, applies it to `var.local_ip` with a list of `config_patches`, then bootstraps the cluster. The cluster software comes from these patches, not from separate Kubernetes/Helm providers:
  - `files/*.yaml` are static patches. `cilium.yaml` disables flannel and kube-proxy and installs Cilium through a Job. `argocd.yaml` is a Job that `helm install`s ArgoCD, then `kubectl apply`s a ConfigMap.
  - `templates/*.yaml.tmpl` are rendered with `templatefile`. `secrets.yaml.tmpl` injects the deploy key and Cloudflare tokens as Secrets. `argocd.yaml.tmpl` supplies the ConfigMap: ApplicationSets that create one app per top-level directory of the gitops repo (Helm via `*/Chart.yaml`, or Kustomize). It also passes `domain`/`aud`/`teamName` as Helm values and labels namespaces with `default_pss_profile`.
  - Disk encryption (`disk_encryption`) switches the EPHEMERAL VolumeConfig to LUKS with a random passphrase and adds `systemdiskencryption.yaml` (TPM).
  - Talos patches are multi-document YAML (`VolumeConfig`, `KubeInlineManifestConfig`, etc.). Define each named document once; for example, the EPHEMERAL `VolumeConfig` lives only in `volumeconfig.yaml.tmpl`.

The Kubernetes version follows the Talos provider's default; there is no `kubernetes_version` variable. Talos and Kubernetes upgrades on a running node are done with `talosctl`, not Terraform (see UPGRADE.md).
