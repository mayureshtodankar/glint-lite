#!/bin/sh
# Health engine regression tests

set -e

TEST_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
ROOT=$(CDPATH= cd -- "$TEST_DIR/.." && pwd)

GLINT_ROOT="$ROOT/runtime"
GLINT_CACHE=$(mktemp -d "${TMPDIR:-/tmp}/glint-health-test.XXXXXX")
export GLINT_ROOT GLINT_CACHE
mkdir -p "$GLINT_CACHE"

# shellcheck disable=SC1091
. "$ROOT/runtime/lib/common.sh"
glint_init
# shellcheck disable=SC1091
. "$ROOT/runtime/lib/services.sh"
# shellcheck disable=SC1091
. "$ROOT/runtime/lib/health.sh"

_fail=0

assert_eq() {
    _label=$1
    _want=$2
    _got=$3
    if [ "$_want" != "$_got" ]; then
        printf 'FAIL %s: want %s got %s\n' "$_label" "$_want" "$_got" >&2
        _fail=$((_fail + 1))
    else
        printf 'PASS %s\n' "$_label"
    fi
}

# Unknown IP with known interface must not be offline
GLINT_NET_SUMMARY='host|enp2s0|Unknown|172.16.56.2|172.16.56.2|aa:bb|1000 Mbps|Connected|'
GLINT_NET_IFACES='enp2s0|1|2|172.16.56.131'
assert_eq "unknown ip not offline" "warning" "$(_health_level_from_network)"
assert_eq "unknown ip detail" "enp2s0 (no IP)" "$(_network_health_detail)"

# No summary and no interfaces is offline
GLINT_NET_SUMMARY=""
GLINT_NET_IFACES=""
assert_eq "no link offline" "offline" "$(_health_level_from_network)"

# Summary with interfaces but unknown primary is unavailable
GLINT_NET_SUMMARY='host|Unknown|Unknown|Unknown|Unknown|Unknown|Unknown|Unknown|'
GLINT_NET_IFACES='enp2s0|1|2|-'
assert_eq "interfaces without primary unavailable" "unavailable" "$(_health_level_from_network)"
assert_eq "interfaces without primary detail" "Unavailable" "$(_network_health_detail)"

# Empty storage without state sync classifies via diagnostics (environment-specific).
# Test explicit permission_denied state mapping instead.
glint_state_set STORAGE STATUS PERMISSION_DENIED
glint_state_set STORAGE REASON proc_permission_denied
glint_state_set STORAGE MESSAGE 'Cannot read /proc/mounts'
GLINT_STORAGE_FS=""
GLINT_DISK_MAX=""
GLINT_HEALTH_STATE_SYNCED=1
_compute_health_levels
assert_eq "empty storage permission_denied" "permission_denied" "${GLINT_HEALTH_DISK_LEVEL:-}"
assert_eq "empty storage value" "-1" "${GLINT_HEALTH_DISK_VAL:-}"

# Empty service data with monitoring enabled is unavailable
AUTO_DETECT_SERVICES=1
export AUTO_DETECT_SERVICES
MONITOR_SERVICES=""
export MONITOR_SERVICES
GLINT_SERVICE_DATA=""
assert_eq "empty services unavailable" "unavailable" "$(_health_level_from_monitored_services)"

rm -rf "$GLINT_CACHE"
exit "$_fail"
