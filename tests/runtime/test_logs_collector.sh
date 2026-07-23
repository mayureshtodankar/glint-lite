#!/bin/sh
# P4 Logs collector lifecycle — validate + state engine

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
GLINT_ROOT="$ROOT/runtime"
GLINT_DATA=$(mktemp -d "$ROOT/.tmp-glint-logs-p4.XXXXXX")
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
. "$ROOT/runtime/lib/logs.sh"

_payload='RUNTIME|2026-01-01 12:00:00|System boot detected
INFO|2026-01-01 12:00:01|Dashboard ready'
logs_validate "$_payload"
assert_eq 'logs success status' 'SUCCESS' "$(glint_state_get LOGS STATUS)"
assert_eq 'logs success reason' 'success' "$(glint_state_get LOGS REASON)"

logs_validate ''
assert_eq 'logs empty status' 'UNAVAILABLE' "$(glint_state_get LOGS STATUS)"
assert_eq 'logs empty reason' 'empty_discovery' "$(glint_state_get LOGS REASON)"

printf '[2026-01-01 12:00:00] RUNTIME: System boot detected\n' > "${GLINT_DATA}/glint.log"
printf '[2026-01-01 12:00:01] INFO: Dashboard ready\n' >> "${GLINT_DATA}/glint.log"
GLINT_ACTIVITY_ROWS=""
collect_logs
assert_eq 'collect_logs state' 'SUCCESS' "$(glint_state_get LOGS STATUS)"

_json=$(get_activity_json)
if printf '%s' "$_json" | grep -Fq '"type":"RUNTIME"'; then
    printf 'PASS logs json runtime\n'
else
    printf 'FAIL logs json runtime\n' >&2
    _fail=$((_fail + 1))
fi

rm -rf "$GLINT_DATA"
exit "$_fail"
