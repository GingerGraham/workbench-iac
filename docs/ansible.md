# Ansible

This page covers installing Ansible, the `ap`, `avd` and `ave` aliases, and the two vault helpers, `ansible-vault-decrypt` and `ansible-vault-encrypt`. Read it when you set up Ansible on a new machine, or when you work with encrypted files in an Ansible project.

## The problem

Ansible's install steps differ by system. Some distributions package it, Ubuntu is best served by a project-run repository, and elsewhere you fall back to pip. You want one command that picks.

Day to day, the awkward part is the vault. `ansible-vault` encrypts files that hold secrets, and asks for the password on every run unless it is told where a password file is. A project can say so in its `ansible.cfg`, and a one-off run can name a file. The helpers here read both for you, and handle several files in one call.

## Installing Ansible

```sh
wb tools install ansible
ansible --version
```

Run it again to upgrade. The route follows your package manager.

| Package manager | What the installer does |
|---|---|
| `apt` (Debian, Ubuntu and derivatives) | Installs `software-properties-common` if it is missing, adds Ansible's `ppa:ansible/ansible` with `apt-add-repository`, and installs `ansible`. |
| `dnf`, `yum` | `dnf install -y ansible`, or `yum install -y ansible`. |
| `zypper` | `zypper install -y ansible` |
| `pacman` | `pacman -S --noconfirm ansible` |
| `brew` (macOS) | `brew install ansible` |
| None of these | `pip3 install --upgrade ansible`, after asking PyPI for the latest version. It needs `pip3`. |

The package manager is the first of `apt`, `dnf`, `yum`, `zypper`, `pacman` and `brew` that the installer finds.

The package steps run as root, through `sudo`, or `run0` where `sudo` is not available to you. With `run0`, expect more than one password prompt.

**What is checked.** This installer does no check of its own. On every route it relies on what the package manager does for packages from your distribution's repositories, or on pip. The Ubuntu route adds a third-party repository, the Ansible PPA, and trusts the key that `apt-add-repository` imports for it. The pip route runs without `--user`, so it installs where pip's default puts it, and some systems refuse that unless you use a virtual environment.

## The aliases

They are defined when `ansible` is installed.

| Alias | Runs |
|---|---|
| `ap` | `ansible-playbook` |
| `avd` | `ansible-vault-decrypt` |
| `ave` | `ansible-vault-encrypt` |

An alias is not defined when your shell already has an alias or function of that name. Yours is kept, and `wb status` lists what was left alone. Until Ansible is installed, `wb functions` lists them as waiting for it.

## The vault helpers

```sh
ansible-vault-encrypt [-p <password-file>] <file>...
ansible-vault-decrypt [-p <password-file>] <file>...
```

Each runs `ansible-vault encrypt` or `ansible-vault decrypt` on every file you name, one at a time, in place. Use `-p` to name a file that holds the vault password. **Put `-p` first, before any file.** After a file, `-p` is dropped without a message and the password file's name that follows it is treated as one more file to encrypt or decrypt. Any other word that starts with `-` after the files is dropped without a message.

The password comes from the first of these that applies:

1. **The project's `ansible.cfg`.** If the current folder has an `ansible.cfg` with a `vault_password_file` setting, and the file it names exists, the helper runs `ansible-vault` with no password option and lets Ansible read the setting itself. Any `-p` you gave is ignored.
2. **`-p <password-file>`**, if that file exists. If it does not, the helper warns "Vault pass file not found" and goes on to the next step.
3. **A prompt.** `ansible-vault` asks for the password, once for each file.

### Walkthrough

```sh
cd ~/Projects/Personal/GitHub/webservers
ave group_vars/all/secrets.yml
avd group_vars/all/secrets.yml group_vars/db/secrets.yml
ave -p ~/.vault-pass.txt host_vars/web1/secrets.yml
```

The first line encrypts one file, and asks for a password if `ansible.cfg` names no password file. The second decrypts two. The third names a password file for a project that has none.

Keep a password file outside the project folder, readable only by you (`chmod 600`), and out of version control.

### Things to know

- Only an `ansible.cfg` in the **current folder** is read. The helper does not look in parent folders, in `~/.ansible.cfg`, or at the `ANSIBLE_CONFIG` variable. Ansible itself does, so a plain `ansible-vault` run elsewhere may find a password file the helper does not. It then prompts.
- The helper looks for the text `vault_password_file` anywhere in `ansible.cfg`, including in a comment, takes what follows the first `=` on the line with spaces removed, and checks that file relative to the current folder. A path that starts with `~`, or a file that does not exist, counts as no setting.
- If more than one line of `ansible.cfg` mentions `vault_password_file`, none counts as a setting.
- The helpers keep going after a file fails, and the result is that of the last file.

## Files and undoing it

The installer leaves no files of its own beyond the package, or the PPA in `/etc/apt/sources.list.d` on `apt` systems. Remove Ansible with the same package manager. `wb remove iac` stops loading the aliases and helpers. It does not uninstall Ansible.

## Related

- [Terraform, OpenTofu and Terragrunt](terraform.md): the other tools in this module.
- [Reference](reference.md): every alias, function and installer.
