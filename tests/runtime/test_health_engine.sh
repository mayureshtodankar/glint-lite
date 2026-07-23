#!/bin/sh
# P3 Health engine 2.0 — level vocabulary and state-aware aggregation

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
GLINT_ROOT="$ROOT/runtime"
GLINT_DATA=$(mktemp -d "$ROOT/.tmp-glint-health-p3.XXXXXX")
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

# shellcheck disable=SC1091
. "$ROOT/runtime/lib/common.sh"
glint_init
# shellcheck disable=SC1091
. "$ROOT/runtime/lib/services.sh"
# shellcheck disable=SC1091
. "$ROOT/runtime/lib/health.sh"

# Level vocabulary
assert_eq 'worst critical wins' 'critical' \
    "$(health_worst_level ok warning permission_denied critical)"
assert_eq 'permission_denied beats unavailable' 'permission_denied' \
    "$(health_worst_level ok unavailable permission_denied)"
assert_eq 'unavailable beats unsupported' 'unavailable' \
    "$(health_worst_level ok unsupported unavailable)"
assert_eq 'state PERMISSION_DENIED' 'permission_denied' \
    "$(health_level_from_state_status PERMISSION_DENIED)"
assert_eq 'state UNSUPPORTED' 'unsupported' \
    "$(health_level_from_state_status UNSUPPORTED)"
assert_eq 'display label permission_denied' 'Permission Denied' \
    "$(health_display_label permission_denied)"
assert_eq 'api level maps ok' 'ok' "$(health_api_level ok)"

# State → health aggregation
glint_state_set STORAGE STATUS PERMISSION_DENIED
glint_state_set STORAGE REASON proc_permission_denied
glint_state_set STORAGE MESSAGE 'Cannot read /proc/mounts'
assert_eq 'detail from state' 'Cannot read /proc/mounts' \
    "$(health_detail_from_state STORAGE)"
assert_eq 'level from state domain' 'permission_denied' \
    "$(health_level_from_state STORAGE)"

GLINT_STORAGE_FS=""
GLINT_DISK_MAX=""
GLINT_CPU='model|4|10|0|0|0|0'
GLINT_MEM='8192|4096|4096|50|0|0|0|0|0|0|0'
GLINT_NET_SUMMARY=''
GLINT_NET_IFACES=''
GLINT_SERVICE_DATA=''
AUTO_DETECT_SERVICES=1
export AUTO_DETECT_SERVICES
GLINT_HEALTH_STATE_SYNCED=1
_compute_health_levels
assert_eq 'empty storage permission_denied' 'permission_denied' \
    "${GLINT_HEALTH_DISK_LEVEL:-}"
assert_eq 'storage detail propagated' 'Cannot read /proc/mounts' \
    "${GLINT_HEALTH_DISK_DETAIL:-}"
assert_eq 'overall includes permission_denied' 'permission_denied' \
    "${GLINT_HEALTH_OVERALL:-}"

GLINT_METRICS_READY=1

# Banner shows permission_denied label
GLINT_HOSTNAME=testhost
GLINT_UPTIME_SEC=3600
_banner=$(render_health_banner)
if printf '%s' "$_banner" | grep -Fq 'Permission Denied'; then
    printf 'PASS banner permission_denied label\n'
else
    printf 'FAIL banner permission_denied label\n' >&2
    _fail=$((_fail + 1))
fi
if printf '%s' "$_banner" | grep -Fq 'Cannot read /proc/mounts'; then
    printf 'PASS banner storage detail\n'
else
    printf 'FAIL banner storage detail\n' >&2
    _fail=$((_fail + 1))
fi

# JSON exposes reason and detail
_json=$(get_health_json)
if printf '%s' "$_json" | grep -Fq 'proc_permission_denied'; then
    printf 'PASS json storage reason\n'
else
    printf 'FAIL json storage reason\n' >&2
    _fail=$((_fail + 1))
fi
if printf '%s' "$_json" | grep -Fq 'permission_denied'; then
    printf 'PASS json permission_denied level\n'
else
    printf 'FAIL json permission_denied level\n' >&2
    _fail=$((_fail + 1))
fi

rm -rf "$GLINT_DATA"
exit "$_fail"
