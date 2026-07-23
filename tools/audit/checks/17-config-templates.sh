#!/bin/sh
# audit-modes: full
# Check 17: Config templates — placeholders and referenced paths

AUDIT_LIB=$(CDPATH= cd -- "$(dirname "$0")/../lib" && pwd)
# shellcheck source=../lib/common.sh
. "${AUDIT_LIB}/common.sh"

REPO_ROOT="$AUDIT_ROOT"
# shellcheck source=../../installer/lib/web/api_endpoints.sh
. "${AUDIT_ROOT}/installer/lib/web/api_endpoints.sh"

audit_check_begin "Config Templates"

_template_dirs="installer/templates/lighttpd installer/templates/nginx installer/templates/apache"

_tpl_count=0
for _dir in $_template_dirs; do
    _full="${AUDIT_ROOT}/${_dir}"
    if [ ! -d "$_full" ]; then
        audit_warn "Missing template directory: ${_dir}/"
        continue
    fi
    audit_pass "Template directory exists: ${_dir}/"

    find "$_full" -type f 2>/dev/null | while IFS= read -r _tpl; do
        [ -f "$_tpl" ] || continue
        _rel=${_tpl#${AUDIT_ROOT}/}

        if grep -q '@@INSTALL_DIR@@' "$_tpl" 2>/dev/null; then
            audit_pass "@@INSTALL_DIR@@ present: ${_rel}"
        else
            # CGI-only templates may not need INSTALL_DIR
            case "$_rel" in
                *15-glint-cgi*) audit_pass "CGI template (no INSTALL_DIR required): ${_rel}" ;;
                *) audit_warn "Missing @@INSTALL_DIR@@: ${_rel}" ;;
            esac
        fi

        for _ref in dashboard.sh diagnostics.sh about.sh static/; do
            if grep -q "$_ref" "$_tpl" 2>/dev/null; then
                case "$_ref" in
                    static/)
                        [ -d "${AUDIT_ROOT}/static" ] && audit_pass "Static reference OK: ${_rel}"
                        ;;
                    *)
                        _target="${AUDIT_ROOT}/cgi-bin/${_ref}"
                        if [ -f "$_target" ]; then
                            audit_pass "References existing ${_ref}: ${_rel}"
                        else
                            audit_fail "References missing ${_ref}: ${_rel}"
                        fi
                        ;;
                esac
            fi
        done

        case "$_rel" in
            installer/templates/apache/*)
                grep -q '@@GLINT_APACHE_API_REWRITE_RULES@@' "$_tpl" 2>/dev/null \
                    && audit_pass "Shared Apache API routes: ${_rel}" \
                    || audit_fail "Missing @@GLINT_APACHE_API_REWRITE_RULES@@: ${_rel}"
                grep -q '@@APACHE_ACCESS_BLOCK@@' "$_tpl" 2>/dev/null \
                    && audit_pass "Apache access block placeholder: ${_rel}" \
                    || audit_fail "Missing @@APACHE_ACCESS_BLOCK@@: ${_rel}"
                if grep -q 'Require all granted@@HTTP_AUTH' "$_tpl" 2>/dev/null; then
                    audit_fail "Auth appended beside Require all granted (bypass): ${_rel}"
                fi
                ;;
            installer/templates/lighttpd/95-*)
                grep -q '@@GLINT_LIGHTTPD_API_REWRITE_RULES@@' "$_tpl" 2>/dev/null \
                    && audit_pass "Shared Lighttpd API routes: ${_rel}" \
                    || audit_fail "Missing @@GLINT_LIGHTTPD_API_REWRITE_RULES@@: ${_rel}"
                ;;
            installer/templates/nginx/*)
                grep -q '@@GLINT_NGINX_API_LOCATIONS@@' "$_tpl" 2>/dev/null \
                    && audit_pass "Shared Nginx API routes: ${_rel}" \
                    || audit_fail "Missing @@GLINT_NGINX_API_LOCATIONS@@: ${_rel}"
                ;;
        esac

        _bad=$(grep -oE '@@[A-Z0-9_]+@@' "$_tpl" 2>/dev/null | sort -u \
            | grep -vE '@@(INSTALL_DIR|WEB_USER|HTTP_AUTH_BLOCK|LAN_ONLY_BLOCK|APACHE_ACCESS_BLOCK|CGI_ASSIGN_BLOCK|CGI_BIN_ALIAS_BLOCK|APACHE_CGI_ROOT|GLINT_APACHE_API_REWRITE_RULES|GLINT_LIGHTTPD_API_REWRITE_RULES|GLINT_NGINX_API_LOCATIONS)@@' || true)
        if [ -n "$_bad" ]; then
            printf '%s\n' "$_bad" | while IFS= read -r _token; do
                [ -n "$_token" ] || continue
                audit_fail "Unknown template token ${_token} in ${_rel}"
            done
        fi
    done
done

while IFS= read -r _api; do
    [ -n "$_api" ] || continue
    [ -f "${AUDIT_ROOT}/cgi-bin/api/${_api}.sh" ] \
        && audit_pass "API script present: api/${_api}.sh" \
        || audit_fail "API script missing: api/${_api}.sh"
done <<EOF
$(glint_public_api_endpoint_list)
EOF

_tpl_count=$(find "${AUDIT_ROOT}/installer/templates" -name '*.in' 2>/dev/null | wc -l | tr -d ' ')
audit_stat "Config templates" "${_tpl_count:-0}"

if [ "${_tpl_count:-0}" -gt 0 ]; then
    audit_pass "Config template validation complete"
fi

if [ -f "${AUDIT_ROOT}/config/glint-lite.conf" ]; then
    audit_pass "Application config present: config/glint-lite.conf"
else
    audit_fail "Missing application config: config/glint-lite.conf"
fi

audit_check_end
