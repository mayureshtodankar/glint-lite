#!/bin/sh
# Runtime Security Status unit + consistency tests

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
GLINT_ROOT="$ROOT/runtime"
GLINT_DATA=$(mktemp -d "${TMPDIR:-/tmp}/glint-sec-test.XXXXXX")
GLINT_CACHE="${GLINT_DATA}/cache"
export GLINT_ROOT GLINT_DATA GLINT_CACHE
mkdir -p "$GLINT_CACHE"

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

assert_contains() {
    _label=$1
    _needle=$2
    _hay=$3
    case "$_hay" in
        *"$_needle"*) printf 'PASS %s\n' "$_label" ;;
        *)
            printf 'FAIL %s: missing [%s] in output\n' "$_label" "$_needle" >&2
            _fail=$((_fail + 1))
            ;;
    esac
}

_reset_security() {
    GLINT_SECURITY_READY=
    GLINT_HAS_SELINUX=0
    GLINT_CAP_SELINUX=0
    GLINT_CAP_APPARMOR=0
    GLINT_HAS_GETENFORCE=0
    unset GLINT_CAP_GETENFORCE_BIN GLINT_HAS_GETENFORCE_BIN 2>/dev/null || true
}

_mock_root=$(mktemp -d "${TMPDIR:-/tmp}/glint-sec-mock.XXXXXX")
export GLINT_SECURITY_TEST_ROOT="$_mock_root"

# shellcheck disable=SC1091
. "$GLINT_ROOT/lib/common.sh"
glint_init

printf '== classification via mocked sysfs ==\n'

# SELinux Enforcing
_reset_security
rm -rf "$_mock_root"/*
mkdir -p "$_mock_root/sys/fs/selinux" "$_mock_root/etc/selinux"
printf '1\n' > "$_mock_root/sys/fs/selinux/enforce"
printf 'SELINUXTYPE=targeted\n' > "$_mock_root/etc/selinux/config"
runtime_security_probe
assert_eq 'selinux enforcing label' 'SELinux Enforcing' "$(runtime_security_status)"
assert_eq 'selinux enforcing name' 'SELinux' "$(runtime_security_field name)"
assert_eq 'selinux enforcing mode' 'Enforcing' "$(runtime_security_field mode)"
assert_eq 'selinux enforcing state name' 'SELinux' "$(glint_state_get SECURITY NAME)"
assert_eq 'selinux enforcing state status' 'Enforcing' "$(glint_state_get SECURITY STATUS)"
assert_eq 'selinux policy targeted' 'targeted' "$(runtime_security_field policy)"

# SELinux Permissive
_reset_security
printf '0\n' > "$_mock_root/sys/fs/selinux/enforce"
runtime_security_probe
assert_eq 'selinux permissive label' 'SELinux Permissive' "$(runtime_security_status)"
assert_eq 'selinux permissive reason' 'selinux_permissive' "$(runtime_security_field reason)"

# SELinux Disabled (config, no fs)
_reset_security
rm -rf "$_mock_root/sys"
mkdir -p "$_mock_root/etc/selinux"
printf 'SELINUXTYPE=minimum\n' > "$_mock_root/etc/selinux/config"
runtime_security_probe
assert_eq 'selinux disabled label' 'SELinux Disabled' "$(runtime_security_status)"
assert_eq 'selinux disabled status' 'Disabled' "$(runtime_security_field status)"

# SELinux Not Installed / None (empty mock root)
_reset_security
rm -rf "$_mock_root"/*
mkdir -p "$_mock_root"
runtime_security_probe
assert_eq 'no framework label' 'None' "$(runtime_security_status)"
assert_eq 'no framework name' 'None' "$(runtime_security_field name)"

# AppArmor Enabled
_reset_security
rm -rf "$_mock_root"/*
mkdir -p "$_mock_root/sys/kernel/security/apparmor" \
    "$_mock_root/sys/module/apparmor/parameters"
printf 'Y\n' > "$_mock_root/sys/module/apparmor/parameters/enabled"
: > "$_mock_root/sys/kernel/security/apparmor/profiles"
runtime_security_probe
assert_eq 'apparmor enabled label' 'AppArmor Enabled' "$(runtime_security_status)"
assert_eq 'apparmor profiles' 'Loaded' "$(runtime_security_field policy)"

# AppArmor Disabled
_reset_security
printf 'N\n' > "$_mock_root/sys/module/apparmor/parameters/enabled"
runtime_security_probe
assert_eq 'apparmor disabled label' 'AppArmor Disabled' "$(runtime_security_status)"

# Permission Denied (enforce exists, not readable)
_reset_security
rm -rf "$_mock_root"/*
mkdir -p "$_mock_root/sys/fs/selinux"
printf '1\n' > "$_mock_root/sys/fs/selinux/enforce"
chmod 000 "$_mock_root/sys/fs/selinux/enforce" 2>/dev/null || true
if [ ! -r "$_mock_root/sys/fs/selinux/enforce" ]; then
    runtime_security_probe
    assert_eq 'selinux permission denied' 'Permission Denied' "$(runtime_security_field status)"
    assert_contains 'denied not collapsed to unknown reason' 'denied' "$(runtime_security_field reason)"
else
    printf 'SKIP permission-denied mock (chmod ineffective)\n'
fi
chmod 644 "$_mock_root/sys/fs/selinux/enforce" 2>/dev/null || true

# Unknown (unexpected enforce value)
_reset_security
rm -rf "$_mock_root"/*
mkdir -p "$_mock_root/sys/fs/selinux"
printf '9\n' > "$_mock_root/sys/fs/selinux/enforce"
runtime_security_probe
assert_eq 'selinux unknown unexpected' 'Unknown' "$(runtime_security_field status)"
assert_eq 'unknown reason code' 'selinux_enforce_unexpected' "$(runtime_security_field reason)"

printf '== About / Diagnostics / state consistency ==\n'
unset GLINT_SECURITY_TEST_ROOT
_reset_security
# Re-init security against real host after mock tests
GLINT_SECURITY_READY=
runtime_security_init
_sec_label=$(runtime_security_status)
_state_msg=$(glint_state_get SECURITY MESSAGE)

assert_eq 'state message matches label' "$_sec_label" "$_state_msg"

# shellcheck disable=SC1091
. "$GLINT_ROOT/lib/collectors/system/load.sh"
_about=$(render_ui_about_page 2>/dev/null)
assert_contains 'about uses security name' "$(runtime_security_field name)" "$_about"
assert_contains 'about uses security status' "$(runtime_security_field status)" "$_about"
assert_contains 'about has Framework metric' '<dt>Framework</dt>' "$_about"
assert_contains 'about has Status metric' '<dt>Status</dt>' "$_about"

_diag=$(render_ui_diagnostics_page 0 2>/dev/null)
assert_contains 'diagnostics security section' 'id="diag-security"' "$_diag"
assert_contains 'diagnostics framework field' '<dt>Framework</dt>' "$_diag"
assert_contains 'diagnostics matches label framework' "$(runtime_security_field name)" "$_diag"

printf '== doctor consumes same API ==\n'
# shellcheck disable=SC1091
. "$GLINT_ROOT/lib/maintenance/load.sh"
_doctor=$(glint_doctor_check_security 2>/dev/null || true)
assert_contains 'doctor shows framework label' "$_sec_label" "$_doctor"

# Cleanup
rm -rf "$GLINT_DATA" "$_mock_root"

if [ "$_fail" -ne 0 ]; then
    printf 'FAILED %s assertions\n' "$_fail" >&2
    exit 1
fi
printf 'All runtime security tests passed\n'
exit 0
