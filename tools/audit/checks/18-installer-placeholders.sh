#!/bin/sh
# audit-modes: quick,full
# Check 18: Installer placeholders — unresolved @@ tokens

AUDIT_LIB=$(CDPATH= cd -- "$(dirname "$0")/../lib" && pwd)
# shellcheck source=../lib/common.sh
. "${AUDIT_LIB}/common.sh"

audit_check_begin "Installer Placeholders"

_known="GLINT_INSTALL_DIR INSTALL_DIR WEB_USER HTTP_AUTH_BLOCK LAN_ONLY_BLOCK APACHE_ACCESS_BLOCK CGI_ASSIGN_BLOCK CGI_BIN_ALIAS_BLOCK APACHE_CGI_ROOT GLINT_APACHE_API_REWRITE_RULES GLINT_LIGHTTPD_API_REWRITE_RULES GLINT_NGINX_API_LOCATIONS"

_fail=0
_warn=0

_scan_placeholders() {
    _file=$1
    _rel=${_file#${AUDIT_ROOT}/}
    _tokens=""

    _tokens=$(grep -oE '@@[A-Z0-9_]+@@' "$_file" 2>/dev/null | sort -u)
    [ -n "$_tokens" ] || return 0

    for _token in $_tokens; do
        _name=$(printf '%s' "$_token" | sed 's/^@@//;s/@@$//')
        _ok=0
        for _known_name in $_known; do
            if [ "$_name" = "$_known_name" ]; then
                _ok=1
                break
            fi
        done

        if [ "$_ok" -eq 0 ]; then
            audit_fail "Unknown placeholder ${_token} in ${_rel}"
            _fail=$((_fail + 1))
            continue
        fi

        case "$_rel" in
            cgi-bin/*|config/*|install.sh|uninstall.sh|installer/*)
                audit_pass "Expected placeholder ${_token} in ${_rel}"
                ;;
            lib/*|static/*|glintctl)
                audit_fail "Unexpected placeholder ${_token} in ${_rel}"
                _fail=$((_fail + 1))
                ;;
            *)
                audit_warn "Placeholder ${_token} in ${_rel}"
                _warn=$((_warn + 1))
                ;;
        esac
    done
}

for _path in $(audit_find_source_files); do
    case "$_path" in
        */tools/audit/*|*/tests/fixtures/*|*/data/*) continue ;;
        *.sh|*/glintctl|*/install.sh|*/uninstall.sh|*.in|*.conf)
            _scan_placeholders "$_path"
            ;;
    esac
done

audit_stat "Placeholder failures" "$_fail"
audit_stat "Placeholder warnings" "$_warn"

if [ "$_fail" -eq 0 ]; then
    audit_pass "No invalid unresolved placeholders detected"
fi

audit_check_end
