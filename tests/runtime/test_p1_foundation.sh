#!/bin/sh
# P1.2–P1.6 Runtime foundation — context, capabilities, state, logging

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
GLINT_ROOT="$ROOT/runtime"
GLINT_DATA=$(mktemp -d "$ROOT/.tmp-glint-p1.XXXXXX")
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

# shellcheck disable=SC1091
. "$ROOT/runtime/lib/common.sh"
glint_init

# P1.2 Context
assert_eq 'GLINT_CONTEXT_READY' '1' "${GLINT_CONTEXT_READY:-0}"
assert_eq 'GLINT_RUNTIME_ROOT' "$GLINT_ROOT" "${GLINT_RUNTIME_ROOT:-}"
assert_eq 'GLINT_RUNTIME_CACHE' "$GLINT_CACHE" "${GLINT_RUNTIME_CACHE:-}"
[ -n "${GLINT_PLATFORM:-}" ] && printf 'PASS GLINT_PLATFORM set\n' || { printf 'FAIL GLINT_PLATFORM\n' >&2; _fail=$((_fail + 1)); }
[ -n "${GLINT_ARCH:-}" ] && printf 'PASS GLINT_ARCH set\n' || { printf 'FAIL GLINT_ARCH\n' >&2; _fail=$((_fail + 1)); }
[ -n "${GLINT_INIT:-}" ] && printf 'PASS GLINT_INIT set\n' || { printf 'FAIL GLINT_INIT\n' >&2; _fail=$((_fail + 1)); }
assert_eq 'context get root' "$GLINT_ROOT" "$(glint_context_get root)"

# P1.3 Capabilities
assert_eq 'GLINT_CAP_ENGINE_READY' '1' "${GLINT_CAP_ENGINE_READY:-0}"
if glint_cap_has UNAME; then
    printf 'PASS glint_cap_has UNAME\n'
else
    printf 'WARN glint_cap_has UNAME (optional in env)\n'
fi
if glint_cap_has PROC; then
    printf 'PASS glint_cap_has PROC\n'
else
    printf 'WARN glint_cap_has PROC (no /proc in env)\n'
fi

# P1.5 State engine
assert_eq 'GLINT_STATE_READY' '1' "${GLINT_STATE_READY:-0}"
assert_eq 'CPU default status' 'NOT_IMPLEMENTED' "$(glint_state_get CPU STATUS)"
glint_state_set CPU STATUS SUCCESS
glint_state_set CPU REASON success
glint_state_set CPU MESSAGE 'test'
glint_state_set CPU BACKEND proc
glint_state_set CPU CACHE none
glint_state_set CPU DURATION_MS 12
glint_state_set CPU DATA 'model|4|10|0|0|0|0'
assert_eq 'CPU status set' 'SUCCESS' "$(glint_state_get CPU STATUS)"
assert_eq 'CPU data set' 'model|4|10|0|0|0|0' "$(glint_state_get CPU DATA)"

# P1.6 Logging
assert_eq 'GLINT_LOGGER_READY' '1' "${GLINT_LOGGER_READY:-0}"
_log_file="${GLINT_DATA}/glint.log"
glint_log_info runtime test cpu proc none SUCCESS success 0 'foundation test'
if [ -f "$_log_file" ] && grep -Fq 'foundation test' "$_log_file" 2>/dev/null; then
    printf 'PASS structured log written\n'
else
    printf 'FAIL structured log not found\n' >&2
    _fail=$((_fail + 1))
fi

rm -rf "$GLINT_DATA"
exit "$_fail"
