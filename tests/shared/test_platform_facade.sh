#!/bin/sh
# Platform facade regression tests (lib/platform.sh + shared layer)

set -e

TEST_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
ROOT=$(CDPATH= cd -- "$TEST_DIR/../.." && pwd)
REPO_ROOT="$ROOT"

# shellcheck disable=SC1091
. "${ROOT}/runtime/lib/platform-facade.sh"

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

assert_nonempty() {
    _label=$1
    _val=$2
    if [ -n "$_val" ]; then
        printf 'PASS %s\n' "$_label"
    else
        printf 'FAIL %s\n' "$_label" >&2
        _fail=$((_fail + 1))
    fi
}

platform_init "1.0.0-test" "$ROOT"
inst_run_full_detection

assert_eq "PLATFORM_LOADED" "1" "${PLATFORM_LOADED:-0}"
assert_eq "GLINT_SHARED_LOADED" "1" "${GLINT_SHARED_LOADED:-0}"
assert_nonempty "architecture detected" "$INST_ARCH"
assert_nonempty "OS detected" "$OS_NAME"
assert_eq "platform alias html_escape" "&lt;" "$(html_escape '<')"

_compat=$(inst_compat_label)
case "$_compat" in
    *Supported*|*Effort*|*Experimental*) printf 'PASS inst_compat_label\n' ;;
    *)
        printf 'FAIL inst_compat_label: %s\n' "$_compat" >&2
        _fail=$((_fail + 1))
        ;;
esac

inst_log_msg "facade test message"
if grep -q 'facade test message' "$INST_LOG_FILE" 2>/dev/null; then
    printf 'PASS inst_log alias\n'
else
    printf 'FAIL inst_log alias\n' >&2
    _fail=$((_fail + 1))
fi

exit "$_fail"
