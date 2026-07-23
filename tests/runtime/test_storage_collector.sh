#!/bin/sh
# P4 Storage collector lifecycle — validate + state engine

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
GLINT_ROOT="$ROOT/runtime"
GLINT_DATA=$(mktemp -d "$ROOT/.tmp-glint-storage-p4.XXXXXX")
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
. "$ROOT/runtime/lib/storage.sh"

_payload='/|1024|2048|33|0'
storage_validate "$_payload"
assert_eq 'storage success status' 'SUCCESS' "$(glint_state_get STORAGE STATUS)"
assert_eq 'storage success reason' 'success' "$(glint_state_get STORAGE REASON)"
assert_eq 'storage data stored' "$_payload" "$(glint_state_get STORAGE DATA)"

storage_validate ''
_status=$(glint_state_get STORAGE STATUS)
case "$_status" in
    UNAVAILABLE|UNSUPPORTED|PERMISSION_DENIED)
        printf 'PASS storage empty status valid (%s)\n' "$_status"
        ;;
    *)
        printf 'FAIL storage empty status invalid (%s)\n' "$_status" >&2
        _fail=$((_fail + 1))
        ;;
esac

GLINT_STORAGE_FS="$_payload"
collect_storage
assert_eq 'collect_storage state' 'SUCCESS' "$(glint_state_get STORAGE STATUS)"

storage_scan_reset
GLINT_STORAGE_SCAN_TOTAL=12
GLINT_STORAGE_SCAN_FILTERED=10
GLINT_STORAGE_SCAN_USAGE_FAIL=2
GLINT_STORAGE_SCAN_ACCEPTED=0
GLINT_STORAGE_SCAN_SAMPLE_FILTER='/run:tmpfs'
_summary=$(storage_scan_summary)
if printf '%s' "$_summary" | grep -Fq 'scanned=12'; then
    printf 'PASS storage scan summary\n'
else
    printf 'FAIL storage scan summary: %s\n' "$_summary" >&2
    _fail=$((_fail + 1))
fi

_json=$(get_storage_json)
if printf '%s' "$_json" | grep -Fq '"mount":"/"'; then
    printf 'PASS storage json mount\n'
else
    printf 'FAIL storage json mount\n' >&2
    _fail=$((_fail + 1))
fi

rm -rf "$GLINT_DATA"
exit "$_fail"
