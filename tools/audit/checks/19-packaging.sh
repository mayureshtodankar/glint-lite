#!/bin/sh
# audit-modes: full
# Check 19: Release packaging — unwanted files in tree

AUDIT_LIB=$(CDPATH= cd -- "$(dirname "$0")/../lib" && pwd)
# shellcheck source=../lib/common.sh
. "${AUDIT_LIB}/common.sh"

audit_check_begin "Release Packaging"

_unwanted_patterns="
.DS_Store
Thumbs.db
.vscode
.idea
node_modules
__pycache__
.pytest_cache
"

_found=0
for _pat in $_unwanted_patterns; do
    _hits=$(find "$AUDIT_ROOT" -name "$_pat" \
        ! -path '*/tools/audit/*' \
        ! -path '*/.git/*' \
        2>/dev/null)
    if [ -n "$_hits" ]; then
        printf '%s\n' "$_hits" | while IFS= read -r _f; do
            [ -n "$_f" ] || continue
            audit_fail "Unwanted packaging file: ${_f#${AUDIT_ROOT}/}"
            _found=$((_found + 1))
        done
    fi
done

_found=$(find "$AUDIT_ROOT" \( \
    -name '.DS_Store' -o -name 'Thumbs.db' -o -name '.vscode' -o -name '.idea' \
    -o -name 'node_modules' -o -name '__pycache__' -o -name '.pytest_cache' \
    \) ! -path '*/tools/audit/*' ! -path '*/.git/*' 2>/dev/null | wc -l | tr -d ' ')

audit_stat "Unwanted packaging files" "${_found:-0}"

if [ "${_found:-0}" -eq 0 ]; then
    audit_pass "No unwanted packaging artifacts detected"
fi

if [ -f "${AUDIT_ROOT}/LICENSE" ] && [ -f "${AUDIT_ROOT}/README.md" ]; then
    audit_pass "Core release files LICENSE and README present"
fi

audit_check_end
