#!/bin/sh
# audit-modes: full
# Check 14: Duplicate function names across shell sources

AUDIT_LIB=$(CDPATH= cd -- "$(dirname "$0")/../lib" && pwd)
# shellcheck source=../lib/common.sh
. "${AUDIT_LIB}/common.sh"

audit_check_begin "Duplicate Functions"

_map="${AUDIT_DIR}/reports/.funcmap-$$.tmp"
: > "$_map"

for _script in $(audit_find_scripts); do
    [ -f "$_script" ] || continue
    _rel=${_script#${AUDIT_ROOT}/}
    grep -E '^[[:space:]]*[A-Za-z_][A-Za-z0-9_]*\(\)|^[A-Za-z_][A-Za-z0-9_]*\(\)' "$_script" 2>/dev/null \
        | sed 's/().*//;s/^[[:space:]]*//' \
        | while IFS= read -r _fn; do
            [ -n "$_fn" ] || continue
            printf '%s|%s\n' "$_fn" "$_rel" >> "$_map"
        done
done

_dupes=0
while IFS= read -r _fn; do
    [ -n "$_fn" ] || continue
    _files=$(awk -F'|' -v n="$_fn" '$1 == n { print $2 }' "$_map" | sort -u | tr '\n' ', ' | sed 's/, $//')
    _count=$(awk -F'|' -v n="$_fn" '$1 == n { c++ } END { print c+0 }' "$_map")
    [ "$_count" -gt 1 ] 2>/dev/null || continue
    _dupes=$((_dupes + 1))
    audit_warn "Duplicate function ${_fn}() in: ${_files}"
done <<EOF
$(awk -F'|' '{ print $1 }' "$_map" | sort | uniq -d)
EOF

audit_stat "Duplicate function names" "$_dupes"

rm -f "$_map" 2>/dev/null || true

if [ "$_dupes" -eq 0 ]; then
    audit_pass "No duplicate function names detected"
fi

audit_check_end
