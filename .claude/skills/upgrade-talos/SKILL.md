---
name: upgrade-talos
description: Bump this repo to the latest stable Talos release (installer image tags, siderolabs/talos provider + lock file, versioned docs links) and verify with an offline-safe tofu plan. Never touches the live node, cluster or cloud accounts. Use when asked to upgrade/bump/update Talos in the repo.
---

# Upgrade the repo to the latest Talos

Goal: update the *repo* so a fresh install (or a later manual upgrade) uses the latest stable Talos. Applying it to the running node is the user's job (see `UPGRADE.md`).

## Hard rules — the live system must not be touched

- NEVER run `tofu apply`, `tofu destroy`, `tofu import`, `tofu state *`, `tofu refresh`, or `tofu init`/`plan` inside the real `tf/` directory.
- NEVER run `talosctl` against a node (`-n`/`-e`, `upgrade`, `upgrade-k8s`, `apply-config`, `reboot`, …) or `kubectl` against the cluster. Offline `talosctl` subcommands (`version --client`, `validate`, `gen`, `machineconfig patch`) are fine.
- Do not modify `tf/terraform.tfvars`, `tf/*.tfstate*`, `tf/talosconfig` or `tf/.terraform/`.
- All tofu work happens in a throwaway copy under the session scratchpad directory (or `mktemp -d` if none). Delete the copies at the end — they contain state and secrets.
- Don't commit or push unless the user asks (commits go straight to `main`).

## 1. Find current and target versions

Current versions live in:
- `tf/variables.tf` — `image` default (`factory.talos.dev/metal-installer/<schematic>:vX.Y.Z`)
- `INSTALL.md` — example `image` (`factory.talos.dev/installer-secureboot/<schematic>:vX.Y.Z`) and `docs.siderolabs.com/talos/vX.Y/...` links
- `tf/modules/talos/main.tf` — `siderolabs/talos` provider `version`
- `tf/.terraform.lock.hcl` — locked provider version/hashes

Confirm with `grep -rnE 'v1\.[0-9]+\.[0-9]+|talos/v1\.[0-9]+|siderolabs/talos' --exclude-dir=.terraform --exclude-dir=.git .` (ignore tfstate) in case new references appeared.

`gh` is not installed; use the public GitHub API with curl.

**Latest stable Talos** (skip drafts/prereleases):
```
curl -s 'https://api.github.com/repos/siderolabs/talos/releases?per_page=30' | python3 -c '
import json,sys
r=[x["tag_name"] for x in json.load(sys.stdin) if not x["prerelease"] and not x["draft"] and "-" not in x["tag_name"]]
print(sorted(r,key=lambda t:tuple(map(int,t[1:].split("."))))[-1])'
```

**Latest stable provider** — note GitHub's "latest" release for `terraform-provider-talos` can be an alpha, so use the registry and drop pre-releases:
```
curl -s https://registry.opentofu.org/v1/providers/siderolabs/talos/versions | python3 -c '
import json,sys
v=[x["version"] for x in json.load(sys.stdin)["versions"] if "-" not in x["version"]]
print(sorted(v,key=lambda s:tuple(map(int,s.split("."))))[-1])'
```
Check which Talos minor that provider targets:
```
curl -s https://raw.githubusercontent.com/siderolabs/terraform-provider-talos/v<PROVIDER>/go.mod | grep talos/pkg/machinery
```
- Machinery minor == target Talos minor → bump the provider.
- Machinery minor < target minor → the provider hasn't caught up. Keep the current provider, bump only the image tags/docs, and tell the user.
- If nothing is newer than what the repo has, report "already up to date" and stop.

## 2. Read the release notes

- Talos: `curl -s https://api.github.com/repos/siderolabs/talos/releases/tags/<TAG>` → `.body`. For a minor bump also read the `vX.Y.0` notes (they carry the upgrade/breaking-change notes).
- Provider (if bumping): its `CHANGELOG.md` at the new tag.

Look specifically for anything affecting the patches in `tf/modules/talos/files/` and `templates/` (VolumeConfig, KubeInlineManifestConfig, ResolverConfig, Cilium/flannel/kube-proxy, disk encryption, install config, removed/renamed fields), and for changes to the provider's default Kubernetes version (the repo has no `kubernetes_version` variable, so it follows the provider default). Fix the patches if needed and call out anything you couldn't resolve.

## 3. Verify artifacts exist before editing

Keep the existing schematic IDs; only change the tag. Each image must return 200:
```
curl -s -o /dev/null -w '%{http_code}\n' -H 'Accept: application/vnd.oci.image.index.v1+json' \
  https://factory.talos.dev/v2/<metal-installer|installer-secureboot>/<schematic>/manifests/<TAG>
```
For a minor bump, check each new docs URL returns 200 (`curl -sL -o /dev/null -w '%{http_code}'`); if a page moved, find the new path rather than leaving a broken link.

## 4. Edit the repo

- Image tags in `tf/variables.tf` and `INSTALL.md`.
- `docs.siderolabs.com/talos/vX.Y` links in `INSTALL.md` (minor bumps only).
- Provider `version` in `tf/modules/talos/main.tf` (if bumping).
- Any patch fixes from step 2.

## 5. Update the lock file (talos provider only) in a scratch copy

`tofu init -upgrade` would also bump cloudflare/github, so instead:
```
SCR=<scratchpad>/talos-upgrade
mkdir -p $SCR/new
cd tf && git ls-files | tar -cf - -T - | tar -xf - -C $SCR/new      # tracked files incl. your edits
cd $SCR/new
python3 - <<'EOF'
import re
p=".terraform.lock.hcl"; s=open(p).read()
s2=re.sub(r'provider "registry\.opentofu\.org/siderolabs/talos" \{.*?\n\}\n\n?', '', s, flags=re.S)
assert s2!=s; open(p,"w").write(s2)
EOF
tofu get >/dev/null
tofu providers lock registry.opentofu.org/siderolabs/talos
```
Copy `$SCR/new/.terraform.lock.hcl` back over `tf/.terraform.lock.hcl` and check `git diff` shows only the talos block changed.

## 6. Verify with a plan in scratch copies

Build two copies, each with the real `terraform.tfvars` and `terraform.tfstate` copied in (read-only use; never copied back):
- `base`: `git show HEAD:tf/...` of the tracked files (i.e. before your change)
- `new`: the edited tree (reuse `$SCR/new`)

In each: `tofu init -no-color >/dev/null && tofu fmt -check -recursive && tofu validate && tofu plan -lock=false -refresh=false -no-color > ../<name>.txt 2>&1`

Data sources make read-only API calls (Cloudflare/GitHub); that's acceptable. `-refresh=false` and `-lock=false` avoid touching remote objects and the state lock.

Diff `base.txt` vs `new.txt` (ignore "Read complete after Ns" timing lines). Expected: only `talos_machine_configuration_apply.controlplane` changes — the install image tag in its config patches and the `machine_configuration_hash`, plus a Kubernetes version change if the provider's default moved. Anything else (resources replaced, cloudflare/github changes, `talos_machine_secrets` changes) is a red flag — investigate and report, don't paper over it. Changes already present in `base.txt` are from earlier un-applied commits; mention them but don't attribute them to this upgrade.

Then `rm -rf $SCR`.

## 7. Report

Tell the user:
- old → new Talos version, provider version (or why it wasn't bumped), files changed
- notable release-note items and any patch changes made
- the plan diff summary, including whether the default Kubernetes version changed
- that nothing was applied; to roll out to the live node they follow `UPGRADE.md` (`talosctl upgrade --image ...:<TAG>`, then `upgrade-k8s` if Kubernetes moved), and should update `image` in their `terraform.tfvars`
- if local `talosctl version --client` is older than the target minor, suggest upgrading talosctl first
- offer to commit
