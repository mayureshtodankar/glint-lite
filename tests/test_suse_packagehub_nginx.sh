#!/bin/sh
# Regression: SUSE Package Hub detection and Nginx/fcgiwrap messaging.

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
INSTALLER_DIR="$ROOT/installer"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/glint-suse-pkg.XXXXXX")
trap 'rm -rf "$TMP"' EXIT

info() { printf 'INFO %s\n' "$*"; }
success() { :; }
success_kv() { printf 'KV %s=%s\n' "$1" "$2"; }
warn() { printf 'WARN %s\n' "$*"; }
error() { printf 'ERROR %s\n' "$*" >&2; }
log_msg() { :; }
inst_is_dry_run() { return 1; }
display_webserver_name() {
    case "$1" in
        lighttpd) printf 'Lighttpd' ;;
        nginx) printf 'Nginx' ;;
        apache) printf 'Apache' ;;
        *) printf '%s' "$1" ;;
    esac
}

PKG_MANAGER=zypper
OS_ID=sles
SELECTED_WS=nginx
ASSUME_YES=1
export PKG_MANAGER OS_ID SELECTED_WS ASSUME_YES INSTALLER_DIR

# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/system/packages.sh"

_fail=0
ZYPPER_MODE=empty
SUSECONNECT_MODE=none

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

# Override after sourcing so detection uses fixtures (not host tools).
zypper() {
    case "$ZYPPER_MODE" in
        hub)
            printf '4 | SUSE_Package_Hub_16_0_aarch64 | Package Hub | Yes | Yes\n'
            ;;
        empty|*)
            ;;
    esac
    return 0
}

SUSEConnect() {
    case "$SUSECONNECT_MODE" in
        available)
            cat <<'EOF'
AVAILABLE EXTENSIONS AND MODULES

  SUSE Package Hub 16.0 aarch64
  Activate with: SUSEConnect -p PackageHub/16.0/aarch64

EOF
            ;;
        status_registered)
            cat <<'EOF'
SUSE Package Hub
Registered
EOF
            ;;
        status_not)
            cat <<'EOF'
SUSE Linux Enterprise Server 16.0
Registered

SUSE Package Hub
Not Registered
EOF
            ;;
        *)
            return 1
            ;;
    esac
}

# Force command -v to succeed for SUSEConnect by keeping the function.
# packages.sh uses `command -v SUSEConnect` then invokes it.

ZYPPER_MODE=empty
SUSECONNECT_MODE=available
assert_false 'list-extensions Activate-with is not configured' \
    pkg_suse_packagehub_configured

ZYPPER_MODE=empty
SUSECONNECT_MODE=status_not
assert_false 'status-text Not Registered is not configured' \
    pkg_suse_packagehub_configured

ZYPPER_MODE=empty
SUSECONNECT_MODE=status_registered
assert_true 'status-text Registered counts as configured' \
    pkg_suse_packagehub_configured

ZYPPER_MODE=hub
SUSECONNECT_MODE=none
assert_true 'zypper PackageHub repo counts as configured' \
    pkg_suse_packagehub_configured

# --- Nginx fallback under --yes
ASSUME_YES=1
assert_true 'nginx fallback switches to lighttpd' offer_nginx_dependency_fallback
assert_eq 'fallback selected lighttpd' 'lighttpd' "$SELECTED_WS"

# --- fcgiwrap messaging on SUSE 16
pkg_suse_machine_arch() { printf 'aarch64'; }
pkg_suse_major_version() { printf '16'; }
pkg_suse_connect_arch() { printf 'aarch64'; }
pkg_is_sles() { return 0; }
pkg_is_suse() { return 0; }
pkg_zypper_package_available() {
    case "$1" in
        nginx) return 0 ;;
        fcgiwrap) return 1 ;;
        *) return 1 ;;
    esac
}
pkg_suse_packagehub_configured() { return 0; }

_rc=0
_out=$(pkg_verify_zypper_packages_available nginx fcgiwrap 2>&1) || _rc=$?
assert_eq 'verify fails when fcgiwrap missing' '1' "$_rc"
case "$_out" in
    *'not published for SUSE 16'*)
        printf 'PASS fcgiwrap SUSE 16 message\n'
        ;;
    *)
        printf 'FAIL expected SUSE 16 fcgiwrap message, got:\n%s\n' "$_out" >&2
        _fail=$((_fail + 1))
        ;;
esac
case "$_out" in
    *'Enable SUSE Package Hub: SUSEConnect -p PackageHub/16.0'*)
        printf 'FAIL should not recommend PackageHub as the primary fix for fcgiwrap on 16\n' >&2
        _fail=$((_fail + 1))
        ;;
    *)
        printf 'PASS no misleading PackageHub primary hint for fcgiwrap\n'
        ;;
esac

if [ "$_fail" -ne 0 ]; then
    exit 1
fi
printf 'OK test_suse_packagehub_nginx.sh\n'
exit 0
