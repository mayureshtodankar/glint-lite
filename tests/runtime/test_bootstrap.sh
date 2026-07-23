#!/bin/sh
# P1.1 Runtime bootstrap — lifecycle, idempotency, boot trace

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
GLINT_ROOT="$ROOT/runtime"
GLINT_CACHE=$(mktemp -d "${TMPDIR:-/tmp}/glint-bootstrap-test.XXXXXX")
export GLINT_ROOT GLINT_CACHE
mkdir -p "$GLINT_CACHE"

_fail=0

assert_type() {
    _name=$1
    if type "$_name" >/dev/null 2>&1; then
        printf 'PASS type %s\n' "$_name"
    else
        printf 'FAIL missing symbol: %s\n' "$_name" >&2
        _fail=$((_fail + 1))
    fi
}

assert_eq() {
    _label=$1
    _want=$2
    _got=$3
    if [ "$_want" = "$_got" ]; then
        printf 'PASS %s\n' "$_label"
    else
        printf 'FAIL %s: want %s got %s\n' "$_label" "$_want" "$_got" >&2
        _fail=$((_fail + 1))
    fi
}

# shellcheck disable=SC1091
. "$ROOT/runtime/lib/common.sh"

assert_type glint_init
assert_type glint_runtime_bootstrap
assert_type glint_cache_init
assert_type cache_init

glint_init

assert_type cache_key_path
assert_type init_detect
assert_type platform_os_id
assert_type platform_pkg_manager
assert_type cache_read
assert_type cache_write
assert_type cache_valid
assert_type detect_init_system
assert_type platform_has_ip
assert_type platform_df
assert_type platform_network_use_ip
assert_type safe_read
assert_type safe_capture
assert_type is_pseudo_filesystem
assert_type is_monitorable_filesystem
assert_type glint_debug

assert_eq 'GLINT_INITIALIZED' '1' "${GLINT_INITIALIZED:-0}"
assert_eq 'GLINT_RUNTIME_BOOTSTRAPPED' '1' "${GLINT_RUNTIME_BOOTSTRAPPED:-0}"
assert_eq 'GLINT_PLATFORM_LOADED' '1' "${GLINT_PLATFORM_LOADED:-0}"
assert_eq 'GLINT_CAPABILITIES_READY' '1' "${GLINT_CAPABILITIES_READY:-0}"
assert_eq 'GLINT_CACHE_INITIALIZED' '1' "${GLINT_CACHE_INITIALIZED:-0}"
assert_eq 'GLINT_CONTEXT_READY' '1' "${GLINT_CONTEXT_READY:-0}"
assert_eq 'GLINT_STATE_READY' '1' "${GLINT_STATE_READY:-0}"
assert_eq 'GLINT_LOGGER_READY' '1' "${GLINT_LOGGER_READY:-0}"
assert_eq 'GLINT_CAP_ENGINE_READY' '1' "${GLINT_CAP_ENGINE_READY:-0}"

# Idempotent second call — no duplicate platform/capability probe side effects
_hits_before=${GLINT_CACHE_HITS:-0}
glint_init
glint_runtime_bootstrap
assert_eq 'idempotent glint_init' '1' "${GLINT_INITIALIZED:-0}"

# Boot trace sequence
_trace=$(mktemp "${TMPDIR:-/tmp}/glint-boot-trace.XXXXXX")
(
    GLINT_TRACE=1
    export GLINT_TRACE
    unset GLINT_INITIALIZED GLINT_RUNTIME_BOOTSTRAPPED GLINT_PLATFORM_LOADED
    unset GLINT_CAPABILITIES_READY GLINT_CACHE_INITIALIZED
    # shellcheck disable=SC1091
    . "$ROOT/runtime/lib/common.sh"
    glint_init
) 2>"$_trace"

for _line in \
    '[BOOT] glint_init()' \
    '[BOOT] runtime bootstrap' \
    '[BOOT] platform' \
    '[BOOT] context' \
    '[BOOT] capabilities' \
    '[BOOT] cache' \
    '[BOOT] state' \
    '[BOOT] logger' \
    '[BOOT] security' \
    '[BOOT] done'
do
    if grep -Fq "$_line" "$_trace" 2>/dev/null; then
        printf 'PASS boot trace contains %s\n' "$_line"
    else
        printf 'FAIL boot trace missing %s\n' "$_line" >&2
        _fail=$((_fail + 1))
    fi
done

_boot_count=$(grep -c '^\[BOOT\] runtime bootstrap$' "$_trace" 2>/dev/null || printf '0')
if [ "$_boot_count" -eq 1 ] 2>/dev/null; then
    printf 'PASS single runtime bootstrap trace\n'
else
    printf 'FAIL runtime bootstrap traced %s times (want 1)\n' "$_boot_count" >&2
    _fail=$((_fail + 1))
fi

rm -f "$_trace"
rm -rf "$GLINT_CACHE"
exit "$_fail"
