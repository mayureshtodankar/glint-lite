#!/bin/sh
# audit-modes: quick,full
# Check 21: API surface consistency across web backend templates

AUDIT_LIB=$(CDPATH= cd -- "$(dirname "$0")/../lib" && pwd)
# shellcheck source=../lib/common.sh
. "${AUDIT_LIB}/common.sh"

REPO_ROOT="$AUDIT_ROOT"
# shellcheck source=../../installer/lib/web/api_endpoints.sh
. "${AUDIT_ROOT}/installer/lib/web/api_endpoints.sh"

audit_check_begin "API Surface"

_template_apache="${AUDIT_ROOT}/installer/templates/apache/glint-lite.conf.in"
_template_apache_suse="${AUDIT_ROOT}/installer/templates/apache/glint-lite-suse.conf.in"
_template_lighttpd="${AUDIT_ROOT}/installer/templates/lighttpd/95-glint-lite.conf.in"
_template_nginx="${AUDIT_ROOT}/installer/templates/nginx/glint-lite.conf.in"

_expected=$(glint_public_api_endpoint_count)
_fail=0
_ep=""

if [ "${_expected:-0}" -eq 0 ] 2>/dev/null; then
    audit_fail "No public API endpoints discovered under cgi-bin/api/"
    audit_check_end
    exit 0
fi

audit_stat "Public API endpoints" "$_expected"

_audit_template_has_api_placeholder() {
    _file=$1
    _rel=${_file#${AUDIT_ROOT}/}
    _token=$2

    if grep -q "$_token" "$_file" 2>/dev/null; then
        audit_pass "Uses shared API routes (${_token}): ${_rel}"
        return 0
    fi

    audit_fail "Missing shared API routes (${_token}): ${_rel}"
    return 1
}

_audit_rendered_has_endpoints() {
    _label=$1
    _rendered=$2
    _pattern=$3
    _missing=""

    while IFS= read -r _ep; do
        [ -n "$_ep" ] || continue
        case "$_pattern" in
            apache)
                if ! printf '%s\n' "$_rendered" | grep -q "api/${_ep}.sh"; then
                    _missing="${_missing}${_missing:+ }${_ep}"
                fi
                ;;
            lighttpd)
                if ! printf '%s\n' "$_rendered" | grep -q "/glint/api/${_ep}"; then
                    _missing="${_missing}${_missing:+ }${_ep}"
                fi
                ;;
            nginx)
                if ! printf '%s\n' "$_rendered" | grep -q "/glint/api/${_ep}"; then
                    _missing="${_missing}${_missing:+ }${_ep}"
                fi
                ;;
        esac
    done <<EOF
$(glint_public_api_endpoint_list)
EOF

    if [ -n "$_missing" ]; then
        audit_fail "${_label} missing routes: ${_missing}"
        return 1
    fi

    audit_pass "${_label} exposes all ${_expected} API routes"
    return 0
}

_audit_template_has_api_placeholder "$_template_apache" "@@GLINT_APACHE_API_REWRITE_RULES@@" \
    || _fail=$((_fail + 1))
_audit_template_has_api_placeholder "$_template_apache_suse" "@@GLINT_APACHE_API_REWRITE_RULES@@" \
    || _fail=$((_fail + 1))
_audit_template_has_api_placeholder "$_template_lighttpd" "@@GLINT_LIGHTTPD_API_REWRITE_RULES@@" \
    || _fail=$((_fail + 1))
_audit_template_has_api_placeholder "$_template_nginx" "@@GLINT_NGINX_API_LOCATIONS@@" \
    || _fail=$((_fail + 1))

_apache_rules=$(build_apache_api_rewrite_rules)
_lighttpd_rules=$(build_lighttpd_api_rewrite_rules)
_nginx_rules=$(build_nginx_api_locations)

_audit_rendered_has_endpoints "Apache rewrite rules" "$_apache_rules" apache \
    || _fail=$((_fail + 1))
_audit_rendered_has_endpoints "Lighttpd rewrite rules" "$_lighttpd_rules" lighttpd \
    || _fail=$((_fail + 1))
_audit_rendered_has_endpoints "Nginx API locations" "$_nginx_rules" nginx \
    || _fail=$((_fail + 1))

_apache_count=$(printf '%s\n' "$_apache_rules" | grep -c 'RewriteRule \^api/' || true)
_lighttpd_count=$(printf '%s\n' "$_lighttpd_rules" | grep -c '/glint/api/' || true)
_nginx_count=$(printf '%s\n' "$_nginx_rules" | grep -c 'location = /glint/api/' || true)

if [ "$_apache_count" -eq "$_expected" ] 2>/dev/null \
    && [ "$_lighttpd_count" -eq "$_expected" ] 2>/dev/null \
    && [ "$_nginx_count" -eq "$_expected" ] 2>/dev/null; then
    audit_pass "API route counts match across backends (${_expected})"
else
    audit_fail "API route count mismatch (apache=${_apache_count} lighttpd=${_lighttpd_count} nginx=${_nginx_count} expected=${_expected})"
    _fail=$((_fail + 1))
fi

if [ "$_fail" -eq 0 ]; then
    audit_pass "API Surface Consistency"
fi

audit_check_end
