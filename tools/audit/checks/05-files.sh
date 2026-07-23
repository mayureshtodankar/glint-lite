#!/bin/sh
# audit-modes: full
# Check 05: File hygiene — CRLF, editor debris, temporary files

AUDIT_LIB=$(CDPATH= cd -- "$(dirname "$0")/../lib" && pwd)
# shellcheck source=../lib/common.sh
. "${AUDIT_LIB}/common.sh"

audit_check_begin "File Hygiene"

_bad_patterns='*.orig *.rej *.swp *.tmp *~'

_find_bad=0
for _pat in $_bad_patterns; do
    _found=$(find "$AUDIT_ROOT" -name "$_pat" \
        ! -path '*/tools/audit/*' \
        ! -path '*/.git/*' \
        2>/dev/null)
    if [ -n "$_found" ]; then
        printf '%s\n' "$_found" | while IFS= read -r _f; do
            [ -n "$_f" ] || continue
            audit_warn "Temporary/editor file: ${_f#${AUDIT_ROOT}/}"
            _find_bad=$((_find_bad + 1))
        done
    fi
done

# Re-count since subshell may not update parent — use file list
_junk_list=$(find "$AUDIT_ROOT" \
    \( -name '*.orig' -o -name '*.rej' -o -name '*.swp' -o -name '*.tmp' -o -name '*~' \) \
    ! -path '*/tools/audit/*' \
    ! -path '*/.git/*' \
    2>/dev/null)

_junk_count=0
if [ -n "$_junk_list" ]; then
    _junk_count=$(printf '%s\n' "$_junk_list" | grep -c '.' 2>/dev/null || printf '0')
    printf '%s\n' "$_junk_list" | while IFS= read -r _f; do
        [ -n "$_f" ] || continue
        audit_warn "Temporary/editor file: ${_f#${AUDIT_ROOT}/}"
    done
fi

_crlf_count=0
for _file in $(audit_find_source_files); do
    case "$_file" in
        *.sh|*.conf|*.in|*.js|*.css|*.md|glintctl|install.sh|uninstall.sh)
            ;;
        *)
            continue
            ;;
    esac
    if grep -q $'\r' "$_file" 2>/dev/null; then
        _crlf_count=$((_crlf_count + 1))
        audit_warn "CRLF line endings: ${_file#${AUDIT_ROOT}/}"
    fi
done

audit_stat "Junk files" "$_junk_count"
audit_stat "CRLF files" "$_crlf_count"

if [ "$_junk_count" -eq 0 ] && [ "$_crlf_count" -eq 0 ]; then
    audit_pass "No junk files or CRLF issues detected"
fi

audit_check_end
