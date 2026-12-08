# Terraform, OpenTofu and Terragrunt

This page covers installing Terraform, OpenTofu, Terragrunt and TFLint, what each installer trusts, how the short `tf` commands choose a tool, and how to run more than one version. Read it before you install on a machine you care about, and when `tf` runs a different tool from the one you expected.

## The problem

Terraform and OpenTofu are programs that change real infrastructure. A bad copy of one runs with your cloud credentials. So where you get it matters more than for most tools.

Two things make this harder than a normal install:

- **Versions.** A project is written for a version, and different projects want different ones. A package manager gives you one.
- **Choice of tool.** Terraform (HashiCorp) and OpenTofu (an open-source fork) read the same files and take the same commands. Teams use one or the other, and you may meet both.

This module installs each tool from its publisher's signed source, tells you what was checked, and gives the same short commands whichever tool you have.

## Concepts

### Terraform, OpenTofu and Terragrunt

**Terraform** is `terraform`. **OpenTofu** is `tofu`. They have the same commands, so `terraform plan` and `tofu plan` mean the same. **Terragrunt** is `terragrunt`. It is a wrapper around one of the other two.

### tenv

**tenv** is a version manager for all three. It puts small programs named `tofu`, `terraform` and `terragrunt` on your `PATH`, installs several versions side by side, and runs the one you select with `tenv tf use`. Use it when you work on projects that need different versions.

### Which route to choose

| You want | Use |
|---|---|
| One current Terraform, kept up to date by your package manager | `wb tools install terraform` |
| Several Terraform or OpenTofu versions, or Terragrunt | `wb tools install tenv` |
| Both | Pick one for `terraform`. See [Using both](#using-both). |

OpenTofu and Terragrunt come only from tenv in this module.

## Installing Terraform

```sh
wb tools install terraform
terraform version
```

Run it again to upgrade. It also installs TFLint, and only warns if that fails; run `wb tools install tflint` to retry. It installs Terraform from HashiCorp's own signed packages where it can.

| Host | Route | What is checked |
|---|---|---|
| Fedora, RHEL and rebuilds (`dnf` or `yum`) | HashiCorp's rpm repository, written as `/etc/yum.repos.d/workbench-hashicorp.repo` | The package key is pinned (fingerprint `D55C 0D1A C78A 8D81 26CB 631C FC9C A96A CA02 6560`) and stored locally (`gpgkey=file://`), so dnf checks every package against it and never imports another key. The repository is limited to `terraform` (`includepkgs`). |
| Debian, Ubuntu and derivatives (`apt`) | HashiCorp's apt repository, `/etc/apt/sources.list.d/workbench-hashicorp.list` | `signed-by=` a keyring holding only the pinned package key, so apt checks the repository's signed metadata against it. |
| macOS with Homebrew | `brew install hashicorp/tap/terraform` | Homebrew checks the download against the SHA-256 in HashiCorp's tap formula. Homebrew's own `terraform` is frozen at an old version, so it is not used. |
| openSUSE, Arch, other Linux, macOS without Homebrew | The release zip, into `~/.local/bin/terraform` | `terraform_<version>_SHA256SUMS` must carry a good signature (`gpgv`) from the pinned release key (`C874 011F 0AB4 0511 0D02 1055 3436 5D94 72D7 468F`), and the zip must match its line there. Needs `gpg`, `gpgv` and `unzip`. Nothing is installed unless every step passes. |

A pinned key is one the installer accepts only if its fingerprint matches the one written in the installer. A repository that serves a different key is refused, and the installer stops.

The first two routes add a repository and install as root, through `sudo`, or `run0` where `sudo` is not available to you. The zip route and Homebrew need no root.

On the zip route the installer reads the latest version from HashiCorp, skips the download if that version is already in `~/.local/bin`, and warns if `~/.local/bin` is not on your `PATH`.

### HashiCorp's own repository

If HashiCorp's own repository is already configured, `wb tools install terraform` uses it as it is and writes nothing of its own. On the rpm route that means a file in `/etc/yum.repos.d` that has a `[hashicorp]` section or mentions `rpm.releases.hashicorp.com`. On the apt route it means a source that mentions `apt.releases.hashicorp.com`. Workbench's own repository file is named `workbench-hashicorp`, so it never overwrites yours or narrows it to `terraform`.

## Installing tenv

```sh
wb tools install tenv
tenv tf install latest
tenv tf use latest
```

Run `wb tools install tenv` again to update. It stops without changing anything when the latest release is already installed. On macOS it uses Homebrew (`brew install tenv`, or `brew upgrade tenv`).

On Linux it finds the latest release on GitHub, and installs the package for your system, or a tarball:

| Host | What it installs |
|---|---|
| Fedora, RHEL (`dnf`, `yum`) | The release `.rpm` |
| openSUSE (`zypper`) | The release `.rpm` |
| Debian, Ubuntu (`apt`) | The release `.deb` |
| Arch (`pacman`) | The release `.pkg.tar.zst`, with `pacman -U` |
| Anything else | The release tarball, unpacked into `~/.local/bin`: `tenv` and its `tofu`, `terraform`, `tf`, `tg`, `tm`, `at`, `terragrunt`, `terramate` and `atmos` programs. |

`~/.local/bin` needs to be on your `PATH` for the tarball. For `x86_64` or `arm64`.

Set `TENV_AUTO_INSTALL=true` in `settings.sh` (`wb settings edit`) if you want tenv to install a tool version the first time you use it. That is a setting of tenv, not of this module.

### What tenv's installer checks

Every release asset is compared with its own line in the release's `*_checksums.txt`. If [cosign](https://github.com/GingerGraham/workbench-security/blob/main/docs/scanners.md#cosign) is installed and the release carries signature files, the checksums file and the asset are also checked with cosign, keyless, pinned to tenv's own release workflow on the release's tag. A cosign check that fails always stops the install.

**Packages are installed as root only once cosign has verified them.** A package that you hand to the package manager as a local file is not checked against a trusted key by it:

| Path | Does the package manager check the signature of a local file? |
|---|---|
| Fedora and RHEL (`dnf`, `yum`) `.rpm` | **No, by default.** `localpkg_gpgcheck` defaults to `0`, and `gpgcheck` covers only packages from a repository. |
| openSUSE (`zypper`) `.rpm` | It rejects an unsigned or untrusted local RPM, so `--allow-unsigned-rpm` is needed after cosign has verified it. |
| Debian and Ubuntu (`apt`, `dpkg`) `.deb` | **No**, for a local file. |

So without cosign, `wb tools install tenv` on those systems does not install the `.rpm` or `.deb`. It installs the release tarball into `~/.local/bin` instead. That needs no root, and is checked against its SHA-256, but is not checked for a signature. It warns, and says to run `wb tools install cosign` and then `wb tools install tenv` again for the signed package.

Set `TENV_INSTALL_REQUIRE_COSIGN=true` to refuse anything that cosign has not verified, on every system. There is then no tarball fallback, and a missing cosign or missing signature files is an error.

The Arch package (`pacman -U`) and the generic tarball are checked against the checksums file, plus cosign when it is installed. The Arch package installs as root without cosign. No tenv package-signing key is pinned by this module, so there is no `rpm -K` or `--checksig` step.

When cosign is missing, tenv itself falls back to PGP and SHA checks for the Terraform and OpenTofu binaries it downloads. Install cosign for the full check: [Scanners and signing](https://github.com/GingerGraham/workbench-security/blob/main/docs/scanners.md#cosign).

## Using both

`wb tools install terraform` and tenv both provide a `terraform`. Whichever is earlier on your `PATH` runs.

- If tenv is already installed, `wb tools install terraform` warns and points you at `tenv tf install latest && tenv tf use latest` instead. It carries on with the install. On the zip route it stops rather than overwrite tenv's own `terraform` program in `~/.local/bin`.
- If you still have tfenv in `~/.tfenv`, it warns the same way and points you at `tfenv install latest && tfenv use latest`. tfenv's shim shadows this install while `~/.tfenv/bin` is on your `PATH`. To switch, remove `~/.tfenv`. Workbench never installs, updates or touches tfenv or `~/.tfenv`.

## TFLint

```sh
wb tools install tflint
```

TFLint is a linter for Terraform files. On macOS it uses Homebrew. On Linux it downloads the latest release zip and compares it with the SHA-256 that GitHub publishes for it, or with the release's `checksums.txt` when GitHub shows none. It stops if neither is available. The binary goes into `~/.local/bin/tf-lint/tflint-<version>/`, and `~/.local/bin/tflint` is a link to it. It needs `unzip`, and does nothing when the latest version is installed.

If another `tflint` is already on your `PATH`, it is moved out of the way so that the new one runs: a link is removed, and a real file is renamed to `tflint.old` beside it. If either step fails, the previous install is put back.

## The short commands

`tf` is `tofu` when OpenTofu is installed, and `terraform` otherwise. The same suffixes work for every tool.

```sh
tfi          # init
tfp          # plan
tfaa         # apply -auto-approve
tfws list    # workspace list
```

Three families exist.

| Family | Runs | Defined when |
|---|---|---|
| `tf*` | `tofu` if installed, otherwise `terraform` | Either is installed. |
| `otf*` | `tofu` | OpenTofu is installed. |
| `hctf*` | `terraform` | Terraform is installed. |
| `tg*` | `terragrunt` | Terragrunt is installed. |

Because tenv provides a `tofu` program, installing tenv makes `tf` mean OpenTofu, even if you only ever use Terraform. Use `hctf*` when you mean Terraform. The aliases are decided when your shell starts, so open a new shell after you install a tool. [Reference](reference.md#aliases) lists every one.

An alias is not defined when your shell already has an alias or function of that name. Yours is kept, and `wb status` lists what was left alone. Until a tool is installed, `wb functions` lists the aliases that need it as waiting for it.

Tab completion is set up for `tofu` and `terraform` in bash, when each is installed. There is none for zsh or Terragrunt.

### Latest versions

```sh
get-latest-terraform-version
get-latest-opentofu-version
```

They print the newest release number, such as `1.9.2`, for use in scripts. The first asks HashiCorp's version service, and the second asks GitHub, which can refuse after many requests. Both print an error and return 1 when they cannot get an answer.

## Files and undoing it

| What | Where | How to remove it |
|---|---|---|
| Terraform, rpm route | The `terraform` package, `/etc/yum.repos.d/workbench-hashicorp.repo`, the pinned key stored locally | `sudo dnf remove terraform`, and delete the repo file if you no longer want it. |
| Terraform, apt route | The `terraform` package, `/etc/apt/sources.list.d/workbench-hashicorp.list`, `/usr/share/keyrings/workbench-hashicorp.gpg` | `sudo apt-get remove terraform`, and delete the two files if you no longer want the repository. |
| Terraform, zip route | `~/.local/bin/terraform` | Delete it. |
| Terraform, macOS | Homebrew | `brew uninstall hashicorp/tap/terraform` |
| tenv, packages | The `tenv` package | Your package manager's remove command. |
| tenv, tarball | `~/.local/bin/tenv` and its companions | Delete them. |
| TFLint | `~/.local/bin/tflint`, `~/.local/bin/tf-lint/` | Delete them. Rename any `tflint.old` back if you want the old one. |

`wb remove iac` stops loading the aliases and completions. It does not uninstall any tool.

## Related

- [Ansible](ansible.md): the other tool in this module.
- [Reference](reference.md): every alias, function and installer.
- [Scanners and signing](https://github.com/GingerGraham/workbench-security/blob/main/docs/scanners.md#cosign): installing cosign.
