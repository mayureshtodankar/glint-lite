#!/bin/sh
# Run Glint Lite shell regression tests

set -e

TEST_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
_fail=0

for _test in "$TEST_DIR"/test_*.sh "$TEST_DIR"/runtime/test_*.sh "$TEST_DIR"/shared/test_*.sh; do
    [ -f "$_test" ] || continue
    printf '\n== %s ==\n' "$(basename "$_test")"
    if sh "$_test"; then
        printf 'OK %s\n' "$(basename "$_test")"
    else
        _rc=$?
        printf 'FAILED %s (exit %s)\n' "$(basename "$_test")" "$_rc" >&2
        _fail=$((_fail + 1))
    fi
done

printf '\n'
if [ "$_fail" -eq 0 ]; then
    printf 'All tests passed.\n'
    exit 0
fi
printf '%s test suite(s) failed.\n' "$_fail" >&2
exit 1
