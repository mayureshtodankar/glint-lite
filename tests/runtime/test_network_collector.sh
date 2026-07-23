#!/bin/sh
# P4 Network collector lifecycle — validate + state engine

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
GLINT_ROOT="$ROOT/runtime"
GLINT_DATA=$(mktemp -d "$ROOT/.tmp-glint-network-p4.XXXXXX")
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
. "$ROOT/runtime/lib/network.sh"

_payload_summary='host|eth0|10.0.0.2|10.0.0.1|1.1.1.1|aa:bb:cc:dd:ee:ff|1000 Mbps|Connected|'
_payload_ifaces='eth0|1024|2048|10.0.0.2'
network_validate "$_payload_summary" "$_payload_ifaces"
assert_eq 'network success status' 'SUCCESS' "$(glint_state_get NETWORK STATUS)"
assert_eq 'network success reason' 'success' "$(glint_state_get NETWORK REASON)"

network_validate "$_payload_summary" ""
assert_eq 'network partial status' 'WARNING' "$(glint_state_get NETWORK STATUS)"
assert_eq 'network partial reason' 'partial_data' "$(glint_state_get NETWORK REASON)"

network_validate "" ""
assert_eq 'network empty status' 'UNAVAILABLE' "$(glint_state_get NETWORK STATUS)"
assert_eq 'network empty reason' 'empty_discovery' "$(glint_state_get NETWORK REASON)"

GLINT_NET_SUMMARY="$_payload_summary"
GLINT_NET_IFACES="$_payload_ifaces"
GLINT_NET_READY=1
collect_network
assert_eq 'collect_network state' 'SUCCESS' "$(glint_state_get NETWORK STATUS)"

_json=$(get_network_json)
if printf '%s' "$_json" | grep -Fq '"primary_interface":"eth0"'; then
    printf 'PASS network json primary\n'
else
    printf 'FAIL network json primary\n' >&2
    _fail=$((_fail + 1))
fi

rm -rf "$GLINT_DATA"
exit "$_fail"
