#!/usr/bin/env bash
# shell/installers.sh — workbench-iac
# install-terraform, install-tenv, install-tflint, install-ansible and their
# per-distro helpers. Ported from workbench-precursor's lazy/installers-iac.sh
# (the Terraform/Ansible slice — that file split across Wave C modules, per
# the module map's own §7 call-out; the AWS/Azure/GCP and Helm slices live in
# workbench-cloud and workbench-containers respectively).
#
# WORKBENCH_OS/WORKBENCH_DISTRO/WORKBENCH_ARCH are workbench-core Core API
# platform facts (contracts/core-api.md), replacing the precursor's
# DOTFILES_OS/DOTFILES_DISTRO. _download_file_robust/_str_lower come from
# workbench-core's Core API.
#
# This file is self-contained on purpose: `wb tools` sources only the
# single register.installers[].src file named in the manifest — never a
# module's register.shell[] files too (see bin/wb's _wb_tools_invoke in
# workbench-core) — so install-terraform below carries its own private
# version-lookup helper (_iac_latest_terraform_version) rather than calling
# shell/terraform.sh's interactive get-latest-terraform-version, which is
# not guaranteed to be loaded in that process.

# _iac_brew_missing — the stop message for a macOS install
# that needs Homebrew. `wb tools install brew` comes from workbench-distro
# (workbench-core D134), so it is named only on a host that has it; anywhere
# else the message links Homebrew. workbench_tools_lookup is core's own tool
# registry lookup, and is absent when this file is sourced outside `wb tools`.
_iac_brew_missing() {
    if command -v workbench_tools_lookup &>/dev/null && workbench_tools_lookup brew &>/dev/null; then
        log_error "brew is required on macOS. Install it with: wb tools install brew"
    else
        log_error "brew is required on macOS. Install Homebrew from https://brew.sh, then run this again."
    fi
}

_iac_latest_terraform_version() {
    curl -fsS https://checkpoint-api.hashicorp.com/v1/check/terraform \
        | tr -d '\r' \
        | grep -Eo '"current_version":"[0-9]+\.[0-9]+\.[0-9]+"' \
        | grep -Eo '[0-9]+\.[0-9]+\.[0-9]+'
}

# ── Ansible install ───────────────────────────────────────────────────────────
_ansible-install-dnf() {
    local elevation_cmd; elevation_cmd="$(get-elevation-command)" || return 1
    [[ "${elevation_cmd}" == "run0" ]] && log_warn "run0 detected — multiple prompts expected"
    command -v dnf &>/dev/null || { log_error "dnf not found"; return 1; }
    log_info "Installing Ansible via dnf..."
    ${elevation_cmd} dnf install -y ansible
}

_ansible-install-yum() {
    local elevation_cmd; elevation_cmd="$(get-elevation-command)" || return 1
    command -v yum &>/dev/null || { log_error "yum not found"; return 1; }
    ${elevation_cmd} yum install -y ansible
}

_ansible-install-zypper() {
    local elevation_cmd; elevation_cmd="$(get-elevation-command)" || return 1
    command -v zypper &>/dev/null || { log_error "zypper not found"; return 1; }
    ${elevation_cmd} zypper install -y ansible
}

_ansible-install-pacman() {
    local elevation_cmd; elevation_cmd="$(get-elevation-command)" || return 1
    command -v pacman &>/dev/null || { log_error "pacman not found"; return 1; }
    ${elevation_cmd} pacman -S --noconfirm ansible
}

_ansible-add-ppa() {
    local elevation_cmd; elevation_cmd="$(get-elevation-command)" || return 1
    command -v apt-add-repository &>/dev/null || { log_error "apt-add-repository not found"; return 1; }
    ${elevation_cmd} apt update
    dpkg -l | grep -q software-properties-common \
        || ${elevation_cmd} apt install -y software-properties-common
    ${elevation_cmd} apt-add-repository -y ppa:ansible/ansible
}

_ansible-install-python() {
    command -v pip3 &>/dev/null || { log_error "pip3 is required"; return 1; }
    local pypi_json latest
    pypi_json="$(curl -fsS --connect-timeout 30 --max-time 60 https://pypi.org/pypi/ansible/json)" \
        || { log_error "Could not query PyPI for the latest Ansible version (network or HTTP error)"; return 1; }
    latest="$(printf '%s' "${pypi_json}" | grep -Eo '"version": *"[0-9]+\.[0-9]+\.[0-9]+",' | sed -E 's/.+"([0-9]+\.[0-9]+\.[0-9]+)",/\1/' | head -1)"
    [[ -z "${latest}" ]] && { log_error "Could not determine latest Ansible version"; return 1; }
    log_info "Installing Ansible ${latest} via pip3..."
    pip3 install --upgrade ansible --disable-pip-version-check
}

install-ansible() {
    log_info "Installing Ansible..."
    [[ -z "${PACKAGE_MANAGER:-}" ]] && detect-package-manager
    case "${PACKAGE_MANAGER:-}" in
        dnf)    _ansible-install-dnf ;;
        yum)    _ansible-install-yum ;;
        zypper) _ansible-install-zypper ;;
        pacman) _ansible-install-pacman ;;
        apt)    _ansible-add-ppa && { local ec; ec="$(get-elevation-command)"; ${ec} apt install -y ansible; } ;;
        brew)   brew install ansible ;;
        *)      _ansible-install-python ;;
    esac
}

installed-ansible() {
    command -v ansible &>/dev/null
}

# ── Terraform install (workbench-core D103) ──────────────────────────────────
# terraform from HashiCorp's own signed packages: their dnf repository on
# rhel-family hosts and their apt repository on debian-family hosts (both
# with the package key pinned), the hashicorp/tap Homebrew tap on macOS, and
# otherwise the release zip, whose SHA256SUMS is checked against the pinned
# release key with gpgv. workbench no longer manages tfenv. tenv (below) is
# the alternative for several terraform/tofu versions.
#
# _WB_TEST_SYSROOT prefixes every /etc path read or written here, the same
# test hook workbench-core's vendor-key helpers use; it is never set outside
# tests.

# HashiCorp signing keys, from the brief's table (taken from
# https://www.hashicorp.com/trust/security). Checked 2026-10-26: the package
# key is the key served at both _HASHICORP_RPM_KEY_URL and
# _HASHICORP_APT_KEY_URL; the release key is in _HASHICORP_RELEASE_KEY_URL.
# The trust/security page itself was not re-read then (HTTP 429). Public
# fingerprints, not secrets.
_HASHICORP_PKG_KEY_FPR="D55C0D1AC78A8D8126CB631CFC9CA96ACA026560"      # gitleaks:allow
_HASHICORP_RELEASE_KEY_FPR="C874011F0AB405110D02105534365D9472D7468F"  # gitleaks:allow
_HASHICORP_RPM_KEY_URL="https://rpm.releases.hashicorp.com/gpg"
_HASHICORP_APT_KEY_URL="https://apt.releases.hashicorp.com/gpg"
_HASHICORP_RELEASE_KEY_URL="https://www.hashicorp.com/.well-known/pgp-key.txt"

# _tf_os_release_field <KEY>
# Prints KEY's value from /etc/os-release, unquoted; non-zero when unset.
_tf_os_release_field() {
    local file="${_WB_TEST_SYSROOT:-}/etc/os-release" line val
    [[ -r "${file}" ]] || return 1
    line="$(grep -E "^$1=" "${file}" | head -1)"
    val="${line#*=}"
    val="${val#\"}"; val="${val%\"}"
    val="${val#\'}"; val="${val%\'}"
    [[ -n "${val}" ]] || return 1
    printf '%s\n' "${val}"
}

# _tf_vendor_source_present <dir> <own-file-name> <ERE> <suffix> [<suffix> ...]
# True when a <dir>/*<suffix> file the package manager reads, other than
# workbench's own <own-file-name>, matches <ERE>: HashiCorp's own repository
# is already configured.
_tf_vendor_source_present() {
    local dir="$1" own="$2" pattern="$3" suffix f
    shift 3
    [[ -d "${dir}" ]] || return 1
    for suffix in "$@"; do
        for f in "${dir}"/*"${suffix}"; do
            [[ -f "${f}" && "${f##*/}" != "${own}" ]] || continue
            grep -qE "${pattern}" "${f}" 2>/dev/null && return 0
        done
    done
    return 1
}

# _tf_tenv_present — tenv is installed: on PATH, or in ~/.local/bin, where
# its tarball install (_tenv-install-tarball) puts it with its own terraform
# proxy.
_tf_tenv_present() {
    command -v tenv &>/dev/null || [[ -x "${HOME}/.local/bin/tenv" ]]
}

# _tf_warn_version_managers — once per install-terraform. A user who already
# manages terraform with tenv or tfenv is pointed back at it: a second
# terraform means PATH order decides which one runs. The install carries on.
# ~/.tfenv is the user's own; never touched.
_tf_warn_version_managers() {
    if _tf_tenv_present; then
        log_warn "tenv is installed and manages terraform versions itself. Use it instead of installing terraform separately: tenv tf install latest && tenv tf use latest. With both, the terraform earlier on PATH runs."
    fi
    if [[ -e "${HOME}/.tfenv/bin/tfenv" ]]; then
        log_warn "tfenv is installed (~/.tfenv). workbench no longer manages it, but you can keep using it for terraform instead: tfenv install latest && tfenv use latest. While ~/.tfenv/bin is on PATH, its terraform shim shadows this install. To switch, remove ~/.tfenv."
    fi
}

# Fedora and RHEL-family hosts: HashiCorp's dnf repository, written as
# workbench-hashicorp.repo with the package key pinned and stored locally and
# only terraform allowed from it (_wb_dnf_vendor_repo). The id is not
# HashiCorp's own "hashicorp": an existing hashicorp.repo is used as it is,
# never overwritten or narrowed to terraform.
_tf-install-rpm() {
    local root="${_WB_TEST_SYSROOT:-}" pm family ec
    if command -v dnf &>/dev/null; then pm="dnf"
    elif command -v yum &>/dev/null; then pm="yum"
    else log_error "terraform: neither dnf nor yum found"; return 1
    fi
    case "$(_tf_os_release_field ID)" in
        fedora) family="fedora" ;;
        *)      family="RHEL" ;;
    esac
    ec="$(get-elevation-command)" || return 1

    if _tf_vendor_source_present "${root}/etc/yum.repos.d" "workbench-hashicorp.repo" \
            '^\[hashicorp\]|rpm\.releases\.hashicorp\.com' .repo; then
        log_info "terraform: HashiCorp's own ${pm} repository is already configured — using it"
    else
        log_info "terraform: adding HashiCorp's ${pm} repository (workbench-hashicorp, terraform only)"
        _wb_dnf_vendor_repo --id workbench-hashicorp --name "HashiCorp Stable (workbench)" \
            --baseurl "https://rpm.releases.hashicorp.com/${family}/\$releasever/\$basearch/stable" \
            --key-url "${_HASHICORP_RPM_KEY_URL}" --fingerprint "${_HASHICORP_PKG_KEY_FPR}" \
            --include terraform \
            || { log_error "terraform: could not set up HashiCorp's repository with the pinned key ${_HASHICORP_PKG_KEY_FPR} — not installing"; return 1; }
    fi

    if rpm -q terraform &>/dev/null; then
        ${ec} "${pm}" upgrade -y terraform
    else
        ${ec} "${pm}" install -y terraform
    fi
}

# Debian/Ubuntu-family hosts: HashiCorp's apt repository, signed-by a keyring
# holding only the pinned package key. An existing HashiCorp source list is
# used as it is.
_tf-install-deb() {
    local root="${_WB_TEST_SYSROOT:-}" codename arch ec
    local keyring="/usr/share/keyrings/workbench-hashicorp.gpg"
    local list="/etc/apt/sources.list.d/workbench-hashicorp.list"
    command -v apt-get &>/dev/null || { log_error "terraform: apt-get not found"; return 1; }
    ec="$(get-elevation-command)" || return 1

    if _tf_vendor_source_present "${root}/etc/apt/sources.list.d" "workbench-hashicorp.list" \
            'apt\.releases\.hashicorp\.com' .list .sources; then
        log_info "terraform: HashiCorp's own apt source is already configured — using it"
    else
        codename="$(_tf_os_release_field UBUNTU_CODENAME)" \
            || codename="$(_tf_os_release_field VERSION_CODENAME)" \
            || codename=""
        case "${codename}" in
            ''|*[!a-z0-9-]*) log_error "terraform: could not read the release codename from /etc/os-release"; return 1 ;;
        esac
        arch="$(dpkg --print-architecture 2>/dev/null)"
        case "${arch}" in
            ''|*[!a-z0-9-]*) log_error "terraform: could not determine the dpkg architecture"; return 1 ;;
        esac
        log_info "terraform: adding HashiCorp's apt repository (${codename}, ${arch})"
        _wb_apt_keyring_pinned "${_HASHICORP_APT_KEY_URL}" "${keyring}" "${_HASHICORP_PKG_KEY_FPR}" \
            || { log_error "terraform: could not install HashiCorp's apt key with the pinned fingerprint ${_HASHICORP_PKG_KEY_FPR} — not installing"; return 1; }
        ${ec} install -d -m 0755 "${root}/etc/apt/sources.list.d" \
            || { log_error "terraform: could not create /etc/apt/sources.list.d"; return 1; }
        printf 'deb [arch=%s signed-by=%s] https://apt.releases.hashicorp.com %s main\n' \
                "${arch}" "${keyring}" "${codename}" \
            | ${ec} tee "${root}${list}" >/dev/null \
            || { log_error "terraform: could not write ${list}"; return 1; }
    fi

    ${ec} apt-get update || { log_error "terraform: apt-get update failed"; return 1; }
    ${ec} apt-get install -y terraform
}

# macOS with Homebrew: HashiCorp's tap. homebrew-core's terraform is frozen
# at an old version.
_tf-install-mac() {
    brew tap hashicorp/tap || { log_error "terraform: brew tap hashicorp/tap failed"; return 1; }
    if brew list hashicorp/tap/terraform &>/dev/null; then
        brew upgrade hashicorp/tap/terraform
    else
        brew install hashicorp/tap/terraform
    fi
}

# _tf-install-zip <version>
# Everywhere else (openSUSE, Arch, unknown distros, macOS without brew): the
# release zip into ~/.local/bin. Its SHA256SUMS must carry a good signature
# from the pinned release key (gpgv), and the zip must match its line there.
# Fails closed at every step; nothing is written to ~/.local/bin unless all
# of them pass.
_tf-install-zip() {
    local v="$1" os arch base sums zip tmp sha
    [[ "${v}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { log_error "terraform: invalid version '${v}'"; return 1; }
    # tenv's tarball install keeps its terraform proxy at this same path.
    # Overwriting it would break tenv, so stop and leave terraform to tenv.
    if [[ -x "${HOME}/.local/bin/tenv" && -e "${HOME}/.local/bin/terraform" ]]; then
        log_error "terraform: ~/.local/bin/terraform is tenv's proxy — not overwriting it. Use tenv for terraform: tenv tf install ${v} && tenv tf use ${v}"
        return 1
    fi

    local tool
    for tool in gpg gpgv unzip; do
        command -v "${tool}" &>/dev/null \
            || { log_error "terraform: ${tool} is required to verify and unpack the release zip — install it and retry"; return 1; }
    done
    case "${WORKBENCH_OS}" in
        Linux) os="linux" ;;
        Mac)   os="darwin" ;;
        *) log_error "terraform: unsupported OS ${WORKBENCH_OS}"; return 1 ;;
    esac
    case "${WORKBENCH_ARCH}" in
        x86_64|amd64)  arch="amd64" ;;
        aarch64|arm64) arch="arm64" ;;
        *) log_error "terraform: unsupported architecture ${WORKBENCH_ARCH}"; return 1 ;;
    esac

    if [[ -x "${HOME}/.local/bin/terraform" ]] \
        && "${HOME}/.local/bin/terraform" version 2>/dev/null | head -1 | grep -qx "Terraform v${v}"; then
        log_info "Terraform ${v} already installed in ~/.local/bin"
        return 0
    fi

    base="https://releases.hashicorp.com/terraform/${v}"
    sums="terraform_${v}_SHA256SUMS"
    zip="terraform_${v}_${os}_${arch}.zip"
    tmp="$(mktemp -d)" || { log_error "terraform: could not create a temporary directory"; return 1; }

    if ! _download_file_robust "${base}/${sums}" "${tmp}/${sums}" \
        || ! _download_file_robust "${base}/${sums}.sig" "${tmp}/${sums}.sig" \
        || ! _download_file_robust "${_HASHICORP_RELEASE_KEY_URL}" "${tmp}/release-key.asc"; then
        log_error "terraform: could not download ${sums}, its signature or HashiCorp's release key"
        rm -rf "${tmp}"; return 1
    fi
    _wb_key_extract_pinned "${tmp}/release-key.asc" "${tmp}/release-key.gpg" binary "${_HASHICORP_RELEASE_KEY_FPR}" \
        || { log_error "terraform: the served release key is not ${_HASHICORP_RELEASE_KEY_FPR} — not installing"; rm -rf "${tmp}"; return 1; }
    gpgv --keyring "${tmp}/release-key.gpg" "${tmp}/${sums}.sig" "${tmp}/${sums}" >/dev/null 2>&1 \
        || { log_error "terraform: ${sums} has no good signature from HashiCorp's release key — not installing"; rm -rf "${tmp}"; return 1; }

    sha="$(awk -v a="${zip}" '$2 == a || $2 == "*" a { print tolower($1); exit }' "${tmp}/${sums}")"
    [[ "${sha}" =~ ^[0-9a-f]{64}$ ]] \
        || { log_error "terraform: ${sums} lists no SHA-256 for ${zip}"; rm -rf "${tmp}"; return 1; }
    log_info "terraform: downloading ${zip} ..."
    _wb_fetch_verified "${base}/${zip}" "${tmp}/terraform.zip" "${sha}" \
        || { rm -rf "${tmp}"; return 1; }

    if ! { mkdir -p "${tmp}/unpacked" \
            && unzip -q -o "${tmp}/terraform.zip" terraform -d "${tmp}/unpacked" \
            && [[ -f "${tmp}/unpacked/terraform" ]]; }; then
        log_error "terraform: could not unpack terraform from ${zip}"
        rm -rf "${tmp}"; return 1
    fi
    if ! { mkdir -p "${HOME}/.local/bin" \
            && install -m 755 "${tmp}/unpacked/terraform" "${HOME}/.local/bin/terraform"; }; then
        log_error "terraform: could not install ~/.local/bin/terraform"
        rm -rf "${tmp}"; return 1
    fi
    rm -rf "${tmp}"
    log_info "Terraform ${v} installed to ~/.local/bin/terraform"
    [[ ":${PATH}:" == *":${HOME}/.local/bin:"* ]] \
        || log_warn "terraform: ~/.local/bin is not on PATH — add it in ~/.config/workbench/local/settings.sh"
}

# install-tflint is this same module's own installer (below).
install-terraform() {
    local tf_version rc
    _tf_warn_version_managers
    case "${WORKBENCH_OS}" in
        Mac)
            if command -v brew &>/dev/null; then
                _tf-install-mac
            else
                tf_version="$(_iac_latest_terraform_version)"
                [[ -n "${tf_version}" ]] || { log_error "Could not determine the latest Terraform version"; return 1; }
                _tf-install-zip "${tf_version}"
            fi
            ;;
        Linux)
            case "${WORKBENCH_DISTRO:-unknown}" in
                rhel)   _tf-install-rpm ;;
                debian) _tf-install-deb ;;
                *)
                    tf_version="$(_iac_latest_terraform_version)"
                    [[ -n "${tf_version}" ]] || { log_error "Could not determine the latest Terraform version"; return 1; }
                    _tf-install-zip "${tf_version}"
                    ;;
            esac
            ;;
        *) log_error "Unsupported OS"; return 1 ;;
    esac
    rc=$?
    [[ ${rc} -eq 0 ]] || return "${rc}"

    install-tflint || log_warn "terraform is installed, but installing tflint failed — run 'wb tools install tflint' to retry"
    return 0
}

installed-terraform() {
    command -v terraform &>/dev/null
}

# ── tenv install (OpenTofu / Terraform version manager) ───────────────────────
# Upstream: https://github.com/tofuutils/tenv
# Release artifacts are cosign-signed. We verify the checksums file and the asset
# with cosign when it's present, then always confirm the asset's own SHA256.
# The rpm and deb installs (dnf/yum/zypper/apt) are installed as root, so they
# go ahead only once cosign has verified them. Without cosign they fall back
# to the release tarball in ~/.local/bin (_tenv_fallback_to_tarball): no root,
# SHA256-only, with a warning. A cosign verification that fails stops the
# install. The pacman and tarball paths accept SHA256-only. Setting
# TENV_INSTALL_REQUIRE_COSIGN=true refuses anything cosign hasn't verified.

# Extract a browser_download_url whose filename matches an extended regex.
_tenv_asset_url() {
    local api_json="$1" pattern="$2"
    printf '%s' "${api_json}" \
        | grep -Eo '"browser_download_url": *"[^"]+"' \
        | sed -E 's/.*"(https[^"]+)"/\1/' \
        | grep -E "${pattern}" \
        | head -1
}

# cosign keyless verification of a blob against its detached sig + certificate.
_tenv_cosign_verify() {
    # $1 file  $2 sig  $3 pem  $4 tag
    cosign verify-blob \
        --certificate-identity "https://github.com/tofuutils/tenv/.github/workflows/release.yml@refs/tags/$4" \
        --certificate-oidc-issuer "https://token.actions.githubusercontent.com" \
        --signature "$2" \
        --certificate "$3" \
        "$1"
}

# Download asset + checksums (+ sigs/pems) into $1, verify, and on success set
# _TENV_VERIFIED_ASSET to the verified asset path. Returns non-zero on any
# verification failure. (Path is returned via a variable, not stdout, so logger
# output can't contaminate it.)
_tenv_fetch_and_verify() {
    local tmp="$1" tag="$2" asset_pattern="$3" api_json="$4"
    _TENV_VERIFIED_ASSET=""
    # true only once cosign has verified both the checksums file and the
    # asset itself — read by _tenv-install-rpm before it bypasses zypper's
    # signature check (security review M3).
    _TENV_COSIGN_VERIFIED=false

    local asset_url sig_url pem_url sums_url sums_sig_url sums_pem_url
    asset_url="$(_tenv_asset_url     "${api_json}" "${asset_pattern}\$")"
    sig_url="$(_tenv_asset_url       "${api_json}" "${asset_pattern}\.sig\$")"
    pem_url="$(_tenv_asset_url       "${api_json}" "${asset_pattern}\.pem\$")"
    sums_url="$(_tenv_asset_url      "${api_json}" "_checksums\.txt\$")"
    sums_sig_url="$(_tenv_asset_url  "${api_json}" "_checksums\.txt\.sig\$")"
    sums_pem_url="$(_tenv_asset_url  "${api_json}" "_checksums\.txt\.pem\$")"

    [[ -z "${asset_url}" ]] && { log_error "tenv: no asset matching /${asset_pattern}/ in ${tag}"; return 1; }
    [[ -z "${sums_url}"  ]] && { log_error "tenv: checksums file not found in ${tag}"; return 1; }

    local asset; asset="$(basename "${asset_url}")"
    log_info "tenv: downloading ${asset} ..."
    _download_file_robust "${asset_url}" "${tmp}/${asset}"                   || return 1
    _download_file_robust "${sums_url}"  "${tmp}/$(basename "${sums_url}")"  || return 1

    if command -v cosign &>/dev/null; then
        if [[ -n "${sig_url}" && -n "${pem_url}" && -n "${sums_sig_url}" && -n "${sums_pem_url}" ]]; then
            _download_file_robust "${sig_url}"      "${tmp}/$(basename "${sig_url}")"      || return 1
            _download_file_robust "${pem_url}"      "${tmp}/$(basename "${pem_url}")"      || return 1
            _download_file_robust "${sums_sig_url}" "${tmp}/$(basename "${sums_sig_url}")" || return 1
            _download_file_robust "${sums_pem_url}" "${tmp}/$(basename "${sums_pem_url}")" || return 1

            log_info "tenv: verifying checksums signature with cosign ..."
            ( builtin cd -- "${tmp}" && _tenv_cosign_verify \
                "$(basename "${sums_url}")" "$(basename "${sums_sig_url}")" "$(basename "${sums_pem_url}")" "${tag}" ) \
                || { log_error "tenv: cosign verification of checksums failed"; return 1; }

            log_info "tenv: verifying ${asset} signature with cosign ..."
            ( builtin cd -- "${tmp}" && _tenv_cosign_verify \
                "${asset}" "$(basename "${sig_url}")" "$(basename "${pem_url}")" "${tag}" ) \
                || { log_error "tenv: cosign verification of ${asset} failed"; return 1; }
            _TENV_COSIGN_VERIFIED=true
        elif [[ "${TENV_INSTALL_REQUIRE_COSIGN:-false}" == "true" ]]; then
            log_error "tenv: cosign required (TENV_INSTALL_REQUIRE_COSIGN=true) but signature assets are missing for ${tag}"
            return 1
        else
            log_warn "tenv: cosign present but signature assets missing for ${tag} — skipping cosign step"
        fi
    elif [[ "${TENV_INSTALL_REQUIRE_COSIGN:-false}" == "true" ]]; then
        log_error "tenv: cosign required (TENV_INSTALL_REQUIRE_COSIGN=true) but not installed. Run 'wb tools install cosign' (workbench-security)."
        return 1
    else
        log_warn "tenv: cosign not installed — SHA256-only verification. Run 'wb tools install cosign' (workbench-security) for signature checks."
    fi

    # The asset's own line only. `sha256sum -c --ignore-missing` passed when
    # any listed file matched (security status N20).
    log_info "tenv: verifying SHA256 checksum of ${asset} ..."
    local expected actual
    expected="$(awk -v a="${asset}" '$2 == a || $2 == "*" a { print tolower($1); exit }' \
        "${tmp}/$(basename "${sums_url}")")"
    actual="$(_wb_sha256 "${tmp}/${asset}")"
    if [[ -z "${expected}" || "${expected}" != "${actual}" ]]; then
        log_error "tenv: SHA256 verification of ${asset} failed"
        return 1
    fi

    _TENV_VERIFIED_ASSET="${tmp}/${asset}"
    return 0
}

# _tenv_fallback_to_tarball <package-kind> <tag> <api-json>
# Last resort when cosign couldn't verify a package that would be installed
# as root (decision of 2026-10-24): install the release tarball into
# ~/.local/bin instead — no root, SHA-256 checked, no signature. A cosign
# verification that FAILED never reaches this: _tenv_fetch_and_verify
# returns non-zero and the install stops.
_tenv_fallback_to_tarball() {
    local kind="$1" tag="$2" api_json="$3"
    if [[ "${TENV_INSTALL_REQUIRE_COSIGN:-false}" == "true" ]]; then
        log_error "tenv: TENV_INSTALL_REQUIRE_COSIGN=true and cosign could not verify the ${kind} package — not installing"
        return 1
    fi
    log_warn "tenv: cosign is not available to verify the ${kind} package, so it won't be installed as root."
    log_warn "tenv: installing the release tarball to ~/.local/bin instead (SHA-256 checked, not signature-verified)."
    log_warn "tenv: for the signed ${kind}, install cosign (wb tools install cosign, or your package manager) and run 'wb tools install tenv' again."
    _tenv-install-tarball "${tag}" "${api_json}"
}

_tenv-install-rpm() {
    local tag="$1" api_json="$2" arch
    case "${WORKBENCH_ARCH}" in
        x86_64|amd64)  arch="amd64" ;;
        aarch64|arm64) arch="arm64" ;;
        *) log_error "tenv: unsupported architecture ${WORKBENCH_ARCH}"; return 1 ;;
    esac
    local tmp; tmp="$(mktemp -d)" \
        || { log_error "tenv: could not create a temporary directory"; return 1; }
    _tenv_fetch_and_verify "${tmp}" "${tag}" "tenv_${tag}_${arch}\.rpm" "${api_json}" \
        || { rm -rf "${tmp}"; return 1; }
    # Every rpm path (dnf, yum, zypper) installs a local file that the package
    # manager does not verify against a trusted key, so only a cosign-verified
    # one is installed as root; otherwise fall back to the tarball.
    if [[ "${_TENV_COSIGN_VERIFIED}" != "true" ]]; then
        rm -rf "${tmp}"
        _tenv_fallback_to_tarball rpm "${tag}" "${api_json}"
        return $?
    fi
    local ec; ec="$(get-elevation-command)" || { rm -rf "${tmp}"; return 1; }
    log_info "tenv: installing $(basename "${_TENV_VERIFIED_ASSET}") ..."
    if command -v dnf &>/dev/null; then
        # dnf does not check the signature of a LOCAL rpm unless
        # localpkg_gpgcheck=1 (default 0), which is why only a cosign-verified
        # rpm gets here. No tenv RPM signing key is pinned, so there is
        # nothing to `rpm -K` against; see README.md "What install-tenv
        # verifies".
        ${ec} dnf install -y "${_TENV_VERIFIED_ASSET}"
    elif command -v zypper &>/dev/null; then
        # zypper refuses unsigned local RPMs; bypassed only after the cosign
        # gate above (security review M3).
        ${ec} zypper --non-interactive install --allow-unsigned-rpm "${_TENV_VERIFIED_ASSET}"  # pattern-scan:ignore -- only reached after cosign verified the asset (_TENV_COSIGN_VERIFIED gate above)
    else
        ${ec} yum install -y "${_TENV_VERIFIED_ASSET}"
    fi
    local rc=$?; rm -rf "${tmp}"; return $rc
}

_tenv-install-deb() {
    local tag="$1" api_json="$2" arch
    case "${WORKBENCH_ARCH}" in
        x86_64|amd64)  arch="amd64" ;;
        aarch64|arm64) arch="arm64" ;;
        *) log_error "tenv: unsupported architecture ${WORKBENCH_ARCH}"; return 1 ;;
    esac
    local tmp; tmp="$(mktemp -d)" \
        || { log_error "tenv: could not create a temporary directory"; return 1; }
    _tenv_fetch_and_verify "${tmp}" "${tag}" "tenv_${tag}_${arch}\.deb" "${api_json}" \
        || { rm -rf "${tmp}"; return 1; }
    # dpkg -i does no signature check of a local .deb, so only a
    # cosign-verified one is installed; otherwise fall back to the tarball.
    if [[ "${_TENV_COSIGN_VERIFIED}" != "true" ]]; then
        rm -rf "${tmp}"
        _tenv_fallback_to_tarball deb "${tag}" "${api_json}"
        return $?
    fi
    local ec; ec="$(get-elevation-command)" || { rm -rf "${tmp}"; return 1; }
    log_info "tenv: installing $(basename "${_TENV_VERIFIED_ASSET}") ..."
    ${ec} dpkg -i "${_TENV_VERIFIED_ASSET}" || ${ec} apt-get install -f -y
    local rc=$?; rm -rf "${tmp}"; return $rc
}

_tenv-install-arch() {
    local tag="$1" api_json="$2"
    local tmp; tmp="$(mktemp -d)" \
        || { log_error "tenv: could not create a temporary directory"; return 1; }
    _tenv_fetch_and_verify "${tmp}" "${tag}" "tenv_${tag}_.*\.pkg\.tar\.zst" "${api_json}" \
        || { rm -rf "${tmp}"; return 1; }
    local ec; ec="$(get-elevation-command)" || { rm -rf "${tmp}"; return 1; }
    log_info "tenv: installing $(basename "${_TENV_VERIFIED_ASSET}") ..."
    ${ec} pacman -U --noconfirm "${_TENV_VERIFIED_ASSET}"
    local rc=$?; rm -rf "${tmp}"; return $rc
}

# Generic fallback, and the rpm/deb paths' last resort without cosign: extract
# binaries to ~/.local/bin (root-free). The tarballs use goreleaser's
# x86_64/arm64 arch tokens, unlike the packages' amd64/arm64.
_tenv-install-tarball() {
    local tag="$1" api_json="$2"
    local tmp; tmp="$(mktemp -d)" \
        || { log_error "tenv: could not create a temporary directory"; return 1; }
    local tar_arch
    case "${WORKBENCH_ARCH}" in
        x86_64|amd64)  tar_arch="x86_64" ;;
        aarch64|arm64) tar_arch="arm64" ;;
        *) log_error "tenv: unsupported architecture ${WORKBENCH_ARCH}"; rm -rf "${tmp}"; return 1 ;;
    esac
    _tenv_fetch_and_verify "${tmp}" "${tag}" "tenv_${tag}_Linux_${tar_arch}\.tar\.gz" "${api_json}" \
        || { rm -rf "${tmp}"; return 1; }
    log_info "tenv: extracting to ~/.local/bin ..."
    mkdir -p "${HOME}/.local/bin"
    tar -xzf "${_TENV_VERIFIED_ASSET}" -C "${tmp}" \
        || { log_error "tenv: extraction failed"; rm -rf "${tmp}"; return 1; }
    local b
    for b in tenv tofu terraform tf tg tm at terragrunt terramate atmos; do
        [[ -f "${tmp}/${b}" ]] && { command cp "${tmp}/${b}" "${HOME}/.local/bin/${b}"; chmod +x "${HOME}/.local/bin/${b}"; }
    done
    rm -rf "${tmp}"
    command -v tenv &>/dev/null || { log_error "tenv: not on PATH after install (is ~/.local/bin on PATH?)"; return 1; }
}

install-tenv() {
    log_info "Installing or updating tenv (OpenTofu / Terraform version manager)..."
    command -v curl &>/dev/null || { log_error "curl is required"; return 1; }

    if [[ "${WORKBENCH_OS}" == "Mac" ]]; then
        command -v brew &>/dev/null || { _iac_brew_missing; return 1; }
        if brew list tenv &>/dev/null; then brew upgrade tenv; else brew install tenv; fi
        return $?
    fi

    local api_json tag
    api_json="$(curl -fsSL https://api.github.com/repos/tofuutils/tenv/releases/latest)" \
        || { log_error "tenv: could not query release API"; return 1; }
    tag="$(printf '%s' "${api_json}" | grep -E '"tag_name":' | sed -E 's/.*"tag_name": *"([^"]+)".*/\1/')"
    [[ -z "${tag}" ]] && { log_error "tenv: could not determine latest version"; return 1; }
    log_info "tenv: latest release is ${tag}"

    if command -v tenv &>/dev/null; then
        local current; current="$(tenv version 2>/dev/null | grep -Eo 'v[0-9]+\.[0-9]+\.[0-9]+' | head -1)"
        if [[ "${current}" == "${tag}" ]]; then
            log_info "tenv ${tag} already installed"; return 0
        fi
        log_info "tenv: updating ${current:-unknown} → ${tag}"
    fi

    [[ -z "${PACKAGE_MANAGER:-}" ]] && detect-package-manager

    case "${PACKAGE_MANAGER:-}" in
        dnf|yum)  _tenv-install-rpm     "${tag}" "${api_json}" ;;
        zypper)   _tenv-install-rpm     "${tag}" "${api_json}" ;;
        apt)      _tenv-install-deb     "${tag}" "${api_json}" ;;
        pacman)   _tenv-install-arch    "${tag}" "${api_json}" ;;
        *)        _tenv-install-tarball "${tag}" "${api_json}" ;;
    esac
    local rc=$?

    if [[ $rc -eq 0 ]] && command -v tenv &>/dev/null; then
        log_info "tenv installed: $(tenv version 2>/dev/null | head -1)"
        log_info "Set TENV_AUTO_INSTALL=true in ~/.config/workbench/local/settings.sh if you want tofu/terraform versions to install on first use."
        command -v cosign &>/dev/null \
            || log_warn "cosign not present: tenv falls back to PGP/SHA for tofu & terraform checks. Run 'wb tools install cosign' (workbench-security) for full cosign verification."
    fi
    return $rc
}

installed-tenv() {
    command -v tenv &>/dev/null
}

# ── TFLint install ────────────────────────────────────────────────────────────
_tflint-install-linux() {
    local api_response ver
    api_response="$(curl -fsS https://api.github.com/repos/terraform-linters/tflint/releases/latest)" \
        || { log_error "Could not query the latest TFLint release (network or GitHub API rate limit)"; return 1; }
    ver="$(printf '%s' "${api_response}" | grep '"tag_name":' | sed -E 's/.+"v([^"]+)".+/\1/' | head -1)"
    [[ -z "${ver}" ]] && { log_error "Could not determine TFLint version"; return 1; }

    if command -v tflint &>/dev/null; then
        local current
        current="$(tflint --version | grep -Eo '[0-9]+\.[0-9]+\.[0-9]+' | head -1)"
        [[ "${current}" == "${ver}" ]] && { log_info "TFLint ${ver} already installed"; return 0; }
    fi

    command -v unzip &>/dev/null || { log_error "unzip required for TFLint install"; return 1; }

    local arch
    case "${WORKBENCH_ARCH}" in
        x86_64|amd64)  arch="amd64" ;;
        aarch64|arm64) arch="arm64" ;;
        *) log_error "TFLint: unsupported architecture ${WORKBENCH_ARCH}"; return 1 ;;
    esac

    # Release zip verified against the SHA-256 GitHub publishes for it, or the
    # release's checksums.txt — replaces running TFLint's installer script from master
    # (security review M3).
    local asset="tflint_linux_${arch}.zip"
    local url="https://github.com/terraform-linters/tflint/releases/download/v${ver}/${asset}"
    local expect
    expect="$(_wb_gh_asset_digest "${api_response}" "${url}")"
    [[ -z "${expect}" ]] && expect="sums:https://github.com/terraform-linters/tflint/releases/download/v${ver}/checksums.txt"

    local tmp_dir; tmp_dir="$(mktemp -d)" \
        || { log_error "TFLint: could not create a temporary directory"; return 1; }
    _wb_fetch_verified "${url}" "${tmp_dir}/${asset}" "${expect}" || { rm -rf "${tmp_dir}"; return 1; }
    unzip -q -o "${tmp_dir}/${asset}" -d "${tmp_dir}" \
        || { log_error "TFLint: failed to extract ${asset}"; rm -rf "${tmp_dir}"; return 1; }
    [[ -f "${tmp_dir}/tflint" ]] || { log_error "TFLint: binary not found in ${asset}"; rm -rf "${tmp_dir}"; return 1; }

    local install_path="${HOME}/.local/bin/tf-lint/tflint-${ver}"
    # Fail fast, before any existing tflint is touched by the symlink swap below.
    mkdir -p "${install_path}" \
        || { log_error "TFLint: failed to create ${install_path}"; rm -rf "${tmp_dir}"; return 1; }
    install -m 755 "${tmp_dir}/tflint" "${install_path}/tflint" \
        || { log_error "TFLint: failed to install binary to ${install_path}"; rm -rf "${tmp_dir}"; return 1; }
    rm -rf "${tmp_dir}"
    [[ -x "${install_path}/tflint" ]] || { log_error "TFLint: installed binary missing or not executable"; return 1; }

    # Swap the tflint on PATH for the new one without ever leaving a partial
    # state: build the new symlink under a temporary name first, displace any
    # existing tflint in a way that can be undone, rename the new link into
    # place, and put everything back if that last step fails. Every step is
    # checked; a failure leaves the previous install exactly as it was.
    local bin_dir="${HOME}/.local/bin"
    local link="${bin_dir}/tflint"
    local tmp_link="${bin_dir}/.tflint.new.$$"
    mkdir -p "${bin_dir}" \
        || { log_error "TFLint: failed to create ${bin_dir}"; return 1; }
    rm -f "${tmp_link}"
    ln -s "${install_path}/tflint" "${tmp_link}" \
        || { log_error "TFLint: failed to create symlink ${tmp_link}"; rm -f "${tmp_link}"; return 1; }

    local existing displaced="" restore_target=""
    existing="$(command -v tflint 2>/dev/null)"
    if [[ "${existing}" == /* && ( -e "${existing}" || -L "${existing}" ) ]]; then
        if [[ -L "${existing}" && "${existing}" == "${link}" ]]; then
            : # our own link: the rename below replaces it atomically
        elif [[ -L "${existing}" ]]; then
            restore_target="$(readlink "${existing}")"
            rm -f "${existing}" \
                || { log_error "TFLint: could not remove existing symlink ${existing}"; rm -f "${tmp_link}"; return 1; }
            displaced="removed"
        else
            command mv "${existing}" "${existing}.old" \
                || { log_error "TFLint: could not move existing ${existing} aside"; rm -f "${tmp_link}"; return 1; }
            displaced="moved"
        fi
    fi

    if ! mv -f "${tmp_link}" "${link}"; then
        log_error "TFLint: failed to link ${link}; restoring the previous install"
        rm -f "${tmp_link}"
        case "${displaced}" in
            moved)   command mv "${existing}.old" "${existing}" || log_error "TFLint: could not restore ${existing} from ${existing}.old" ;;
            removed) ln -s "${restore_target}" "${existing}" || log_error "TFLint: could not restore symlink ${existing} -> ${restore_target}" ;;
        esac
        return 1
    fi
    log_info "TFLint ${ver} installed"
}

_tflint-install-mac() {
    local ver
    ver="$(curl -fsS https://api.github.com/repos/terraform-linters/tflint/releases/latest \
        | grep '"tag_name":' | sed -E 's/.+"v([^"]+)".+/\1/')"
    [[ -z "${ver}" ]] && { log_error "Could not determine TFLint version"; return 1; }

    command -v brew &>/dev/null || { _iac_brew_missing; return 1; }
    if command -v tflint &>/dev/null; then
        brew upgrade tflint
    else
        brew install tflint
    fi
}

install-tflint() {
    case "${WORKBENCH_OS}" in
        Linux) _tflint-install-linux ;;
        Mac)   _tflint-install-mac ;;
        *)     log_error "Unsupported OS for tflint"; return 1 ;;
    esac
}

installed-tflint() {
    command -v tflint &>/dev/null
}
