#!/bin/sh
# audit-modes: quick,full
# Check 03: POSIX — shell syntax validation (sh -n, dash, busybox ash)

AUDIT_LIB=$(CDPATH= cd -- "$(dirname "$0")/../lib" && pwd)
# shellcheck source=../lib/common.sh
. "${AUDIT_LIB}/common.sh"

audit_check_begin "POSIX"

_syntax_fail=0
_syntax_pass=0

for _script in $(audit_find_scripts); do
    [ -f "$_script" ] || continue

    if sh -n "$_script" 2>/dev/null; then
        audit_pass "sh -n OK: ${_script#${AUDIT_ROOT}/}"
        _syntax_pass=$((_syntax_pass + 1))
    else
        _err=$(sh -n "$_script" 2>&1 | head -n 1)
        audit_fail "sh -n failed: ${_script#${AUDIT_ROOT}/} — ${_err}"
        _syntax_fail=$((_syntax_fail + 1))
    fi
done

if command -v dash >/dev/null 2>&1; then
    audit_pass "dash available: $(command -v dash)"
    _dash_fail=0
    for _script in $(audit_find_scripts); do
        [ -f "$_script" ] || continue
        case "$_script" in
            */install.sh) continue ;;
        esac
        if dash -n "$_script" 2>/dev/null; then
            :
        else
            _dash_fail=$((_dash_fail + 1))
            audit_warn "dash -n issue: ${_script#${AUDIT_ROOT}/}"
        fi
    done
    if [ "$_dash_fail" -eq 0 ]; then
        audit_pass "All scanned scripts pass dash -n syntax check"
    fi
else
    audit_warn "dash not available (skipped)"
fi

_busybox=""
if command -v busybox >/dev/null 2>&1; then
    _busybox=$(command -v busybox)
fi

if [ -n "$_busybox" ] && "$_busybox" ash -c 'true' 2>/dev/null; then
    audit_pass "busybox ash available: $_busybox"
    _bb_fail=0
    for _script in $(audit_find_scripts); do
        [ -f "$_script" ] || continue
        case "$_script" in
            */install.sh) continue ;;
        esac
        if "$_busybox" ash -n "$_script" 2>/dev/null; then
            :
        else
            _bb_fail=$((_bb_fail + 1))
            audit_warn "busybox ash -n issue: ${_script#${AUDIT_ROOT}/}"
        fi
    done
    if [ "$_bb_fail" -eq 0 ]; then
        audit_pass "All scanned scripts pass busybox ash -n syntax check"
    fi
else
    audit_warn "busybox ash not available (skipped)"
fi

if [ -f "${AUDIT_ROOT}/install.sh" ] && sh -n "${AUDIT_ROOT}/install.sh" 2>/dev/null; then
    audit_pass "install.sh passes sh -n (large script checked separately)"
fi

audit_stat "POSIX sh -n passed" "$_syntax_pass"
audit_stat "POSIX sh -n failed" "$_syntax_fail"

if [ "$_syntax_fail" -eq 0 ] && [ "$_syntax_pass" -gt 0 ]; then
    audit_pass "POSIX shell syntax validation complete"
fi

audit_check_end
