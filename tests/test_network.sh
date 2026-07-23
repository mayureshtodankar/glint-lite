#!/bin/sh
# Network parser regression tests

set -e

TEST_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
ROOT=$(CDPATH= cd -- "$TEST_DIR/.." && pwd)
FIXTURES="$TEST_DIR/fixtures"

GLINT_ROOT="$ROOT/runtime"
GLINT_CACHE=$(mktemp -d "${TMPDIR:-/tmp}/glint-net-test.XXXXXX")
export GLINT_ROOT GLINT_CACHE
mkdir -p "$GLINT_CACHE"

# shellcheck disable=SC1091
. "$ROOT/runtime/lib/common.sh"
glint_init
# shellcheck disable=SC1091
. "$ROOT/runtime/lib/network.sh"

_fail=0

assert_eq() {
    _label=$1
    _want=$2
    _got=$3
    if [ "$_want" != "$_got" ]; then
        printf 'FAIL %s: want %s got %s\n' "$_label" "$_want" "$_got" >&2
        _fail=$((_fail + 1))
    else
        printf 'PASS %s\n' "$_label"
    fi
}

_gw=$(_hex_route_to_ip "0100000A")
assert_eq "gateway byte order" "10.0.0.1" "$_gw"

_route=$(awk '$2 == "00000000" && $3 != "00000000" { print $1 "|" $3; exit }' \
    "$FIXTURES/proc_net_route_sample.txt")
_iface=$(printf '%s' "$_route" | cut -d'|' -f1)
_gw_hex=$(printf '%s' "$_route" | cut -d'|' -f2)
assert_eq "default route interface" "wlan0" "$_iface"

_gw=$(_hex_route_to_ip "$_gw_hex")
assert_eq "default route gateway" "10.0.0.1" "$_gw"

_ip_map=$(awk '/inet / && $0 !~ /127\.0\.0\.1/ {
    for (i = 1; i <= NF; i++) {
        if ($i ~ /^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+\//) {
            split($i, a, "/")
            print "wlan0=" a[1]
            exit
        }
    }
}' "$FIXTURES/ip_addr_sample.txt")

_ip=$(_lookup_iface_ip "wlan0" "$_ip_map")
assert_eq "wlan0 IP from ip output" "10.253.30.12" "$_ip"

assert_eq "ignore lo" "1" "$(_net_ignore_iface lo && printf 1 || printf 0)"
assert_eq "ignore docker0" "1" "$(_net_ignore_iface docker0 && printf 1 || printf 0)"
assert_eq "accept wlan0" "1" "$(_net_preferred_iface wlan0 && printf 1 || printf 0)"
assert_eq "accept eth0" "1" "$(_net_preferred_iface eth0 && printf 1 || printf 0)"

rm -rf "$GLINT_CACHE"
exit "$_fail"
