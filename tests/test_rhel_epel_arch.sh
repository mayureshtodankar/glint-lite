#!/bin/sh
# Regression: RHEL CRB/EPEL repo IDs must use the host architecture.

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
INSTALLER_DIR="$ROOT/installer"

info() { :; }
success() { :; }
warn() { :; }
error() { printf 'ERROR %s\n' "$*" >&2; }
log_msg() { :; }
inst_is_dry_run() { return 1; }
inst_dry_run_note() { :; }

PKG_MANAGER=dnf
OS_ID=rhel
export PKG_MANAGER OS_ID INSTALLER_DIR

# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/system/packages.sh"

_fail=0

assert_eq() {
    _label=$1
    _want=$2
    _got=$3
    if [ "$_want" = "$_got" ]; then
        printf 'PASS %s\n' "$_label"
    else
        printf 'FAIL %s: want [%s] got [%s]\n' "$_label" "$_want" "$_got" >&2
        _fail=$((_fail + 1))
    fi
}

assert_true() {
    _label=$1
    shift
    if "$@"; then
        printf 'PASS %s\n' "$_label"
    else
        printf 'FAIL %s\n' "$_label" >&2
        _fail=$((_fail + 1))
    fi
}

assert_false() {
    _label=$1
    shift
    if "$@"; then
        printf 'FAIL %s\n' "$_label" >&2
        _fail=$((_fail + 1))
    else
        printf 'PASS %s\n' "$_label"
    fi
}

OS_ID=rhel
assert_true 'rhel is rhel family' pkg_is_rhel_family
assert_true 'rhel is strict rhel' pkg_is_rhel_strict

OS_ID=rocky
assert_true 'rocky is rhel family' pkg_is_rhel_family
assert_false 'rocky is not strict rhel' pkg_is_rhel_strict

OS_ID=sles
assert_false 'sles is not rhel family' pkg_is_rhel_family

OS_ID=fedora
assert_false 'fedora is not rhel family for EPEL path' pkg_is_rhel_family

OS_ID=rhel
pkg_rhel_major_version() { printf '10'; }
pkg_rhel_machine_arch() { printf 'aarch64'; }
assert_eq 'repo arch aarch64' 'aarch64' "$(pkg_rhel_repo_arch)"
assert_eq 'CRB repo id aarch64' \
    'codeready-builder-for-rhel-10-aarch64-rpms' \
    "$(pkg_rhel_crb_repo_id)"

pkg_rhel_machine_arch() { printf 'x86_64'; }
assert_eq 'CRB repo id x86_64' \
    'codeready-builder-for-rhel-10-x86_64-rpms' \
    "$(pkg_rhel_crb_repo_id)"

pkg_rhel_machine_arch() { printf 'arm64'; }
assert_eq 'repo arch normalizes arm64' 'aarch64' "$(pkg_rhel_repo_arch)"
assert_eq 'CRB repo id arm64->aarch64' \
    'codeready-builder-for-rhel-10-aarch64-rpms' \
    "$(pkg_rhel_crb_repo_id)"

# pkg_enable_repo must not call SUSE helpers on RHEL
OS_ID=rhel
SELECTED_WS=lighttpd
PKG_MANAGER=dnf
_called_suse=0
_called_rhel=0
pkg_enable_suse_webserver_repos() { _called_suse=1; return 0; }
pkg_enable_rhel_webserver_repos() { _called_rhel=1; return 0; }
pkg_is_suse() { return 1; }
pkg_is_rhel_family() { return 0; }

pkg_enable_repo || true
assert_eq 'RHEL lighttpd enables RHEL repos' '1' "$_called_rhel"
assert_eq 'RHEL lighttpd skips SUSE repos' '0' "$_called_suse"

# SUSE path unchanged
OS_ID=sles
PKG_MANAGER=zypper
_called_suse=0
_called_rhel=0
pkg_is_suse() { return 0; }
pkg_is_rhel_family() { return 1; }
pkg_enable_repo || true
assert_eq 'SUSE lighttpd enables SUSE repos' '1' "$_called_suse"
assert_eq 'SUSE lighttpd skips RHEL repos' '0' "$_called_rhel"

# Apache must not trigger EPEL enablement
SELECTED_WS=apache
OS_ID=rhel
PKG_MANAGER=dnf
_called_rhel=0
pkg_is_suse() { return 1; }
pkg_is_rhel_family() { return 0; }
pkg_enable_repo || true
assert_eq 'Apache does not enable RHEL EPEL path' '0' "$_called_rhel"

# CRB repo ID helper still works when subscription probe is stubbed
OS_ID=rhel
pkg_rhel_major_version() { printf '10'; }
pkg_rhel_machine_arch() { printf 'aarch64'; }
assert_eq 'CRB id after subscription stubs' \
    'codeready-builder-for-rhel-10-aarch64-rpms' \
    "$(pkg_rhel_crb_repo_id)"

# offer_epel_webserver_fallback defaults to apache under --yes
ASSUME_YES=1
SELECTED_WS=lighttpd
OS_ID=rhel
pkg_is_rhel_family() { return 0; }
success_kv() { :; }
warn() { :; }
info() { :; }
display_webserver_name() { printf '%s' "$1"; }
offer_epel_webserver_fallback
assert_eq 'epel fallback --yes selects apache' 'apache' "$SELECTED_WS"

ASSUME_YES=0
SELECTED_WS=lighttpd
pkg_is_rhel_family() { return 1; }
assert_false 'epel fallback skipped off rhel-family' offer_epel_webserver_fallback

if [ "$_fail" -ne 0 ]; then
    exit 1
fi
printf 'OK test_rhel_epel_arch.sh\n'
exit 0
