#!/bin/sh
# Run integration structure tests (CI smoke; full distro tests require INTEGRATION=1 + VM)

set -e
TEST_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
_fail=0
for _t in "$TEST_DIR"/*/test_*.sh "$TEST_DIR"/test_*.sh; do
    [ -f "$_t" ] || continue
    printf '\n== %s ==\n' "$(basename "$_t")"
    if sh "$_t"; then
        printf 'OK %s\n' "$(basename "$_t")"
    else
        _fail=$((_fail + 1))
        printf 'FAILED %s\n' "$(basename "$_t")" >&2
    fi
done
exit "$_fail"
