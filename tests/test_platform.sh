#!/bin/sh
# Platform abstraction regression tests

set -e

TEST_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
ROOT=$(CDPATH= cd -- "$TEST_DIR/.." && pwd)
GLINT_ROOT="$ROOT/runtime"
_test_data=$(mktemp -d "${TMPDIR:-/tmp}/glint-platform-data.XXXXXX")
GLINT_DATA="$_test_data"
GLINT_CACHE="${GLINT_DATA}/cache"
export GLINT_ROOT GLINT_DATA GLINT_CACHE
mkdir -p "$GLINT_CACHE"

# shellcheck disable=SC1091
. "$ROOT/runtime/lib/common.sh"
glint_init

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

assert_nonempty() {
    _label=$1
    _got=$2
    if [ -z "$_got" ]; then
        printf 'FAIL %s: expected non-empty value\n' "$_label" >&2
        _fail=$((_fail + 1))
    else
        printf 'PASS %s\n' "$_label"
    fi
}

assert_eq "glint_root" "$GLINT_ROOT" "$(glint_root)"
assert_nonempty "init_detect" "$(init_detect)"
assert_nonempty "platform_pkg_manager" "$(platform_pkg_manager)"
assert_nonempty "cache_key_path svc_detected" "$(cache_key_path svc_detected)"

_sig_desc=$(cache_registry_describe svc_detected)
case "$_sig_desc" in
    svc_detected*|*lib/services.sh*) printf 'PASS cache registry svc_detected\n' ;;
    *)
        printf 'FAIL cache registry svc_detected: %s\n' "$_sig_desc" >&2
        _fail=$((_fail + 1))
        ;;
esac

case "$(webserver_service)" in
    lighttpd|nginx|apache|apache2|httpd|"") printf 'PASS webserver_service value\n' ;;
    *)
        printf 'FAIL webserver_service unexpected: %s\n' "$(webserver_service)" >&2
        _fail=$((_fail + 1))
        ;;
esac

rm -rf "$_test_data" 2>/dev/null || true
exit "$_fail"
