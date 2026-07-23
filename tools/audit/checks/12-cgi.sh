#!/bin/sh
# audit-modes: full
# Check 12: CGI scripts — shebang, library sourcing, permissions

AUDIT_LIB=$(CDPATH= cd -- "$(dirname "$0")/../lib" && pwd)
# shellcheck source=../lib/common.sh
. "${AUDIT_LIB}/common.sh"

audit_check_begin "CGI"

_cgi_count=0
_fail=0

for _cgi in $(audit_find_cgi_scripts); do
    [ -f "$_cgi" ] || continue
    _rel=${_cgi#${AUDIT_ROOT}/}
    _cgi_count=$((_cgi_count + 1))

    _shebang=$(head -n 1 "$_cgi" 2>/dev/null)
    if [ "$_shebang" = "#!/bin/sh" ]; then
        audit_pass "Shebang OK: ${_rel}"
    else
        audit_fail "Expected #!/bin/sh in ${_rel} (got: ${_shebang:-none})"
        _fail=$((_fail + 1))
    fi

    if grep -q '#!/bin/bash' "$_cgi" 2>/dev/null; then
        audit_fail "bash shebang found: ${_rel}"
        _fail=$((_fail + 1))
    fi

    if grep -q 'GLINT_ROOT=' "$_cgi" 2>/dev/null \
        && grep -q '\. "\${GLINT_ROOT}/lib/common.sh"' "$_cgi" 2>/dev/null; then
        audit_pass "Sources lib/common.sh: ${_rel}"
    else
        audit_fail "Missing GLINT_ROOT / lib/common.sh sourcing: ${_rel}"
        _fail=$((_fail + 1))
    fi

    if [ -x "$_cgi" ]; then
        audit_pass "Executable: ${_rel}"
    else
        audit_fail "CGI not executable: ${_rel}"
        _fail=$((_fail + 1))
    fi

    _mode=$(stat -f '%OLp' "$_cgi" 2>/dev/null || stat -c '%a' "$_cgi" 2>/dev/null || printf '')
    case "$_mode" in
        777|666|776)
            audit_fail "Unsafe CGI permissions ${_mode}: ${_rel}"
            _fail=$((_fail + 1))
            ;;
        *)
            audit_pass "Permissions ${_mode:-?}: ${_rel}"
            ;;
    esac
done

audit_stat "CGI scripts checked" "$_cgi_count"
audit_stat "CGI issues" "$_fail"

if [ "$_cgi_count" -eq 0 ]; then
    audit_fail "No CGI scripts found"
elif [ "$_fail" -eq 0 ]; then
    audit_pass "All CGI scripts passed audit"
fi

audit_check_end
