# workbench-iac

Installs Terraform, OpenTofu, Terragrunt, TFLint and Ansible from their publishers' signed sources, and gives you one set of short commands for them, so `tfp` means `plan` whether the tool underneath is Terraform or OpenTofu.

## Why use it

- You want Terraform on a machine without trusting an unchecked download. The installer uses HashiCorp's own repository with a pinned signing key, or checks the release zip against a signature before it unpacks anything.
- You work on projects that need different Terraform or OpenTofu versions. `wb tools install tenv` gives you a version manager, and says plainly what it checked before it installs anything as root.
- You use Terraform on one project and OpenTofu on another, and want the same keystrokes for both.
- You keep secrets in Ansible Vault, and want `ave` and `avd` to find your password file without a prompt for every file.

## Install

Needs [workbench-core](https://github.com/GingerGraham/workbench-core) only. Only the `full` bundle includes it, so most people add it with `wb add`.

```sh
wb add iac
```

New to workbench? Start with [Getting started](https://github.com/GingerGraham/workbench-core/blob/main/docs/guide/getting-started.md).

## Quick start

```sh
wb tools install terraform     # or: wb tools install tenv, for OpenTofu and several versions
tfi                            # terraform init, or tofu init if OpenTofu is installed
tfp                            # plan
tfaa                           # apply -auto-approve
wb tools install ansible
ave group_vars/all/secrets.yml # encrypt with ansible-vault
wb functions                   # everything this module defines
```

## What it does

### Terraform, OpenTofu and Terragrunt

`wb tools install terraform` installs Terraform from HashiCorp's signed packages where there are any, and from a signature-checked zip elsewhere. `wb tools install tenv` installs tenv, which provides OpenTofu and Terragrunt and switches between versions. `wb tools install tflint` installs the linter. The aliases `tf*`, `otf*`, `hctf*` and `tg*` shorten the common commands. See [Terraform, OpenTofu and Terragrunt](docs/terraform.md).

### Ansible

`wb tools install ansible` installs Ansible for your system. `ap` runs `ansible-playbook`. `ansible-vault-encrypt` and `ansible-vault-decrypt`, with the aliases `ave` and `avd`, encrypt and decrypt several files at once and read your project's password file. See [Ansible](docs/ansible.md).

## Guides

| Page | Read it when | In the shell |
|---|---|---|
| [Terraform, OpenTofu and Terragrunt](docs/terraform.md) | You are installing the tools, choosing between Terraform and tenv, or want to know what an installer trusts. | `wb module docs iac terraform` |
| [Ansible](docs/ansible.md) | You are installing Ansible, or working with encrypted files. | `wb module docs iac ansible` |
| [Reference](docs/reference.md) | You want every function, alias, installer, setting and file. | `wb module docs iac reference` |

## Works with

- [workbench-security](https://github.com/GingerGraham/workbench-security): `wb tools install cosign` installs [cosign](https://github.com/GingerGraham/workbench-security/blob/main/docs/scanners.md#cosign), which `wb tools install tenv` uses to check signatures. Without it, tenv installs from a checked tarball and warns.
- [workbench-devtools](https://github.com/GingerGraham/workbench-devtools): it no longer manages tfenv. Terraform tooling comes from this module.
- [workbench-distro](https://github.com/GingerGraham/workbench-distro): on macOS, `wb tools install brew` installs [Homebrew](https://github.com/GingerGraham/workbench-distro/blob/main/docs/homebrew.md), which several installers here use.

## Requirements

- Linux or macOS.
- `sudo`, or `run0` where `sudo` is not available to you, for installers that add system packages. The zip and tarball routes and TFLint's Linux route need no root.
- `curl` for the installers. The Terraform zip route also needs `gpg`, `gpgv` and `unzip`, and TFLint needs `unzip`.
- `~/.local/bin` on your `PATH` for anything installed there.

## Working on this module

See [CONTRIBUTING.md](CONTRIBUTING.md), [CHANGELOG.md](CHANGELOG.md) and [SECURITY.md](SECURITY.md).
