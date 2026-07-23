#!/bin/sh
# Network ip(8) usability probe — fall back to sysfs when ip is unusable

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
GLINT_ROOT="$ROOT/runtime"
GLINT_DATA=$(mktemp -d "$ROOT/.tmp-glint-net-ip-probe.XXXXXX")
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

# shellcheck disable=SC1091
. "$ROOT/runtime/lib/common.sh"
glint_init

# Force a failed probe: pretend ip exists but the binary is unusable.
GLINT_CAPABILITIES_READY=1
GLINT_HAS_IP=1
GLINT_HAS_IP_BIN=/bin/false
GLINT_HAS_SELINUX=0
unset GLINT_NETWORK_IP_USABLE
unset GLINT_FORCE_NETWORK_IP

assert_false 'ip probe fails for unusable binary' platform_network_use_ip
assert_eq 'ip marked unusable' '0' "${GLINT_NETWORK_IP_USABLE:-}"
assert_true 'sysfs fallback enabled when ip unusable' platform_sysfs_fallback_ok

# Force override still honors presence of ip.
unset GLINT_NETWORK_IP_USABLE
GLINT_FORCE_NETWORK_IP=1
assert_true 'GLINT_FORCE_NETWORK_IP uses has_ip' platform_network_use_ip

# Cached usable=0 sticks without re-probe.
GLINT_FORCE_NETWORK_IP=0
GLINT_NETWORK_IP_USABLE=0
assert_false 'cached unusable sticks' platform_network_use_ip

# Cached usable=1 sticks without re-probe.
GLINT_NETWORK_IP_USABLE=1
assert_true 'cached usable sticks' platform_network_use_ip

rm -rf "$GLINT_DATA"
exit "$_fail"
