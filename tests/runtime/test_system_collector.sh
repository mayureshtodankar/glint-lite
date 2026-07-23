#!/bin/sh
# P4 System collector lifecycle — validate + state engine

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
GLINT_ROOT="$ROOT/runtime"
GLINT_DATA=$(mktemp -d "$ROOT/.tmp-glint-system-p4.XXXXXX")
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
. "$ROOT/runtime/lib/system.sh"

_payload='testhost|Test OS 1.0|6.1.0|x86_64|3600|0.10 0.05 0.01'
system_validate "$_payload"
assert_eq 'system success status' 'SUCCESS' "$(glint_state_get SYSTEM STATUS)"
assert_eq 'system success reason' 'success' "$(glint_state_get SYSTEM REASON)"
assert_eq 'system data stored' "$_payload" "$(glint_state_get SYSTEM DATA)"

system_validate ''
assert_eq 'system empty status' 'UNAVAILABLE' "$(glint_state_get SYSTEM STATUS)"
assert_eq 'system empty reason' 'empty_discovery' "$(glint_state_get SYSTEM REASON)"

_payload_warn='testhost|Test OS|unknown|x86_64|0|0 0 0'
system_validate "$_payload_warn"
assert_eq 'system partial status' 'WARNING' "$(glint_state_get SYSTEM STATUS)"
assert_eq 'system partial reason' 'partial_data' "$(glint_state_get SYSTEM REASON)"

GLINT_SYSTEM="$_payload"
collect_system
assert_eq 'collect_system state' 'SUCCESS' "$(glint_state_get SYSTEM STATUS)"

_json=$(get_system_json)
if printf '%s' "$_json" | grep -Fq '"hostname":"testhost"'; then
    printf 'PASS system json hostname\n'
else
    printf 'FAIL system json hostname\n' >&2
    _fail=$((_fail + 1))
fi

rm -rf "$GLINT_DATA"
exit "$_fail"
