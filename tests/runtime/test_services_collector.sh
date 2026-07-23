#!/bin/sh
# P4 Services collector lifecycle — validate + state engine

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
GLINT_ROOT="$ROOT/runtime"
GLINT_DATA=$(mktemp -d "$ROOT/.tmp-glint-services-p4.XXXXXX")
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

_payload='nginx|running
ssh|running
apache2|stopped'
services_validate "$_payload"
assert_eq 'services success status' 'SUCCESS' "$(glint_state_get SERVICES STATUS)"
assert_eq 'services success reason' 'success' "$(glint_state_get SERVICES REASON)"

AUTO_DETECT_SERVICES=1
export AUTO_DETECT_SERVICES
MONITOR_SERVICES=""
export MONITOR_SERVICES
GLINT_SVC_DISCOVERED_COUNT=0
GLINT_INIT_SYSTEM=systemd
export GLINT_INIT_SYSTEM
services_validate ''
assert_eq 'services empty status' 'UNAVAILABLE' "$(glint_state_get SERVICES STATUS)"
assert_eq 'services empty reason' 'empty_discovery' "$(glint_state_get SERVICES REASON)"

GLINT_SERVICE_DATA="$_payload"
GLINT_SVC_DISCOVERED_COUNT=3
_services_collect_finalize
assert_eq 'collect finalize state' 'SUCCESS' "$(glint_state_get SERVICES STATUS)"
assert_eq 'services collected flag' '1' "${GLINT_SERVICES_COLLECTED:-0}"

_json=$(get_services_json)
if printf '%s' "$_json" | grep -Fq '"name":"nginx"'; then
    printf 'PASS services json nginx\n'
else
    printf 'FAIL services json nginx\n' >&2
    _fail=$((_fail + 1))
fi

rm -rf "$GLINT_DATA"
exit "$_fail"
