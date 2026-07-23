#!/bin/sh
# audit-modes: full
# Check 09: Performance — run benchmark script when available

AUDIT_LIB=$(CDPATH= cd -- "$(dirname "$0")/../lib" && pwd)
# shellcheck source=../lib/common.sh
. "${AUDIT_LIB}/common.sh"

audit_check_begin "Performance"

_benchmark="${AUDIT_ROOT}/scripts/benchmark.sh"
_bench_out="${AUDIT_DIR}/reports/.benchmark-$$.txt"

if [ ! -f "$_benchmark" ]; then
    audit_warn "Benchmark script not found: scripts/benchmark.sh"
    audit_check_end
    exit 0
fi

if [ ! -x "$_benchmark" ]; then
    audit_warn "Benchmark script is not executable"
fi

_rc=0
if sh "$_benchmark" "$_bench_out" >/dev/null 2>&1; then
    audit_pass "Benchmark completed successfully"
else
    _rc=$?
    audit_warn "Benchmark exited with code ${_rc} (may require Linux /proc)"
fi

if [ -r "$_bench_out" ]; then
    _lines=$(wc -l < "$_bench_out" 2>/dev/null | tr -d ' ')
    audit_pass "Benchmark output written (${_lines:-0} lines)"
    grep -E 'total|Total|ms|Dashboard' "$_bench_out" 2>/dev/null | head -n 5 | while IFS= read -r _line; do
        [ -n "$_line" ] || continue
        audit_pass "$_line"
    done
    audit_stat "Benchmark output lines" "${_lines:-0}"
else
    audit_warn "Benchmark produced no readable output"
fi

rm -f "$_bench_out" 2>/dev/null || true

_deps="awk sed grep cut sort tr date hostname"
_missing=0
for _cmd in $_deps; do
    if command -v "$_cmd" >/dev/null 2>&1; then
        audit_pass "Dependency available: $_cmd"
    else
        audit_fail "Missing required utility: $_cmd"
        _missing=$((_missing + 1))
    fi
done

if [ "$_missing" -eq 0 ]; then
    audit_pass "All core utilities available"
fi

audit_check_end
