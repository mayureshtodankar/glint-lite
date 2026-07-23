#!/bin/sh
# audit-modes: full
# Check 11: Release readiness — statistics, large files, portability

AUDIT_LIB=$(CDPATH= cd -- "$(dirname "$0")/../lib" && pwd)
# shellcheck source=../lib/common.sh
. "${AUDIT_LIB}/common.sh"

audit_check_begin "Release"

_script_count=0
_line_count=0
_largest_file=""
_largest_lines=0

for _script in $(audit_find_scripts); do
    [ -f "$_script" ] || continue
    _script_count=$((_script_count + 1))
    _lines=$(wc -l < "$_script" 2>/dev/null | tr -d ' ')
    _line_count=$((_line_count + ${_lines:-0}))
    if [ "${_lines:-0}" -gt "$_largest_lines" ] 2>/dev/null; then
        _largest_lines=${_lines:-0}
        _largest_file=${_script#${AUDIT_ROOT}/}
    fi
done

_func_count=$(grep -hE '^[[:space:]]*[A-Za-z_][A-Za-z0-9_]*\(\)|^[A-Za-z_][A-Za-z0-9_]*\(\)' \
    $(audit_find_scripts) 2>/dev/null | wc -l | tr -d ' ')

_avg_func=0
if [ "${_func_count:-0}" -gt 0 ] 2>/dev/null && [ "$_line_count" -gt 0 ]; then
    _avg_func=$((_line_count / _func_count))
fi

audit_stat "Total scripts" "$_script_count"
audit_stat "Lines of shell code" "$_line_count"
audit_stat "Function definitions" "${_func_count:-0}"
audit_stat "Average lines per function" "${_avg_func:-0}"
audit_stat "Largest script (lines)" "${_largest_lines:-0}"
[ -n "$_largest_file" ] && audit_stat "Largest script file" "$_largest_file"

_cmds=$(grep -rhoE '\b(awk|sed|grep|cut|sort|tr|date|hostname|find|stat|dd|od|systemctl|df|mount|ip)\b' \
    $(audit_find_scripts) 2>/dev/null | sort | uniq -c | sort -rn | head -n 10 | awk '{printf "%s %s; ", $2, $1}')
audit_stat "Top external commands" "${_cmds:-none}"

_large_count=$(find "$AUDIT_ROOT" -type f -size +100k \
    ! -path '*/tools/audit/*' \
    ! -path '*/.git/*' \
    ! -path '*/data/cache/*' \
    2>/dev/null | wc -l | tr -d ' ')

if [ "${_large_count:-0}" -gt 0 ] 2>/dev/null; then
    find "$AUDIT_ROOT" -type f -size +100k \
        ! -path '*/tools/audit/*' \
        ! -path '*/.git/*' \
        ! -path '*/data/cache/*' \
        2>/dev/null | while IFS= read -r _lf; do
        [ -n "$_lf" ] || continue
        _bytes=$(wc -c < "$_lf" 2>/dev/null | tr -d ' ')
        _kb=$((_bytes / 1024))
        audit_warn "Large file (${_kb}KB): ${_lf#${AUDIT_ROOT}/}"
    done
else
    audit_pass "No unusually large production files detected"
fi

audit_stat "Large files (>100KB)" "${_large_count:-0}"

_gnu_hits=0
for _script in $(audit_find_scripts); do
    if grep -qE '\b(date -d|grep -P|sed -r|readarray|mapfile)\b' "$_script" 2>/dev/null; then
        _gnu_hits=$((_gnu_hits + 1))
        audit_warn "Possible GNU-specific syntax: ${_script#${AUDIT_ROOT}/}"
    fi
done

audit_stat "GNU portability warnings" "$_gnu_hits"

if [ -d "${AUDIT_ROOT}/tools/audit" ]; then
    audit_pass "Internal audit framework isolated at tools/audit/"
fi

if [ "$_script_count" -gt 0 ]; then
    audit_pass "Release statistics collected for ${_script_count} scripts"
fi

audit_check_end
