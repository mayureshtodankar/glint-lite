#!/bin/sh
# P4 Memory collector lifecycle — validate + state engine

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
GLINT_ROOT="$ROOT/runtime"
GLINT_DATA=$(mktemp -d "$ROOT/.tmp-glint-memory-p4.XXXXXX")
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
. "$ROOT/runtime/lib/memory.sh"

_payload='8589934592|4294967296|4294967296|50|0|0|0|-1|-1|-1|-1'
memory_validate "$_payload"
assert_eq 'memory success status' 'SUCCESS' "$(glint_state_get MEMORY STATUS)"
assert_eq 'memory success reason' 'success' "$(glint_state_get MEMORY REASON)"
assert_eq 'memory data stored' "$_payload" "$(glint_state_get MEMORY DATA)"

memory_validate ''
assert_eq 'memory empty status' 'UNAVAILABLE' "$(glint_state_get MEMORY STATUS)"
assert_eq 'memory empty reason' 'empty_discovery' "$(glint_state_get MEMORY REASON)"

GLINT_MEM="$_payload"
collect_memory
assert_eq 'collect_memory state' 'SUCCESS' "$(glint_state_get MEMORY STATUS)"

_json=$(get_memory_json)
if printf '%s' "$_json" | grep -Fq '"percent":50'; then
    printf 'PASS memory json percent\n'
else
    printf 'FAIL memory json percent\n' >&2
    _fail=$((_fail + 1))
fi

rm -rf "$GLINT_DATA"
exit "$_fail"
