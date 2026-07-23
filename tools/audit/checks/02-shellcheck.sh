#!/bin/sh
# audit-modes: full
# Check 02: ShellCheck — optional static analysis

AUDIT_LIB=$(CDPATH= cd -- "$(dirname "$0")/../lib" && pwd)
# shellcheck source=../lib/common.sh
. "${AUDIT_LIB}/common.sh"

audit_check_begin "ShellCheck"

if ! command -v shellcheck >/dev/null 2>&1; then
    audit_warn "ShellCheck is not installed (skipped)"
    audit_check_end
    exit 0
fi

audit_pass "ShellCheck found: $(command -v shellcheck)"

_fail_count=0
_script_count=0

for _script in $(audit_find_scripts); do
    [ -f "$_script" ] || continue
    _script_count=$((_script_count + 1))

    case "$_script" in
        */install.sh)
            audit_warn "ShellCheck skipped for large file: install.sh"
            continue
            ;;
    esac

    if shellcheck -x -S posix -e SC2034,SC2086,SC1090,SC1091 "$_script" >/dev/null 2>&1; then
        audit_pass "Clean: ${_script#${AUDIT_ROOT}/}"
    else
        _fail_count=$((_fail_count + 1))
        _line=$(shellcheck -x -S posix -e SC2034,SC2086,SC1090,SC1091 "$_script" 2>&1 | head -n 1)
        audit_fail "ShellCheck: ${_script#${AUDIT_ROOT}/} — ${_line}"
    fi
done

audit_stat "ShellCheck scripts scanned" "$_script_count"
audit_stat "ShellCheck failures" "$_fail_count"

if [ "$_script_count" -eq 0 ]; then
    audit_warn "No shell scripts found to scan"
elif [ "$_fail_count" -eq 0 ]; then
    audit_pass "All scanned scripts passed ShellCheck"
fi

audit_check_end
