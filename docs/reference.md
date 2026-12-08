# Reference

Every function, alias, installer, setting and file this module provides. Functions link to the page that explains them.

## Functions

| Function | What it does | Explained in |
|---|---|---|
| `ansible-vault-encrypt [-p <password-file>] <file>...` | Encrypts each file with `ansible-vault`, using the password file from `ansible.cfg`, from `-p`, or a prompt. Defined when `ansible` is installed. | [Ansible](ansible.md#the-vault-helpers) |
| `ansible-vault-decrypt [-p <password-file>] <file>...` | Decrypts each file the same way. Defined when `ansible` is installed. | [Ansible](ansible.md#the-vault-helpers) |
| `get-latest-terraform-version` | Prints the latest Terraform release number, from HashiCorp. | [Terraform](terraform.md#latest-versions) |
| `get-latest-opentofu-version` | Prints the latest OpenTofu release number, from GitHub. | [Terraform](terraform.md#latest-versions) |
| `get-iac-functions` | Lists the functions and aliases this module defines. | |

`wb functions` shows everything above and lists the commands that are waiting for a tool.

## Aliases

An alias is not defined when your shell already has an alias or function of that name. Yours is kept, and `wb status` lists what was left alone. Terraform, OpenTofu and Terragrunt aliases are decided when the shell starts.

### Terraform, OpenTofu and Terragrunt

There are four families. Each family has the same suffixes. The alias is the prefix followed by the suffix, and it runs the tool followed by the command.

| Prefix | Tool | Defined when |
|---|---|---|
| `tf` | `tofu` if it is installed, otherwise `terraform` | `tofu` or `terraform` is installed. |
| `otf` | `tofu` | `tofu` is installed. |
| `hctf` | `terraform` | `terraform` is installed. |
| `tg` | `terragrunt` | `terragrunt` is installed. |

| Suffix | Command | Example | In `tg*` |
|---|---|---|---|
| (none) | the tool itself | `tf`, `otf`, `hctf`, `tg` | Yes |
| `i` | `init` | `tfi` | Yes |
| `p` | `plan` | `tfp` | Yes |
| `pd` | `plan -destroy` | `tfpd` | Yes |
| `a` | `apply` | `tfa` | Yes |
| `aa` | `apply -auto-approve` | `tfaa` | Yes |
| `d` | `destroy` | `tfd` | Yes |
| `r` | `refresh` | `tfr` | Yes |
| `sh` | `show` | `tfsh` | No |
| `sl` | `state list` | `tfsl` | No |
| `o` | `output` | `tfo` | Yes |
| `v` | `version` | `tfv` | Yes |
| `fmt` | `fmt` | `tffmt` | Yes |
| `va` | `validate` | `tfva` | Yes |
| `ws` | `workspace` | `tfws` | Yes |

That is 15 aliases each for `tf`, `otf` and `hctf`, and 13 for `tg`: 58 in all. Installing tenv provides `tofu` and `terragrunt`, so `tf` then runs OpenTofu. See [Terraform](terraform.md#the-short-commands).

### Ansible

Defined when `ansible` is installed.

| Alias | Runs |
|---|---|
| `ap` | `ansible-playbook` |
| `avd` | `ansible-vault-decrypt` |
| `ave` | `ansible-vault-encrypt` |

## Installers

Run installers with `wb tools install <name>`. Running the command again upgrades the tool, and `wb tools upgrade <name>` does the same. `wb tools list --status` shows which are installed. [Commands](https://github.com/GingerGraham/workbench-core/blob/main/docs/guide/commands.md#wb-tools) in the core guide explains `wb tools`. On macOS, an installer that needs Homebrew stops without it, and names `wb tools install brew` when workbench-distro is installed.

"Checked" means the download is compared with a signature or digest from its publisher, and the installer stops if it fails. A pinned key is one the installer accepts only when its fingerprint matches.

| Installer | Installs | Verification | Explained in |
|---|---|---|---|
| `terraform` | Terraform, then TFLint | HashiCorp's signed packages with a pinned key on the Fedora, RHEL, Debian and Ubuntu families. The zip is **checked** against a signed `SHA256SUMS` on other Linux and on macOS without Homebrew. Homebrew's tap on macOS. | [Terraform](terraform.md#installing-terraform) |
| `tenv` | The tenv version manager, with its `tofu`, `terraform` and `terragrunt` programs | Every asset is **checked** against the release's checksums, and with cosign when it is installed. Packages install as root only when cosign has checked them. | [Terraform](terraform.md#installing-tenv) |
| `tflint` | TFLint | **Checked** against the SHA-256 GitHub publishes, or the release's `checksums.txt`. Homebrew on macOS. | [Terraform](terraform.md#tflint) |
| `ansible` | Ansible | Your package manager's checks, the Ansible PPA's key on Debian family systems, or pip's. | [Ansible](ansible.md#installing-ansible) |

Packages and repositories are installed as root, through `sudo`, or `run0` where `sudo` is not available to you. The zip and tarball routes and TFLint's Linux route need no root.

## Settings

Set these in `~/.config/workbench/local/settings.sh` (`wb settings edit`), or put them in front of one command.

| Name | Default | Effect |
|---|---|---|
| `TENV_INSTALL_REQUIRE_COSIGN` | `false` | `true` makes `wb tools install tenv` refuse anything cosign has not verified, with no tarball fallback. See [Terraform](terraform.md#what-tenvs-installer-checks). |
| `TENV_AUTO_INSTALL` | unset | A setting of tenv itself. `true` makes it install a tool version the first time you use it. |

## Files

| File or folder | Who owns it | Does an update touch it? |
|---|---|---|
| The module's shell files | workbench, loaded at shell start | Yes. Do not edit them. |
| `~/.config/workbench/local/settings.sh` | You | No |
| `/etc/yum.repos.d/workbench-hashicorp.repo` | The `terraform` installer | Rewritten each time you run it |
| `/etc/apt/sources.list.d/workbench-hashicorp.list`, `/usr/share/keyrings/workbench-hashicorp.gpg` | The `terraform` installer | Only by running it again |
| `~/.local/bin/terraform` | The `terraform` installer, on the zip route | Only by running it again |
| `~/.local/bin/tenv` and its programs | The `tenv` installer, on the tarball route | Only by running it again |
| `~/.local/bin/tflint`, `~/.local/bin/tf-lint/tflint-<version>/` | The `tflint` installer | Only by running it again |
| `~/.tfenv` | You. Workbench never touches it. | No |

Removing the module (`wb remove iac`) does not uninstall any tool and does not touch your `settings.sh`.

## Related

- [Terraform, OpenTofu and Terragrunt](terraform.md) and [Ansible](ansible.md): the concepts behind these entries.
