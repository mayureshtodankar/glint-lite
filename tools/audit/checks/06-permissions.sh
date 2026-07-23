#!/bin/sh
# audit-modes: quick,full
# Check 06: Permissions — executable bits and unsafe modes

AUDIT_LIB=$(CDPATH= cd -- "$(dirname "$0")/../lib" && pwd)
# shellcheck source=../lib/common.sh
. "${AUDIT_LIB}/common.sh"

audit_check_begin "Permissions"

_exec_expected="
install.sh
uninstall.sh
glintctl
cgi-bin/dashboard.sh
cgi-bin/about.sh
cgi-bin/diagnostics.sh
cgi-bin/api/health.sh
cgi-bin/api/services.sh
cgi-bin/api/storage.sh
cgi-bin/api/system.sh
tests/run_tests.sh
scripts/benchmark.sh
"

_exec_missing=0
for _file in $_exec_expected; do
    _path="${AUDIT_ROOT}/${_file}"
    [ -f "$_path" ] || continue
    if [ -x "$_path" ]; then
        audit_pass "Executable: ${_file}"
    else
        audit_fail "Not executable: ${_file}"
        _exec_missing=$((_exec_missing + 1))
    fi
done

_world_writable=0
_world_exec=0

find "$AUDIT_ROOT" -type f \
    ! -path '*/tools/audit/*' \
    ! -path '*/.git/*' \
    ! -path '*/data/cache/*' \
    2>/dev/null | while IFS= read -r _f; do
    _mode=$(stat -f '%OLp' "$_f" 2>/dev/null || stat -c '%a' "$_f" 2>/dev/null || printf '')
    [ -n "$_mode" ] || continue

    case "$_mode" in
        777|666|776|767|677)
            audit_fail "Unsafe permissions ${_mode}: ${_f#${AUDIT_ROOT}/}"
            ;;
        *7|*6)
            _other=${_mode#???}
            case "$_other" in
                ?[67]*)
                    audit_warn "World/group writable ${_mode}: ${_f#${AUDIT_ROOT}/}"
                    ;;
            esac
            ;;
    esac
done

# Count world-writable for stats (parent shell)
_ww=$(find "$AUDIT_ROOT" -type f -perm -0002 \
    ! -path '*/tools/audit/*' \
    ! -path '*/.git/*' \
    2>/dev/null | wc -l | tr -d ' ')

_777=$(find "$AUDIT_ROOT" -type f -perm 0777 \
    ! -path '*/tools/audit/*' \
    ! -path '*/.git/*' \
    2>/dev/null | wc -l | tr -d ' ')

audit_stat "World-writable files" "${_ww:-0}"
audit_stat "Mode 777 files" "${_777:-0}"

if [ "$_exec_missing" -eq 0 ]; then
    audit_pass "Expected scripts are executable"
fi

if [ "${_ww:-0}" -eq 0 ] && [ "${_777:-0}" -eq 0 ]; then
    audit_pass "No world-writable or 777 files detected"
fi

audit_check_end
