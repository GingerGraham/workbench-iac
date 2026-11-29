#!/usr/bin/env bash
# tests/check-brew-hint.sh — workbench-iac
# Plain bash, numbered OK:/FAIL: checks, no framework. When Homebrew is
# missing on macOS, the install stops and says how to get it: `wb tools
# install brew` on a host that has that tool (workbench-distro, workbench-core
# D134), a link to Homebrew everywhere else. Covers both stop sites:
# install-tenv and _tflint-install-mac.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

FAILED=0
check_no=0
ok()   { check_no=$((check_no + 1)); echo "OK:   [$check_no] $*"; }
fail() { check_no=$((check_no + 1)); echo "FAIL: [$check_no] $*"; FAILED=$((FAILED + 1)); }

LOG="$(mktemp)"
NO_BREW_PATH="$(mktemp -d)"
FAKE="$(mktemp -d)"
trap 'rm -rf "${LOG}" "${LOG}.calls" "${NO_BREW_PATH}" "${FAKE}"' EXIT
# shellcheck disable=SC2329  # stubs are called by the sourced file
log_error() { printf '%s\n' "$*" >> "${LOG}"; }
# shellcheck disable=SC2329
log_info()  { :; }
# shellcheck disable=SC2329
log_warn()  { :; }
# shellcheck disable=SC2329
get-elevation-command() { echo ""; }

export WORKBENCH_OS=Mac WORKBENCH_ARCH=arm64

# shellcheck disable=SC1091
source "${REPO_ROOT}/shell/installers.sh"

# A PATH with no brew in it, whatever the machine running this has. curl is a
# stub (no network): install-tenv only needs it present, and
# _tflint-install-mac reads a release tag from its output.
for tool in cat grep sed tr; do ln -s "$(command -v "${tool}")" "${NO_BREW_PATH}/${tool}"; done
printf '#!/bin/sh\necho "  \\"tag_name\\": \\"v0.50.0\\","\n' > "${NO_BREW_PATH}/curl"
chmod +x "${NO_BREW_PATH}/curl"

# 1-3. For each stop site: wb tools knows brew / lacks it / has no lookup.
for func in install-tenv _tflint-install-mac; do
    : > "${LOG}"
    # shellcheck disable=SC2329
    workbench_tools_lookup() { [[ "$1" == "brew" ]] && echo "distro|/x|install-brew"; }
    ( PATH="${NO_BREW_PATH}"; "${func}" ); rc=$?
    if [[ "${rc}" -ne 0 ]] && grep -q "brew is required on macOS. Install it with: wb tools install brew" "${LOG}"; then
        ok "${func}: no brew, wb tools has it: stops and names 'wb tools install brew'"
    else
        fail "${func}: no brew, wb tools has it: rc=${rc}, message: $(cat "${LOG}")"
    fi

    : > "${LOG}"
    # shellcheck disable=SC2329
    workbench_tools_lookup() { return 1; }
    ( PATH="${NO_BREW_PATH}"; "${func}" ); rc=$?
    if [[ "${rc}" -ne 0 ]] && grep -q "https://brew.sh" "${LOG}" && ! grep -q "wb tools install brew" "${LOG}"; then
        ok "${func}: no brew, wb tools lacks it: stops and links https://brew.sh"
    else
        fail "${func}: no brew, wb tools lacks it: rc=${rc}, message: $(cat "${LOG}")"
    fi

    : > "${LOG}"
    unset -f workbench_tools_lookup
    ( PATH="${NO_BREW_PATH}"; "${func}" ); rc=$?
    if [[ "${rc}" -ne 0 ]] && grep -q "https://brew.sh" "${LOG}" && ! grep -q "wb tools install brew" "${LOG}"; then
        ok "${func}: no workbench_tools_lookup at all: stops and links https://brew.sh"
    else
        fail "${func}: no lookup function: rc=${rc}, message: $(cat "${LOG}")"
    fi
done

# 4. With brew present, nothing is said and the install goes ahead.
printf '#!/bin/sh\necho "brew $*" >> "%s.calls"\n' "${LOG}" > "${FAKE}/brew"
chmod +x "${FAKE}/brew"
for func in install-tenv _tflint-install-mac; do
    : > "${LOG}"; rm -f "${LOG}.calls"
    ( PATH="${FAKE}:${NO_BREW_PATH}"; "${func}" ); rc=$?
    if [[ "${rc}" -eq 0 && ! -s "${LOG}" ]] && grep -q "^brew " "${LOG}.calls" 2>/dev/null; then
        ok "${func}: brew present: no stop message, brew is used"
    else
        fail "${func}: brew present: rc=${rc}, message: $(cat "${LOG}")"
    fi
done

echo
if [[ "${FAILED}" -eq 0 ]]; then
    echo "All ${check_no} checks passed."
    exit 0
fi
echo "${FAILED} of ${check_no} checks failed."
exit 1
