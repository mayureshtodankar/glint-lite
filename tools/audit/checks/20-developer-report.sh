#!/bin/sh
# audit-modes: full
# Check 20: Developer snapshot — project health statistics

AUDIT_LIB=$(CDPATH= cd -- "$(dirname "$0")/../lib" && pwd)
# shellcheck source=../lib/common.sh
. "${AUDIT_LIB}/common.sh"

audit_check_begin "Developer Snapshot"

_script_count=0
_line_count=0
_comment_count=0
_largest_script=""
_largest_lines=0
_largest_func=""
_largest_func_lines=0

for _script in $(audit_find_scripts); do
    [ -f "$_script" ] || continue
    _script_count=$((_script_count + 1))
    _lines=$(wc -l < "$_script" 2>/dev/null | tr -d ' ')
    _line_count=$((_line_count + ${_lines:-0}))
    _comments=$(grep -cE '^[[:space:]]*#' "$_script" 2>/dev/null || printf '0')
    _comment_count=$((_comment_count + ${_comments:-0}))

    if [ "${_lines:-0}" -gt "$_largest_lines" ] 2>/dev/null; then
        _largest_lines=${_lines:-0}
        _largest_script=${_script#${AUDIT_ROOT}/}
    fi

    while IFS= read -r _fname; do
        [ -n "$_fname" ] || continue
        _fsize=$(awk -v fn="$_fname" '
            $0 ~ "^[[:space:]]*" fn "\\(\\)|^" fn "\\(\\)" { start = NR; depth = 0; in_func = 1 }
            in_func {
                for (i = 1; i <= length($0); i++) {
                    c = substr($0, i, 1)
                    if (c == "{") depth++
                    if (c == "}") depth--
                }
                if (depth <= 0 && start > 0) {
                    print NR - start + 1
                    in_func = 0
                    exit
                }
            }
        ' "$_script" 2>/dev/null)
        [ -n "$_fsize" ] || continue
        if [ "$_fsize" -gt "$_largest_func_lines" ] 2>/dev/null; then
            _largest_func_lines=$_fsize
            _largest_func="${_fname}()"
        fi
    done <<EOF
$(grep -E '^[[:space:]]*[A-Za-z_][A-Za-z0-9_]*\(\)|^[A-Za-z_][A-Za-z0-9_]*\(\)' "$_script" 2>/dev/null \
    | sed 's/().*//;s/^[[:space:]]*//' | sort -u)
EOF
done

_func_count=$(grep -hE '^[[:space:]]*[A-Za-z_][A-Za-z0-9_]*\(\)|^[A-Za-z_][A-Za-z0-9_]*\(\)' \
    $(audit_find_scripts) 2>/dev/null | wc -l | tr -d ' ')

_avg_func=0
if [ "${_func_count:-0}" -gt 0 ] 2>/dev/null; then
    _avg_func=$((_line_count / _func_count))
fi

audit_stat "Developer Scripts" "$_script_count"
audit_stat "Developer Functions" "${_func_count:-0}"
audit_stat "Developer LOC" "$_line_count"
audit_stat "Developer Comments" "$_comment_count"
audit_stat "Developer Avg Function Lines" "${_avg_func:-0}"
audit_stat "Developer Largest Script" "${_largest_script:-n/a} (${_largest_lines:-0} lines)"
audit_stat "Developer Largest Function" "${_largest_func:-n/a} (${_largest_func_lines:-0} lines)"

audit_pass "Scripts: ${_script_count}"
audit_pass "Functions: ${_func_count:-0}"
audit_pass "LOC: ${_line_count}"
audit_pass "Comments: ${_comment_count}"
audit_pass "Average function: ${_avg_func:-0} lines"
audit_pass "Largest script: ${_largest_script:-n/a}"
audit_pass "Largest function: ${_largest_func:-n/a}"

audit_check_end
