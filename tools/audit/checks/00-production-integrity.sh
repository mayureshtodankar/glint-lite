#!/bin/sh
# audit-modes: quick,full
# Check 00: Production file integrity — verify audit did not modify production code

AUDIT_LIB=$(CDPATH= cd -- "$(dirname "$0")/../lib" && pwd)
# shellcheck source=../lib/common.sh
. "${AUDIT_LIB}/common.sh"

audit_check_begin "Production File Integrity"

if ! command -v git >/dev/null 2>&1; then
    audit_warn "Git not available — cannot verify production file integrity"
    audit_check_end
    exit 0
fi

if ! git -C "$AUDIT_ROOT" rev-parse --git-dir >/dev/null 2>&1; then
    audit_warn "Not a git repository — production integrity check skipped"
    audit_check_end
    exit 0
fi

audit_pass "Git repository detected"

_status_file="${AUDIT_DIR}/reports/.gitstatus-$$.tmp"
git -C "$AUDIT_ROOT" status --porcelain 2>/dev/null > "$_status_file" || true

_modified=0
_deleted=0
_untracked=0

while IFS= read -r _line; do
    [ -n "$_line" ] || continue

    _xy=$(printf '%s' "$_line" | cut -c1-2)
    _path=$(printf '%s' "$_line" | cut -c4-)

    if audit_is_ignored_git_path "$_path"; then
        audit_pass "Ignored audit output: ${_path}"
        continue
    fi

    if ! audit_is_production_git_path "$_path"; then
        audit_pass "Ignored non-production path: ${_path}"
        continue
    fi

    case "$_xy" in
        \?\?)
            _untracked=$((_untracked + 1))
            audit_warn "Untracked production file: ${_path}"
            ;;
        *D|D*)
            _deleted=$((_deleted + 1))
            audit_fail "Deleted production file: ${_path}"
            ;;
        *)
            _modified=$((_modified + 1))
            audit_fail "Modified production file: ${_path} (${_xy})"
            ;;
    esac
done < "$_status_file"

rm -f "$_status_file" 2>/dev/null || true

audit_stat "Production modified" "$_modified"
audit_stat "Production deleted" "$_deleted"
audit_stat "Production untracked" "$_untracked"

if [ "$_modified" -eq 0 ] && [ "$_deleted" -eq 0 ] && [ "$_untracked" -eq 0 ]; then
    audit_pass "No uncommitted production file changes detected"
fi

audit_check_end
