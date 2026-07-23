#!/bin/sh
# audit-modes: full
# Check 08: Tests — run project test runner

AUDIT_LIB=$(CDPATH= cd -- "$(dirname "$0")/../lib" && pwd)
# shellcheck source=../lib/common.sh
. "${AUDIT_LIB}/common.sh"

audit_check_begin "Tests"

_runner="${AUDIT_ROOT}/tests/run_tests.sh"

if [ ! -f "$_runner" ]; then
    audit_warn "Test runner not found: tests/run_tests.sh"
    audit_check_end
    exit 0
fi

if [ ! -x "$_runner" ]; then
    audit_warn "Test runner is not executable"
fi

_test_count=$(find "${AUDIT_ROOT}/tests" -maxdepth 1 -name 'test_*.sh' -type f 2>/dev/null | wc -l | tr -d ' ')
audit_stat "Test suites found" "${_test_count:-0}"

if [ "${_test_count:-0}" -eq 0 ]; then
    audit_warn "No test_*.sh files found"
    audit_check_end
    exit 0
fi

audit_pass "Found ${_test_count} test suite(s)"

_out=""
_rc=0
_out=$(sh "$_runner" 2>&1) || _rc=$?

if [ "$_rc" -eq 0 ]; then
    audit_pass "Test runner exited successfully"
    printf '%s\n' "$_out" | tail -n 3 | while IFS= read -r _line; do
        [ -n "$_line" ] || continue
        audit_pass "$_line"
    done
else
    audit_fail "Test runner failed (exit ${_rc})"
    printf '%s\n' "$_out" | grep -i 'fail' | head -n 5 | while IFS= read -r _line; do
        [ -n "$_line" ] || continue
        audit_fail "$_line"
    done
fi

audit_check_end
