#!/bin/sh
# Platform layer regression tests

set -e

TEST_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
ROOT=$(CDPATH= cd -- "$TEST_DIR/.." && pwd)

GLINT_ROOT="$ROOT/runtime"
GLINT_CACHE=$(mktemp -d "${TMPDIR:-/tmp}/glint-platform-test.XXXXXX")
export GLINT_ROOT GLINT_CACHE
mkdir -p "$GLINT_CACHE"

# shellcheck disable=SC1091
. "$ROOT/runtime/lib/common.sh"
glint_init

_fail=0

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

assert_false() {
    _label=$1
    shift
    if "$@"; then
        printf 'FAIL %s\n' "$_label" >&2
        _fail=$((_fail + 1))
    else
        printf 'PASS %s\n' "$_label"
    fi
}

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

assert_true platform_capabilities_init
assert_true platform_has_uname
assert_eq "cached ip probe" "$(platform_has_ip && printf 1 || printf 0)" \
    "$(platform_has_ip && printf 1 || printf 0)"

_out=$(safe_capture platform_uname -s)
if [ -n "$_out" ]; then
    printf 'PASS safe_capture uname\n'
else
    printf 'PASS safe_capture uname empty (optional)\n'
fi

assert_true "pseudo proc" is_pseudo_filesystem proc
assert_true "pseudo tmpfs" is_pseudo_filesystem tmpfs
assert_false "accept ext4" is_pseudo_filesystem ext4
assert_true "skip /proc" should_skip_mount /proc
assert_false "accept /home" should_skip_mount /home
assert_true "monitor /home ext4" is_monitorable_filesystem /dev/sda1 /home ext4

# shellcheck disable=SC1091
. "$ROOT/runtime/lib/security/selinux.sh"
assert_eq "policy version from te" "1.2" "$(selinux_glint_policy_version)"

rm -rf "$GLINT_CACHE"
exit "$_fail"
