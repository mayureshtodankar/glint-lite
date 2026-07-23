#!/bin/sh
# P2 Runtime doctor + diagnostics layer

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
GLINT_ROOT="$ROOT/runtime"
GLINT_DATA=$(mktemp -d "$ROOT/.tmp-glint-doctor.XXXXXX")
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
    if printf '%s' "$_hay" | grep -Fq "$_needle"; then
        printf 'PASS %s\n' "$_label"
    else
        printf 'FAIL %s: missing [%s]\n' "$_label" "$_needle" >&2
        _fail=$((_fail + 1))
    fi
}

# shellcheck disable=SC1091
. "$ROOT/runtime/lib/common.sh"
# shellcheck disable=SC1091
. "$ROOT/runtime/lib/diagnostics/load.sh"
glint_init

# Record store
diagnostics_record_reset CPU
diagnostics_record_set CPU STATUS SUCCESS
diagnostics_record_set CPU RESULT_COUNT 1
assert_eq 'record get status' 'SUCCESS' "$(diagnostics_record_get CPU STATUS)"
assert_eq 'record get count' '1' "$(diagnostics_record_get CPU RESULT_COUNT)"

# Probe all collectors
diagnostics_probe_all
assert_eq 'diag ready' '1' "${GLINT_DIAG_READY:-0}"

_cpu_status=$(diagnostics_record_get CPU STATUS)
if [ "$_cpu_status" = SUCCESS ] || [ "$_cpu_status" = UNAVAILABLE ]; then
    printf 'PASS CPU probe status valid (%s)\n' "$_cpu_status"
else
    printf 'FAIL CPU probe status: %s\n' "$_cpu_status" >&2
    _fail=$((_fail + 1))
fi

# State engine sync from diagnostics_record
diagnostics_record STORAGE PERMISSION_DENIED proc_permission_denied \
    'Cannot read /proc/mounts' proc+df 'PROC=1 DF=0' denied_selinux stat no 0
assert_eq 'state sync status' 'PERMISSION_DENIED' "$(glint_state_get STORAGE STATUS)"
assert_eq 'state sync reason' 'proc_permission_denied' "$(glint_state_get STORAGE REASON)"

# Render doctor output
_runtime_out=$(diagnostics_render_doctor 2>/dev/null || true)
assert_contains 'render platform' 'Platform' "$_runtime_out"
assert_contains 'render collectors' 'Collectors' "$_runtime_out"
assert_contains 'render CPU' 'CPU' "$_runtime_out"
assert_contains 'render Storage' 'Storage' "$_runtime_out"

_storage_out=$(diagnostics_render_collector_only storage 2>/dev/null || true)
assert_contains 'collector storage backend' 'Backend:' "$_storage_out"

# glintctl doctor --runtime
_ctl_out=$("$ROOT/runtime/glintctl" doctor --runtime 2>/dev/null || true)
assert_contains 'glintctl runtime' 'runtime diagnostics' "$_ctl_out"
assert_contains 'glintctl collectors' 'Collectors' "$_ctl_out"

_ctl_one=$("$ROOT/runtime/glintctl" doctor --collector cpu 2>/dev/null || true)
assert_contains 'glintctl collector cpu' 'CPU' "$_ctl_one"

rm -rf "$GLINT_DATA"
exit "$_fail"
