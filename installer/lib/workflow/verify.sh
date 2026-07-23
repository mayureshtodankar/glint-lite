# Glint Lite installer — installation verification pipeline.

HTTP_VERIFY_TIMEOUT="${HTTP_VERIFY_TIMEOUT:-2}"
HTTP_VERIFY_TOTAL_TIMEOUT="${HTTP_VERIFY_TOTAL_TIMEOUT:-45}"
SERVICE_START_TIMEOUT="${SERVICE_START_TIMEOUT:-3}"

GLINT_HTTP_CODE=""
GLINT_HTTP_FINAL_URL=""
GLINT_HTTP_REDIRECT_URL=""
GLINT_HTTP_HEADERS=""
GLINT_HTTP_BODY=""
GLINT_HTTP_CURL_ERROR=""
GLINT_HTTP_CURL_CMD=""
GLINT_VERIFY_LAST_FAIL=""
GLINT_VERIFY_FAILED=""
GLINT_VERIFY_FAIL="${GLINT_VERIFY_FAIL:-0}"
GLINT_V_CONFIG="${GLINT_V_CONFIG:-1}"
GLINT_V_AUTH="${GLINT_V_AUTH:-1}"
GLINT_AUTH_BYPASS="${GLINT_AUTH_BYPASS:-0}"
GLINT_V_AUTH_SKIPPED="${GLINT_V_AUTH_SKIPPED:-0}"
GLINT_V_AUTH_INCOMPLETE="${GLINT_V_AUTH_INCOMPLETE:-0}"
GLINT_V_UTIL="${GLINT_V_UTIL:-1}"
GLINT_V_APP="${GLINT_V_APP:-1}"
GLINT_V_CONN="${GLINT_V_CONN:-0}"
GLINT_V_DASH=1
GLINT_V_DIAG=1
GLINT_V_ABOUT=1
GLINT_V_STATIC=1
GLINT_V_HEALTH=1
GLINT_V_CGI=1
GLINT_V_CGIEP=1
GLINT_V_CTL=1
GLINT_CGI_OK=1
GLINT_CGI_STATUS_LABEL="N/A"
GLINT_V_APP_SKIPPED=0

print_verify() {
    _label=$1
    _result=$2
    if [ "$_result" -eq 0 ]; then
        success "$_label"
    else
        error "$_label"
    fi
}

print_skip() {
    _label=$1
    _reason=$2

    warn "${_label} SKIPPED"
    [ -n "$_reason" ] && printf '    Reason: %s\n' "$_reason"
}

verification_has_credentials() {
    [ -n "${AUTH_VERIFY_PASSWORD:-}" ]
}

verification_http_auth_enabled() {
    [ "${INSTALL_HTTP_AUTH:-0}" = "1" ]
}

_verify_fail_add() {
    _name=$1
    case "$GLINT_VERIFY_FAILED" in
        *"|${_name}|"*) return 0 ;;
        "") GLINT_VERIFY_FAILED="|${_name}|" ;;
        *) GLINT_VERIFY_FAILED="${GLINT_VERIFY_FAILED}${_name}|" ;;
    esac
}

_verify_subsection() {
    info "$1"
    printf '%s\n' "$2"
}

_verify_cfg_item() {
    _label=$1
    _ok=$2

    if [ "$_ok" -eq 0 ]; then
        print_verify "$_label" 0
    else
        print_verify "$_label" 1
        _verify_fail_add "$_label"
        GLINT_V_CONFIG=1
    fi
}

_installer_journal_since() {
    if [ -n "${INSTALL_START_TIME:-}" ] && [ "$INSTALL_START_TIME" -gt 0 ] 2>/dev/null; then
        if date -r "$INSTALL_START_TIME" '+%Y-%m-%d %H:%M:%S' 2>/dev/null; then
            return 0
        fi
        date -d "@${INSTALL_START_TIME}" '+%Y-%m-%d %H:%M:%S' 2>/dev/null && return 0
    fi
    printf '5 minutes ago'
}

_journalctl_since_install() {
    _unit=$1
    _since=""

    command -v journalctl >/dev/null 2>&1 || return 1
    _since=$(_installer_journal_since)
    journalctl -u "$_unit" --since "$_since" --no-pager 2>/dev/null
}

_record_verify_result() {
    _key=$1
    _ok=$2
    eval "GLINT_V_${_key}=${_ok}"
}

_http_fetch() {
    # Use hf_* names so nested calls do not clobber caller _user/_pass
    # (POSIX sh has no local scope).
    _hf_url=$1
    _hf_user=${2:-}
    _hf_pass=${3:-}
    _tmp=""
    _hdr=""
    _errf=""
    _meta=""
    _curl_rc=0

    GLINT_HTTP_CODE=""
    GLINT_HTTP_FINAL_URL=""
    GLINT_HTTP_REDIRECT_URL=""
    GLINT_HTTP_HEADERS=""
    GLINT_HTTP_BODY=""
    GLINT_HTTP_CURL_EXIT=""
    GLINT_HTTP_CURL_ERROR=""
    GLINT_HTTP_CURL_CMD=""

    if ! command -v curl >/dev/null 2>&1; then
        # Auth verification requires response headers (WWW-Authenticate).
        # wget fallback cannot provide a trustworthy auth check.
        if verification_http_auth_enabled 2>/dev/null; then
            GLINT_HTTP_CURL_EXIT=127
            GLINT_HTTP_CURL_ERROR="curl required for HTTP authentication verification"
            return 1
        fi
        if command -v wget >/dev/null 2>&1; then
            _tmp=$(mktemp /tmp/glint_verify.XXXXXX 2>/dev/null) || return 1
            GLINT_HTTP_CURL_CMD="wget -q -L -O - --timeout=${HTTP_VERIFY_TIMEOUT}"
            if [ -n "$_hf_user" ] && [ -n "$_hf_pass" ]; then
                GLINT_HTTP_CURL_CMD="${GLINT_HTTP_CURL_CMD} --auth-no-challenge --http-user=${_hf_user} --http-password=*** '$_hf_url'"
                wget -q -L -O "$_tmp" --timeout="${HTTP_VERIFY_TIMEOUT}" \
                    --auth-no-challenge --http-user="${_hf_user}" --http-password="${_hf_pass}" \
                    "$_hf_url" 2>/dev/null || GLINT_HTTP_CURL_EXIT=$?
            else
                GLINT_HTTP_CURL_CMD="${GLINT_HTTP_CURL_CMD} '$_hf_url'"
                wget -q -L -O "$_tmp" --timeout="${HTTP_VERIFY_TIMEOUT}" \
                    "$_hf_url" 2>/dev/null || GLINT_HTTP_CURL_EXIT=$?
            fi
            if [ -n "${GLINT_HTTP_CURL_EXIT:-}" ] \
                && [ "$GLINT_HTTP_CURL_EXIT" -ne 0 ] 2>/dev/null; then
                rm -f "$_tmp" 2>/dev/null || true
                return 1
            fi
            if [ -f "$_tmp" ]; then
                GLINT_HTTP_CODE="200"
                GLINT_HTTP_FINAL_URL="$_hf_url"
                GLINT_HTTP_REDIRECT_URL=""
                GLINT_HTTP_BODY=$(cat "$_tmp" 2>/dev/null)
                GLINT_HTTP_CURL_EXIT=0
                rm -f "$_tmp"
                return 0
            fi
            rm -f "$_tmp"
        fi
        GLINT_HTTP_CURL_EXIT=127
        return 1
    fi

    _tmp=$(mktemp /tmp/glint_verify.XXXXXX 2>/dev/null) || return 1
    _hdr=$(mktemp /tmp/glint_hdr.XXXXXX 2>/dev/null) || {
        rm -f "$_tmp"
        return 1
    }
    _errf=$(mktemp /tmp/glint_curl_err.XXXXXX 2>/dev/null) || {
        rm -f "$_tmp" "$_hdr"
        return 1
    }

    if [ -n "$_hf_user" ] && [ -n "$_hf_pass" ]; then
        GLINT_HTTP_CURL_CMD="curl -sS -L --max-time ${HTTP_VERIFY_TIMEOUT} -u '${_hf_user}:***' -D <headers> -o <body> -w '%{http_code} %{url_effective} %{redirect_url}' '$_hf_url'"
        _meta=$(curl -sS -L --max-time "${HTTP_VERIFY_TIMEOUT}" \
            -u "${_hf_user}:${_hf_pass}" \
            -D "$_hdr" \
            -o "$_tmp" \
            -w '%{http_code} %{url_effective} %{redirect_url}' \
            "$_hf_url" 2>"$_errf") || _curl_rc=$?
    else
        GLINT_HTTP_CURL_CMD="curl -sS -L --max-time ${HTTP_VERIFY_TIMEOUT} -D <headers> -o <body> -w '%{http_code} %{url_effective} %{redirect_url}' '$_hf_url'"
        _meta=$(curl -sS -L --max-time "${HTTP_VERIFY_TIMEOUT}" \
            -D "$_hdr" \
            -o "$_tmp" \
            -w '%{http_code} %{url_effective} %{redirect_url}' \
            "$_hf_url" 2>"$_errf") || _curl_rc=$?
    fi

    GLINT_HTTP_CURL_ERROR=$(tr '\n' ' ' < "$_errf" 2>/dev/null \
        | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    rm -f "$_errf"

    GLINT_HTTP_HEADERS=$(cat "$_hdr" 2>/dev/null)
    GLINT_HTTP_BODY=$(cat "$_tmp" 2>/dev/null)
    rm -f "$_tmp" "$_hdr"

    if [ -n "$_meta" ]; then
        GLINT_HTTP_CODE=$(printf '%s' "$_meta" | awk '{ print $1 }')
        GLINT_HTTP_FINAL_URL=$(printf '%s' "$_meta" | awk '{ print $2 }')
        GLINT_HTTP_REDIRECT_URL=$(printf '%s' "$_meta" | awk '{ print $3 }')
    fi

    if [ "${_curl_rc:-0}" -ne 0 ]; then
        GLINT_HTTP_CURL_EXIT="$_curl_rc"
        return 1
    fi

    if [ -z "$_meta" ]; then
        GLINT_HTTP_CURL_EXIT=1
        return 1
    fi

    GLINT_HTTP_CURL_EXIT=0
    GLINT_HTTP_CURL_ERROR=""
    return 0
}

_response_is_cgi_source() {
    if printf '%s' "${GLINT_HTTP_BODY:-}" | grep -Fq '#!/bin/sh'; then
        return 0
    fi
    if printf '%s' "${GLINT_HTTP_BODY:-}" | grep -Fq 'GLINT_ROOT='; then
        return 0
    fi
    return 1
}

verify_curl_result() {
    _expected=$1

    [ "${GLINT_HTTP_CURL_EXIT:-0}" -eq 0 ] 2>/dev/null \
        && [ -n "${GLINT_HTTP_CODE:-}" ] \
        && [ "${GLINT_HTTP_CODE}" = "$_expected" ]
}

_response_has_www_authenticate() {
    printf '%s' "${GLINT_HTTP_HEADERS:-}" | grep -Eiq '^WWW-Authenticate:'
}

# Auth challenge must be HTTP 401 with WWW-Authenticate.
verify_auth_challenge_result() {
    verify_curl_result 401 || return 1
    _response_has_www_authenticate
}

_verify_print_curl_command() {
    [ -n "${GLINT_HTTP_CURL_CMD:-}" ] || return 0
    info "curl command:"
    printf '    %s\n' "$GLINT_HTTP_CURL_CMD"
}

_verify_print_response_details() {
    _url=$1

    if [ -n "$GLINT_HTTP_FINAL_URL" ] \
        && [ "$GLINT_HTTP_FINAL_URL" != "$_url" ]; then
        printf '    Final URL  : %s\n' "$GLINT_HTTP_FINAL_URL"
    fi
    if [ -n "$GLINT_HTTP_REDIRECT_URL" ] \
        && [ "$GLINT_HTTP_REDIRECT_URL" != "$_url" ] \
        && [ "$GLINT_HTTP_REDIRECT_URL" != "$GLINT_HTTP_FINAL_URL" ]; then
        printf '    Redirect   : %s\n' "$GLINT_HTTP_REDIRECT_URL"
    fi
    if [ -n "${GLINT_HTTP_HEADERS:-}" ]; then
        printf '    Response headers (first lines):\n'
        printf '%s\n' "$GLINT_HTTP_HEADERS" | head -8 | sed 's/^/      /'
    fi
    if [ -n "${GLINT_HTTP_BODY:-}" ]; then
        printf '    Response body (first lines):\n'
        printf '%s\n' "$GLINT_HTTP_BODY" | head -5 | sed 's/^/      /'
    fi
}

_verify_print_connection_failure() {
    _label=$1
    _url=$2

    error "$_label"
    error "Connection failed"
    printf '    URL           : %s\n' "$_url"
    printf '    curl exit code: %s\n' "${GLINT_HTTP_CURL_EXIT:-unknown}"
    if [ -n "${GLINT_HTTP_CURL_ERROR:-}" ]; then
        printf '    stderr:\n'
        printf '%s\n' "$GLINT_HTTP_CURL_ERROR" | sed 's/^/      /'
    fi
    _verify_print_curl_command
    log_msg "${_label}: connection failed (curl exit ${GLINT_HTTP_CURL_EXIT:-?})"
}

_verify_print_auth_bypass_failure() {
    _label=$1
    _url=$2
    _fix=$3

    GLINT_AUTH_BYPASS=1
    GLINT_V_AUTH=1
    GLINT_VERIFY_FAIL=1
    error "$_label"
    error "Authentication bypass detected"
    printf '    URL        : %s\n' "$_url"
    printf '    Expected   : HTTP 401 (unauthenticated)\n'
    printf '    Received   : HTTP %s\n' "${GLINT_HTTP_CODE}"
    _verify_print_response_details "$_url"
    if _response_is_cgi_source; then
        info "Diagnosis: CGI response looks like raw shell source"
    fi
    info "Suggested fix: $_fix"
    _verify_print_curl_command
    log_msg "${_label}: authentication bypass detected (HTTP ${GLINT_HTTP_CODE})"
}

_http_status_text() {
    case "$1" in
        200) printf 'OK' ;;
        401) printf 'Unauthorized' ;;
        403) printf 'Forbidden' ;;
        404) printf 'Not Found' ;;
        500) printf 'Internal Server Error' ;;
        503) printf 'Service Unavailable' ;;
        *) printf 'HTTP %s' "${1:-unknown}" ;;
    esac
}

_verify_print_status_recommendations() {
    _code=$1
    _fallback=$2

    case "$_code" in
        403)
            info "Suggested checks for HTTP 403:"
            info "  - Directory permissions"
            info "  - Require directives"
            info "  - Options +ExecCGI"
            info "  - CGI handler"
            info "  - Filesystem permissions"
            if type backend_http_status_hints >/dev/null 2>&1; then
                backend_http_status_hints "$_code"
            elif type paths_selected_cgi_symlink >/dev/null 2>&1; then
                info "  - CGI symlink: $(paths_selected_cgi_symlink)"
            fi
            ;;
        404)
            info "Suggested checks for HTTP 404:"
            info "  - Alias"
            info "  - ScriptAlias"
            info "  - Rewrite rules"
            info "  - URL mapping"
            ;;
        500)
            info "Suggested checks for HTTP 500:"
            info "  - CGI execution"
            info "  - Shell interpreter"
            info "  - File permissions"
            info "  - Web server error log"
            ;;
        503)
            info "Suggested checks for HTTP 503:"
            info "  - Web server availability"
            info "  - Service status"
            if type backend_http_status_hints >/dev/null 2>&1; then
                backend_http_status_hints "$_code"
            fi
            ;;
        *)
            info "Suggested fix: $_fallback"
            ;;
    esac
}

_verify_print_http_failure() {
    _label=$1
    _url=$2
    _expected=$3
    _fix=$4
    _kind=$5

    error "$_label"
    case "$_kind" in
        auth)
            error "Authentication verification failed"
            ;;
        app)
            error "Application verification failed"
            ;;
        config)
            error "Configuration verification failed"
            ;;
    esac
    printf '    URL        : %s\n' "$_url"
    printf '    Expected   : HTTP %s\n' "$_expected"
    printf '    Received   : HTTP %s' "${GLINT_HTTP_CODE:-unknown}"
    if [ -n "${GLINT_HTTP_CODE:-}" ]; then
        printf ' %s' "$(_http_status_text "$GLINT_HTTP_CODE")"
    fi
    printf '\n'
    _verify_print_response_details "$_url"
    if _response_is_cgi_source; then
        info "Diagnosis: CGI response looks like raw shell source"
    fi
    if [ "${GLINT_HTTP_CODE:-}" = "500" ] && [ "$SELECTED_WS" = "lighttpd" ]; then
        if _journalctl_since_install lighttpd >/dev/null 2>&1; then
            warn "Lighttpd log entries since installer start:"
            _journalctl_since_install lighttpd | sed 's/^/      /' || true
        fi
    fi
    _verify_print_status_recommendations "${GLINT_HTTP_CODE:-}" "$_fix"
    _verify_print_curl_command
    log_msg "${_label} verification failed (expected HTTP ${_expected}, got ${GLINT_HTTP_CODE:-unknown})"
}

_verify_record_failure_kind() {
    _kind=$1

    case "$_kind" in
        connection)
            GLINT_V_CONN=1
            GLINT_VERIFY_LAST_FAIL=connection
            ;;
        auth)
            GLINT_V_AUTH=1
            GLINT_VERIFY_LAST_FAIL=auth
            ;;
        app)
            GLINT_V_APP=1
            GLINT_VERIFY_LAST_FAIL=http
            ;;
        config)
            GLINT_V_CONFIG=1
            GLINT_VERIFY_LAST_FAIL=http
            ;;
    esac
}

verify_http_endpoint() {
    # Use vh_* names so nested calls do not clobber caller _user/_pass
    # (POSIX sh has no local scope).
    _vh_label=$1
    _vh_key=$2
    _vh_url=$3
    _vh_user=$4
    _vh_pass=$5
    _vh_expected=$6
    _vh_immediate=$7
    _vh_deadline=$8
    _vh_fix=$9
    _vh_kind=${10:-app}
    _ok=1
    _fetch_ok=0
    _now=0

    GLINT_VERIFY_LAST_FAIL=""

    if [ "$_vh_immediate" -eq 1 ]; then
        if _http_fetch "$_vh_url" "" ""; then
            _fetch_ok=1
            if [ "$_vh_expected" = "401" ]; then
                if verify_auth_challenge_result; then
                    _ok=0
                fi
            elif verify_curl_result "$_vh_expected"; then
                _ok=0
            fi
        fi
    else
        while :; do
            if _http_fetch "$_vh_url" "$_vh_user" "$_vh_pass"; then
                _fetch_ok=1
                if [ "$_vh_expected" = "401" ]; then
                    if verify_auth_challenge_result; then
                        _ok=0
                        break
                    fi
                elif verify_curl_result "$_vh_expected"; then
                    # HTTP 200 with raw CGI source means scripts were served
                    # as static files (missing cgi.assign for .sh).
                    if [ "$_vh_expected" = "200" ] && _response_is_cgi_source; then
                        _ok=1
                    else
                        _ok=0
                        break
                    fi
                fi
            fi
            _now=$(date +%s 2>/dev/null || printf '0')
            if [ "$_vh_deadline" -gt 0 ] 2>/dev/null \
                && [ "$_now" -ge "$_vh_deadline" ] 2>/dev/null; then
                break
            fi
            poll_sleep
        done
    fi

    if [ "$_ok" -eq 0 ]; then
        print_verify "$_vh_label" 0
        log_msg "${_vh_label} verification passed (HTTP ${GLINT_HTTP_CODE})"
        _record_verify_result "$_vh_key" 0
        if [ "$_vh_key" = "CGI" ]; then
            GLINT_CGI_STATUS_LABEL="PASS"
        fi
        return 0
    fi

    print_verify "$_vh_label" 1
    _verify_fail_add "$_vh_label"
    if [ "$_vh_key" = "CGI" ]; then
        if [ "$_vh_expected" = "200" ] && _response_is_cgi_source; then
            GLINT_CGI_STATUS_LABEL="FAIL (raw CGI source)"
        elif [ -n "${GLINT_HTTP_CODE:-}" ]; then
            GLINT_CGI_STATUS_LABEL="FAIL (${GLINT_HTTP_CODE} $(_http_status_text "$GLINT_HTTP_CODE"))"
        else
            GLINT_CGI_STATUS_LABEL="FAIL"
        fi
    fi

    if [ "$_fetch_ok" -eq 0 ] \
        || [ "${GLINT_HTTP_CURL_EXIT:-0}" -ne 0 ] 2>/dev/null; then
        _verify_print_connection_failure "$_vh_label" "$_vh_url"
        _verify_record_failure_kind connection
    elif [ "$_vh_expected" = "401" ] && [ "${GLINT_HTTP_CODE:-}" = "401" ] \
        && ! _response_has_www_authenticate; then
        error "$_vh_label"
        error "Authentication challenge missing WWW-Authenticate header"
        printf '    URL        : %s\n' "$_vh_url"
        printf '    Expected   : HTTP 401 with WWW-Authenticate\n'
        printf '    Received   : HTTP 401 without challenge header\n'
        _verify_print_response_details "$_vh_url"
        info "Suggested fix: $_vh_fix"
        _verify_print_curl_command
        _verify_record_failure_kind auth
        GLINT_V_AUTH=1
    elif [ "$_vh_expected" = "200" ] && [ "${GLINT_HTTP_CODE:-}" = "200" ] \
        && _response_is_cgi_source; then
        _verify_print_http_failure "$_vh_label" "$_vh_url" "$_vh_expected" \
            "ensure CGI handler maps .sh scripts (must not be served as static files)" \
            "$_vh_kind"
        _verify_record_failure_kind "$_vh_kind"
    elif [ "$_vh_expected" = "401" ] && [ "${GLINT_HTTP_CODE:-}" = "200" ]; then
        _verify_print_auth_bypass_failure "$_vh_label" "$_vh_url" "$_vh_fix"
        _verify_record_failure_kind auth
    elif [ "$_vh_kind" = "auth" ] || [ "$_vh_expected" = "401" ]; then
        _verify_print_http_failure "$_vh_label" "$_vh_url" "$_vh_expected" "$_vh_fix" auth
        _verify_record_failure_kind auth
    else
        _verify_print_http_failure "$_vh_label" "$_vh_url" "$_vh_expected" "$_vh_fix" "$_vh_kind"
        _verify_record_failure_kind "$_vh_kind"
    fi

    _record_verify_result "$_vh_key" 1
    return 1
}

verify_unauthenticated_endpoint() {
    verify_http_endpoint "$1" "$2" "$3" "" "" "$4" 1 "$5" "$6" auth
}

verify_authenticated_endpoint() {
    verify_http_endpoint "$1" "$2" "$3" "$4" "$5" "$6" 0 "$7" "$8" auth
}

_about_requires_auth() {
    _url=$1

    _http_fetch "$_url" "" "" || return 1
    [ "${GLINT_HTTP_CODE:-}" = "401" ]
}

_verify_api_label() {
    case "$1" in
        health) printf 'Health API' ;;
        services) printf 'Services API' ;;
        storage) printf 'Storage API' ;;
        system) printf 'System API' ;;
        *) printf 'API %s' "$1" ;;
    esac
}

_verify_api_key() {
    printf '%s' "$1" | tr '[:lower:]' '[:upper:]'
}

_verify_public_api_endpoints() {
    # Unique names: POSIX sh has no locals; must not clobber caller _user/_pass/_fail.
    _vap_base=$1
    _vap_deadline=$2
    _vap_fix=$3
    _vap_mode=$4
    _vap_user=$5
    _vap_pass=$6
    _vap_fail=0
    _vap_ep=""
    _vap_label=""
    _vap_key=""
    _vap_url=""

    while IFS= read -r _vap_ep; do
        [ -n "$_vap_ep" ] || continue
        _vap_label=$(_verify_api_label "$_vap_ep")
        _vap_key=$(_verify_api_key "$_vap_ep")
        _vap_url="${_vap_base}$(glint_public_api_url_path "$_vap_ep")"

        case "$_vap_mode" in
            unauth)
                verify_unauthenticated_endpoint \
                    "${_vap_label} (401 without credentials)" "A${_vap_key}401" \
                    "$_vap_url" "401" "$_vap_deadline" "$_vap_fix" \
                    || _vap_fail=$((_vap_fail + 1))
                ;;
            auth)
                verify_authenticated_endpoint \
                    "${_vap_label} (200 with credentials)" "A${_vap_key}200" \
                    "$_vap_url" "$_vap_user" "$_vap_pass" "200" "$_vap_deadline" "$_vap_fix" \
                    || _vap_fail=$((_vap_fail + 1))
                ;;
            app)
                verify_http_endpoint "$_vap_label" "$_vap_key" "$_vap_url" \
                    "" "" "200" 0 "$_vap_deadline" "$_vap_fix" app \
                    || _vap_fail=$((_vap_fail + 1))
                ;;
            skip)
                print_skip "$_vap_label" "$_vap_fix"
                ;;
        esac
    done <<EOF
$(glint_public_api_endpoint_list)
EOF

    return "$_vap_fail"
}

_verify_configuration_section() {
    # Unique names: must not clobber caller credentials or fail accumulator.
    _vcs_base=$1
    _vcs_deadline=$2
    _vcs_html_fix=$3
    _vcs_css_fix=$4
    _vcs_user=$5
    _vcs_pass=$6
    _vcs_fail=0

    GLINT_V_CONFIG=0
    _verify_subsection "Configuration" "-------------"

    if [ "${GLINT_CFG_RENDERED:-1}" -eq 0 ] \
        || [ "${GLINT_TEMPLATE_RENDERED:-0}" -eq 1 ]; then
        _verify_cfg_item "Configuration rendered" 0
    else
        _verify_cfg_item "Configuration rendered" 1
    fi

    if [ "${GLINT_CFG_INSTALLED:-1}" -eq 0 ]; then
        _verify_cfg_item "Configuration installed" 0
    elif [ -n "$CONFIG_PATH" ] && [ -f "$CONFIG_PATH" ]; then
        _verify_cfg_item "Configuration installed" 0
    else
        _verify_cfg_item "Configuration installed" 1
    fi

    if [ "${GLINT_CFG_RELOAD:-1}" -eq 0 ] || [ "${GLINT_RELOAD_OK:-0}" -eq 1 ]; then
        _verify_cfg_item "Web server reloaded" 0
    else
        _verify_cfg_item "Web server reloaded" 1
    fi

    if [ "${GLINT_CFG_EFFECTIVE:-1}" -eq 0 ]; then
        _verify_cfg_item "Effective configuration detected" 0
    else
        _verify_cfg_item "Effective configuration detected" 1
    fi

    # Syntax and required modules are verified once in the linear pipeline.

    if [ "${GLINT_LIGHTTPD_WARN_PENDING:-0}" -eq 1 ]; then
        if lighttpd_should_suppress_authn_file_warning; then
            log_msg "Suppressed Lighttpd mod_authn_file compatibility warning"
        else
            warn "Lighttpd reported warnings"
            printf '%s\n' "$GLINT_LIGHTTPD_VALIDATE_WARNINGS" | sed 's/^/    /'
        fi
    fi

    if verification_http_auth_enabled; then
        if verification_has_credentials; then
            if verify_http_endpoint "CGI execution" "CGI" "${_vcs_base}/glint/" \
                "$_vcs_user" "$_vcs_pass" "200" 0 "$_vcs_deadline" "$_vcs_html_fix" app; then
                GLINT_CGI_OK=0
            elif [ "${GLINT_VERIFY_LAST_FAIL:-}" = "connection" ]; then
                _vcs_fail=$((_vcs_fail + 1))
            else
                GLINT_CGI_OK=1
                _vcs_fail=$((_vcs_fail + 1))
            fi
            # Static assets are behind the same Basic auth Directory block.
            if verify_http_endpoint "Static CSS" "STATIC_CSS" \
                "${_vcs_base}/glint/static/style.css" "$_vcs_user" "$_vcs_pass" "200" 0 \
                "$_vcs_deadline" "$_vcs_css_fix" config; then
                :
            elif [ "${GLINT_VERIFY_LAST_FAIL:-}" = "connection" ]; then
                _vcs_fail=$((_vcs_fail + 1))
            else
                _vcs_fail=$((_vcs_fail + 1))
            fi

            if verify_http_endpoint "Static JavaScript" "STATIC_JS" \
                "${_vcs_base}/glint/static/app.js" "$_vcs_user" "$_vcs_pass" "200" 0 \
                "$_vcs_deadline" "$_vcs_css_fix" config; then
                :
            elif [ "${GLINT_VERIFY_LAST_FAIL:-}" = "connection" ]; then
                _vcs_fail=$((_vcs_fail + 1))
            else
                _vcs_fail=$((_vcs_fail + 1))
            fi

            if verify_http_endpoint "Logo" "LOGO" \
                "${_vcs_base}/glint/static/assets/logo/logo.png" "$_vcs_user" "$_vcs_pass" "200" 0 \
                "$_vcs_deadline" "$_vcs_css_fix" config; then
                :
            elif [ "${GLINT_VERIFY_LAST_FAIL:-}" = "connection" ]; then
                _vcs_fail=$((_vcs_fail + 1))
            else
                _vcs_fail=$((_vcs_fail + 1))
            fi
        else
            # Existing htpasswd reused (upgrade/repair): password not in memory.
            # HTTP 401 proves routing + auth; CGI body is verified in auth section
            # only when AUTH_VERIFY_PASSWORD is available.
            if verify_http_endpoint "CGI execution" "CGI" "${_vcs_base}/glint/" \
                "" "" "401" 0 "$_vcs_deadline" \
                "auth is enabled; provide credentials or reconfigure --auth to verify CGI body" \
                config; then
                GLINT_CGI_OK=0
                GLINT_CGI_STATUS_LABEL="PASS (401 auth required)"
                warn "Authenticated CGI body not verified (installer password unavailable)"
                log_msg "CGI verify: 401 without credentials (auth active, password not in session)"
            elif [ "${GLINT_VERIFY_LAST_FAIL:-}" = "connection" ]; then
                _vcs_fail=$((_vcs_fail + 1))
            else
                GLINT_CGI_OK=1
                _vcs_fail=$((_vcs_fail + 1))
            fi

            if verify_http_endpoint "Static CSS" "STATIC_CSS" \
                "${_vcs_base}/glint/static/style.css" "" "" "401" 0 \
                "$_vcs_deadline" "$_vcs_css_fix" config; then
                :
            elif [ "${GLINT_VERIFY_LAST_FAIL:-}" = "connection" ]; then
                _vcs_fail=$((_vcs_fail + 1))
            else
                _vcs_fail=$((_vcs_fail + 1))
            fi

            if verify_http_endpoint "Static JavaScript" "STATIC_JS" \
                "${_vcs_base}/glint/static/app.js" "" "" "401" 0 \
                "$_vcs_deadline" "$_vcs_css_fix" config; then
                :
            elif [ "${GLINT_VERIFY_LAST_FAIL:-}" = "connection" ]; then
                _vcs_fail=$((_vcs_fail + 1))
            else
                _vcs_fail=$((_vcs_fail + 1))
            fi

            if verify_http_endpoint "Logo" "LOGO" \
                "${_vcs_base}/glint/static/assets/logo/logo.png" "" "" "401" 0 \
                "$_vcs_deadline" "$_vcs_css_fix" config; then
                :
            elif [ "${GLINT_VERIFY_LAST_FAIL:-}" = "connection" ]; then
                _vcs_fail=$((_vcs_fail + 1))
            else
                _vcs_fail=$((_vcs_fail + 1))
            fi
        fi
    else
        if verify_http_endpoint "CGI execution" "CGI" "${_vcs_base}/glint/" \
            "" "" "200" 0 "$_vcs_deadline" "$_vcs_html_fix" app; then
            GLINT_CGI_OK=0
        elif [ "${GLINT_VERIFY_LAST_FAIL:-}" = "connection" ]; then
            _vcs_fail=$((_vcs_fail + 1))
        else
            GLINT_CGI_OK=1
            _vcs_fail=$((_vcs_fail + 1))
        fi

        if verify_http_endpoint "Static CSS" "STATIC_CSS" \
            "${_vcs_base}/glint/static/style.css" "" "" "200" 0 "$_vcs_deadline" "$_vcs_css_fix" config; then
            :
        elif [ "${GLINT_VERIFY_LAST_FAIL:-}" = "connection" ]; then
            _vcs_fail=$((_vcs_fail + 1))
        else
            _vcs_fail=$((_vcs_fail + 1))
        fi

        if verify_http_endpoint "Static JavaScript" "STATIC_JS" \
            "${_vcs_base}/glint/static/app.js" "" "" "200" 0 "$_vcs_deadline" "$_vcs_css_fix" config; then
            :
        elif [ "${GLINT_VERIFY_LAST_FAIL:-}" = "connection" ]; then
            _vcs_fail=$((_vcs_fail + 1))
        else
            _vcs_fail=$((_vcs_fail + 1))
        fi

        if verify_http_endpoint "Logo" "LOGO" \
            "${_vcs_base}/glint/static/assets/logo/logo.png" "" "" "200" 0 "$_vcs_deadline" "$_vcs_css_fix" config; then
            :
        elif [ "${GLINT_VERIFY_LAST_FAIL:-}" = "connection" ]; then
            _vcs_fail=$((_vcs_fail + 1))
        else
            _vcs_fail=$((_vcs_fail + 1))
        fi
    fi

    if [ "$_vcs_fail" -ne 0 ] && [ "${GLINT_V_CONN:-0}" -eq 0 ]; then
        GLINT_V_CONFIG=1
    fi
    return "$_vcs_fail"
}

_verify_authentication_section() {
    # Unique names: nested helpers must not clobber credentials or fail count.
    _vas_base=$1
    _vas_deadline=$2
    _vas_html_fix=$3
    _vas_json_fix=$4
    _vas_auth_fix=$5
    _vas_user=""
    _vas_pass=""
    _vas_fail=0

    _verify_subsection "Authentication" "--------------"
    info "Authentication : Enabled"

    if verification_has_credentials; then
        _vas_user="${AUTH_USERNAME:-admin}"
        _vas_pass="$AUTH_VERIFY_PASSWORD"
    fi

    verify_unauthenticated_endpoint "Dashboard (401 without credentials)" "D401" \
        "${_vas_base}/glint/" "401" "$_vas_deadline" "$_vas_auth_fix" \
        || { _vas_fail=$((_vas_fail + 1)); GLINT_V_AUTH=1; }

    verify_unauthenticated_endpoint "Diagnostics (401 without credentials)" "DI401" \
        "${_vas_base}/glint/diagnostics" "401" "$_vas_deadline" "$_vas_auth_fix" \
        || { _vas_fail=$((_vas_fail + 1)); GLINT_V_AUTH=1; }

    _verify_public_api_endpoints "$_vas_base" "$_vas_deadline" "$_vas_auth_fix" unauth "" "" \
        || { _vas_fail=$((_vas_fail + 1)); GLINT_V_AUTH=1; }

    verify_unauthenticated_endpoint "Health API script (401 without credentials)" "HS401" \
        "${_vas_base}/glint/api/health.sh" "401" "$_vas_deadline" "$_vas_auth_fix" \
        || { _vas_fail=$((_vas_fail + 1)); GLINT_V_AUTH=1; }

    if _about_requires_auth "${_vas_base}/glint/about"; then
        verify_unauthenticated_endpoint "About (401 without credentials)" "A401" \
            "${_vas_base}/glint/about" "401" "$_vas_deadline" "$_vas_auth_fix" \
            || { _vas_fail=$((_vas_fail + 1)); GLINT_V_AUTH=1; }
    fi

    if verification_has_credentials; then
        # Re-read in case a nested helper clobbered names (defense in depth).
        _vas_user="${AUTH_USERNAME:-admin}"
        _vas_pass="$AUTH_VERIFY_PASSWORD"

        verify_authenticated_endpoint "Dashboard (200 with credentials)" "D200" \
            "${_vas_base}/glint/" "$_vas_user" "$_vas_pass" "200" "$_vas_deadline" "$_vas_html_fix" \
            || { _vas_fail=$((_vas_fail + 1)); GLINT_V_AUTH=1; }

        verify_authenticated_endpoint "Diagnostics (200 with credentials)" "DI200" \
            "${_vas_base}/glint/diagnostics" "$_vas_user" "$_vas_pass" "200" "$_vas_deadline" "$_vas_html_fix" \
            || { _vas_fail=$((_vas_fail + 1)); GLINT_V_AUTH=1; }

        verify_authenticated_endpoint "About (200 with credentials)" "A200" \
            "${_vas_base}/glint/about" "$_vas_user" "$_vas_pass" "200" "$_vas_deadline" "$_vas_html_fix" \
            || { _vas_fail=$((_vas_fail + 1)); GLINT_V_AUTH=1; }

        _verify_public_api_endpoints "$_vas_base" "$_vas_deadline" "$_vas_json_fix" auth \
            "$_vas_user" "$_vas_pass" \
            || { _vas_fail=$((_vas_fail + 1)); GLINT_V_AUTH=1; }

        verify_authenticated_endpoint "Health API script (200 with credentials)" "HS200" \
            "${_vas_base}/glint/api/health.sh" "$_vas_user" "$_vas_pass" "200" \
            "$_vas_deadline" "$_vas_json_fix" \
            || { _vas_fail=$((_vas_fail + 1)); GLINT_V_AUTH=1; }

    else
        warn "Skipping authenticated endpoint checks (installer credentials unavailable)"
        log_msg "Authenticated HTTP checks skipped: no installer credentials"
        # Auth enabled requires HTTP 200 with credentials — incomplete without password.
        GLINT_V_AUTH_INCOMPLETE=1
    fi

    if [ "$_vas_fail" -ne 0 ]; then
        GLINT_V_AUTH=1
    else
        # Challenge OK (and authenticated checks OK if credentials present).
        # INCOMPLETE is tracked separately when password is unavailable.
        GLINT_V_AUTH=0
    fi
    return "$_vas_fail"
}

_verify_application_section() {
    _base=$1
    _deadline=$2
    _html_fix=$3
    _json_fix=$4
    _fail=0

    GLINT_V_APP=0
    _verify_subsection "Application" "-----------"

    verify_http_endpoint "Dashboard" "DASH" "${_base}/glint/" \
        "" "" "200" 0 "$_deadline" "$_html_fix" app \
        || _fail=$((_fail + 1))

    verify_http_endpoint "Diagnostics" "DIAG" "${_base}/glint/diagnostics" \
        "" "" "200" 0 "$_deadline" "$_html_fix" app \
        || _fail=$((_fail + 1))

    verify_http_endpoint "About" "ABOUT" "${_base}/glint/about" \
        "" "" "200" 0 "$_deadline" "$_html_fix" app \
        || _fail=$((_fail + 1))

    _verify_public_api_endpoints "$_base" "$_deadline" "$_json_fix" app "" "" \
        || _fail=$((_fail + 1))

    verify_http_endpoint "Health API script" "HEALTH_SH" "${_base}/glint/api/health.sh" \
        "" "" "200" 0 "$_deadline" "$_json_fix" app \
        || _fail=$((_fail + 1))

    if [ "$_fail" -ne 0 ]; then
        GLINT_V_APP=1
    fi
    return "$_fail"
}

_verify_authentication_skipped_section() {
    _reason=$1

    # Skipped must never look like PASS in the summary.
    GLINT_V_AUTH_SKIPPED=1
    GLINT_V_AUTH=1
    _verify_subsection "Authentication" "--------------"
    print_skip "Authentication checks" "$_reason"
    _verify_fail_add "Authentication (skipped)"
    return 0
}

_verify_application_skipped_section() {
    _reason=$1

    GLINT_V_APP=0
    GLINT_V_APP_SKIPPED=1
    _verify_subsection "Application" "-----------"
    print_skip "Dashboard" "$_reason"
    print_skip "Diagnostics" "$_reason"
    print_skip "About" "$_reason"
    _verify_public_api_endpoints "" 0 "$_reason" skip "" ""
    print_skip "Health API script" "$_reason"
    return 0
}

_verify_utilities_section() {
    _vutil_fail=0

    _verify_subsection "Utilities" "---------"

    if [ -x /usr/bin/glintctl ]; then
        print_verify "glintctl" 0
        GLINT_V_CTL=0
    else
        print_verify "glintctl" 1
        GLINT_V_CTL=1
        _verify_fail_add "glintctl"
        _vutil_fail=$((_vutil_fail + 1))
    fi

    if [ "$_vutil_fail" -eq 0 ]; then
        GLINT_V_UTIL=0
    else
        GLINT_V_UTIL=1
    fi
    return "$_vutil_fail"
}

_verify_print_overall_summary() {
    _cfg_label="PASS"
    _conn_label="PASS"
    _auth_label="PASS"
    _cgi_label="${GLINT_CGI_STATUS_LABEL:-N/A}"
    _app_label="PASS"
    _util_label="PASS"
    _item=""

    [ "${GLINT_V_CONFIG:-1}" -ne 0 ] && _cfg_label="FAIL"
    [ "${GLINT_V_CONN:-0}" -ne 0 ] && _conn_label="FAIL"
    if verification_http_auth_enabled; then
        if [ "${GLINT_AUTH_BYPASS:-0}" -ne 0 ] || [ "${GLINT_V_AUTH:-1}" -ne 0 ]; then
            if [ "${GLINT_V_AUTH_SKIPPED:-0}" -eq 1 ] && [ "${GLINT_AUTH_BYPASS:-0}" -eq 0 ]; then
                _auth_label="SKIPPED"
            else
                _auth_label="FAIL"
            fi
        elif [ "${GLINT_V_AUTH_INCOMPLETE:-0}" -eq 1 ]; then
            _auth_label="INCOMPLETE"
        fi
    else
        _auth_label="N/A"
    fi
    if [ "${GLINT_V_APP_SKIPPED:-0}" -eq 1 ]; then
        _app_label="SKIPPED"
    elif verification_http_auth_enabled; then
        # With --auth, application URLs are covered by the Authentication section.
        if [ "${GLINT_AUTH_BYPASS:-0}" -ne 0 ] || [ "${GLINT_V_AUTH:-1}" -ne 0 ]; then
            if [ "${GLINT_V_AUTH_SKIPPED:-0}" -eq 1 ]; then
                _app_label="SKIPPED"
            else
                _app_label="FAIL"
            fi
        elif [ "${GLINT_V_AUTH_INCOMPLETE:-0}" -eq 1 ]; then
            _app_label="INCOMPLETE"
        elif [ "${GLINT_CGI_OK:-1}" -ne 0 ]; then
            if [ "${GLINT_V_CONN:-0}" -ne 0 ]; then
                _app_label="N/A"
            else
                _app_label="FAIL"
            fi
        else
            _app_label="PASS"
        fi
    elif [ "${GLINT_V_APP:-1}" -ne 0 ]; then
        if [ "${GLINT_V_CONN:-0}" -ne 0 ] && [ "${GLINT_CGI_OK:-1}" -ne 0 ]; then
            _app_label="N/A"
        else
            _app_label="FAIL"
        fi
    elif [ "${GLINT_CGI_OK:-1}" -ne 0 ]; then
        if [ "${GLINT_V_CONN:-0}" -ne 0 ]; then
            _app_label="N/A"
        else
            _app_label="FAIL"
        fi
    fi
    [ "${GLINT_V_UTIL:-1}" -ne 0 ] && _util_label="FAIL"

    printf '\n'
    info "Verification Summary"
    summary_row "Configuration" "$_cfg_label"
    summary_row "Connection" "$_conn_label"
    if verification_http_auth_enabled; then
        summary_row "Authentication" "$_auth_label"
    fi
    summary_row "CGI" "$_cgi_label"
    summary_row "Application" "$_app_label"
    summary_row "Utilities" "$_util_label"
    printf '\n'
    info "Overall Result"
    if [ "${GLINT_AUTH_BYPASS:-0}" -ne 0 ]; then
        warn "Status: PARTIAL SUCCESS"
        warn "Installation completed, but authentication is not enforced."
        warn "Unauthenticated clients can still reach the dashboard (HTTP 200)."
        warn "Re-run: sudo sh install.sh --auth"
    elif [ "${GLINT_VERIFY_FAIL:-0}" -eq 0 ] \
        && [ "${GLINT_V_AUTH_INCOMPLETE:-0}" -eq 0 ]; then
        success "Status: SUCCESS"
        success "Glint Lite installed successfully."
    elif [ "${GLINT_VERIFY_FAIL:-0}" -eq 0 ] \
        && [ "${GLINT_V_AUTH_INCOMPLETE:-0}" -eq 1 ]; then
        warn "Status: PARTIAL SUCCESS"
        warn "Authentication challenge verified (HTTP 401), but authenticated"
        warn "HTTP 200 checks were skipped (installer password unavailable)."
        warn "Re-run with credentials or: curl -u USER:PASS http://127.0.0.1/glint/"
    else
        warn "Status: PARTIAL SUCCESS"
        warn "Installation completed, but verification failed."
        warn "Manual intervention is required before Glint Lite is ready."
        info "Review the verification results above."
        if [ -n "$GLINT_VERIFY_FAILED" ]; then
            info "Failed checks:"
            printf '%s' "$GLINT_VERIFY_FAILED" | tr '|' '\n' | while IFS= read -r _item; do
                [ -n "$_item" ] || continue
                printf '  • %s\n' "$_item"
            done
        fi
    fi
}

diagnose_cgi_failure() {
    _expected=""
    _svc=""

    section "CGI diagnostics"

    if [ ! -d "${INSTALL_DIR}/lib" ]; then
        warn "Missing lib directory: ${INSTALL_DIR}/lib"
        info "Remediation: re-run install.sh to restore application files"
    fi

    _expected="GLINT_ROOT=\"${INSTALL_DIR}\""
    if [ -f "${INSTALL_DIR}/cgi-bin/dashboard.sh" ]; then
        if ! grep -Fx "$_expected" "${INSTALL_DIR}/cgi-bin/dashboard.sh" >/dev/null 2>&1; then
            warn "Incorrect GLINT_ROOT in dashboard.sh"
            grep '^GLINT_ROOT=' "${INSTALL_DIR}/cgi-bin/dashboard.sh" 2>/dev/null \
                | sed 's/^/    /' || true
            info "Remediation: re-run install.sh to inject the install path into CGI scripts"
        fi
    else
        warn "Missing dashboard CGI: ${INSTALL_DIR}/cgi-bin/dashboard.sh"
    fi

    if [ ! -x "${INSTALL_DIR}/cgi-bin/dashboard.sh" ]; then
        warn "dashboard.sh is not executable"
        info "Remediation: chmod 755 ${INSTALL_DIR}/cgi-bin/*.sh"
    fi

    if [ ! -r "${INSTALL_DIR}/lib/common.sh" ]; then
        warn "Cannot read ${INSTALL_DIR}/lib/common.sh"
        info "Remediation: verify GLINT_ROOT and reinstall application files"
    fi

    # Backend owns layout-specific CGI diagnostics (no OS probes in shared verify).
    if type backend_cgi_diagnostics >/dev/null 2>&1; then
        backend_cgi_diagnostics
    fi

    if printf '%s' "${GLINT_HTTP_BODY:-}" | grep -Fq '#!/bin/sh'; then
        warn "CGI response looks like raw shell source (CGI is not executing)"
        info "Remediation: enable CGI handler and route to Glint cgi-bin"
    fi
}

verify_http() {
    verify_installation
}

# Linear verification pipeline (each check runs once).
# Order: filesystem, permissions, syntax, modules, service, firewall,
#        configuration/assets, CGI, auth/application, utilities.
_verify_filesystem() {
    _fail=0
    _verify_subsection "Filesystem" "----------"
    if [ -d "$INSTALL_DIR" ] && [ -d "${INSTALL_DIR}/cgi-bin" ] \
        && [ -d "${INSTALL_DIR}/static" ] && [ -d "${INSTALL_DIR}/lib" ]; then
        _verify_cfg_item "Install directories present" 0
    else
        _verify_cfg_item "Install directories present" 1
        _fail=$((_fail + 1))
    fi
    if verification_http_auth_enabled; then
        _htpasswd=$(auth_htpasswd_path 2>/dev/null || printf '%s' "${INSTALL_DIR}/config/htpasswd")
        if [ -s "$_htpasswd" ]; then
            _verify_cfg_item "AuthUserFile present" 0
        else
            _verify_cfg_item "AuthUserFile present" 1
            error "Missing ${_htpasswd} (causes Apache AH01620 / HTTP 500)"
            info "Recreate: sudo htpasswd -c ${_htpasswd} admin"
            _vg=$(auth_web_group 2>/dev/null || id -gn "${WEB_USER:-apache}" 2>/dev/null || printf '%s' "${WEB_USER:-apache}")
            info "Then: sudo chown root:${_vg} ${_htpasswd}"
            info "      sudo chmod 640 ${_htpasswd}"
            info "      sudo restorecon -F ${_htpasswd}"
            _fail=$((_fail + 1))
        fi
    fi
    return "$_fail"
}

_verify_permissions() {
    _fail=0
    _verify_subsection "Permissions" "-----------"
    if [ -x "${INSTALL_DIR}/cgi-bin/dashboard.sh" ]; then
        _verify_cfg_item "Dashboard CGI executable" 0
    else
        _verify_cfg_item "Dashboard CGI executable" 1
        _fail=$((_fail + 1))
    fi
    if [ -w "${INSTALL_DIR}/data" ] 2>/dev/null; then
        _verify_cfg_item "Data directory writable" 0
    else
        _verify_cfg_item "Data directory writable" 1
        _fail=$((_fail + 1))
    fi
    return "$_fail"
}

_verify_service_status() {
    _svc=""
    _fail=0

    _verify_subsection "Service Status" "--------------"
    _svc=$(webserver_service_name)
    if [ -n "$_svc" ] && service_is_active "$_svc"; then
        _verify_cfg_item "$(display_webserver_name "$SELECTED_WS") running" 0
    else
        _verify_cfg_item "$(display_webserver_name "$SELECTED_WS") running" 1
        _fail=$((_fail + 1))
    fi
    return "$_fail"
}

_verify_firewall_services() {
    if type backend_verify_firewall >/dev/null 2>&1; then
        if backend_verify_firewall; then
            return 0
        fi
        return 1
    fi
    return 0
}

_verify_webserver_syntax_once() {
    _fail=0

    _verify_subsection "Web Server Syntax" "-----------------"
    case "$SELECTED_WS" in
        lighttpd)
            if lighttpd_validate_config; then
                _verify_cfg_item "Syntax validation" 0
                GLINT_CFG_SYNTAX=0
            else
                _verify_cfg_item "Syntax validation" 1
                lighttpd_report_rejected_directives "$GLINT_LIGHTTPD_VALIDATE_OUTPUT"
                _fail=1
                GLINT_V_CONFIG=1
            fi
            ;;
        *)
            # Use install-time syntax result (already validated during configure).
            if [ "${GLINT_CFG_SYNTAX:-1}" -eq 0 ]; then
                _verify_cfg_item "Syntax validation" 0
            else
                _verify_cfg_item "Syntax validation" 1
                _fail=1
                GLINT_V_CONFIG=1
            fi
            ;;
    esac
    return "$_fail"
}

_verify_required_modules_once() {
    _fail=0

    _verify_subsection "Required Modules" "----------------"
    case "$SELECTED_WS" in
        lighttpd|apache|nginx)
            if type backend_verify_required_modules >/dev/null 2>&1; then
                if backend_verify_required_modules; then
                    _verify_cfg_item "Required modules loaded" 0
                else
                    _verify_cfg_item "Required modules loaded" 1
                    _fail=1
                    GLINT_V_CONFIG=1
                fi
            else
                _verify_cfg_item "Web server modules (install-time)" 0
            fi
            ;;
        *)
            _verify_cfg_item "Web server modules" 0
            ;;
    esac
    return "$_fail"
}

verify_installation() {
    load_install_config
    _base="http://127.0.0.1"
    _vmain_user=""
    _vmain_pass=""
    _deadline=$(( $(date +%s 2>/dev/null || printf '0') + HTTP_VERIFY_TOTAL_TIMEOUT ))
    _vmain_fail=0
    _html_fix="verify CGI execution, web server routing, and permissions for ${INSTALL_DIR}/cgi-bin/"
    _json_fix="verify API URL mapping, CGI execution, and permissions for API scripts"
    _css_fix="verify /glint/static/ alias mapping and permissions on ${INSTALL_DIR}/static/"
    _auth_fix="check HTTP authentication settings and htpasswd configuration"
    _skip_http=0

    GLINT_VERIFY_FAILED=""
    GLINT_V_CONFIG=0
    GLINT_V_AUTH=0
    GLINT_AUTH_BYPASS=0
    GLINT_V_AUTH_SKIPPED=0
    GLINT_V_AUTH_INCOMPLETE=0
    GLINT_V_UTIL=0
    GLINT_V_APP=0
    GLINT_V_CONN=0
    GLINT_CGI_OK=1
    GLINT_CGI_STATUS_LABEL="N/A"
    GLINT_V_APP_SKIPPED=0

    if verification_has_credentials; then
        _vmain_user="${AUTH_USERNAME:-admin}"
        _vmain_pass="$AUTH_VERIFY_PASSWORD"
    fi

    section "Verification"
    log_msg "Starting linear verification pipeline"

    # 1. Filesystem
    _verify_filesystem || _vmain_fail=$((_vmain_fail + $?))

    # 2. Permissions (config file flags reported with HTTP probes below)
    _verify_permissions || _vmain_fail=$((_vmain_fail + $?))

    # 5. Web server syntax (once, before HTTP probes)
    _verify_webserver_syntax_once || {
        _vmain_fail=$((_vmain_fail + $?))
        _skip_http=1
    }

    # 6. Required modules (once)
    _verify_required_modules_once || {
        _vmain_fail=$((_vmain_fail + $?))
        _skip_http=1
    }

    # 7. Service status
    _verify_service_status || _vmain_fail=$((_vmain_fail + $?))

    # 8. Firewalld HTTP/HTTPS services
    _verify_firewall_services || _vmain_fail=$((_vmain_fail + $?))

    # 8. Configuration flags, static assets, and CGI execution
    # 9. Authentication/application endpoints when CGI is healthy
    if [ "$_skip_http" -eq 0 ]; then
        if verification_has_credentials; then
            _vmain_user="${AUTH_USERNAME:-admin}"
            _vmain_pass="$AUTH_VERIFY_PASSWORD"
        fi
        _verify_configuration_section "$_base" "$_deadline" "$_html_fix" "$_css_fix" \
            "$_vmain_user" "$_vmain_pass" || _vmain_fail=$((_vmain_fail + $?))

        if [ "${GLINT_CGI_OK:-1}" -ne 0 ]; then
            if verification_http_auth_enabled; then
                _verify_authentication_skipped_section "CGI execution failed"
            fi
            _verify_application_skipped_section "CGI execution failed"
        elif verification_http_auth_enabled; then
            _verify_authentication_section "$_base" "$_deadline" "$_html_fix" "$_json_fix" \
                "$_auth_fix" || _vmain_fail=$((_vmain_fail + $?))
        else
            _verify_application_section "$_base" "$_deadline" "$_html_fix" "$_json_fix" \
                || _vmain_fail=$((_vmain_fail + $?))
        fi
    fi

    # Utilities (glintctl)
    _verify_utilities_section || _vmain_fail=$((_vmain_fail + $?))

    if [ "$_vmain_fail" -eq 0 ]; then
        GLINT_VERIFY_FAIL=0
        log_msg "Verification completed successfully"
    else
        GLINT_VERIFY_FAIL=$_vmain_fail
        log_msg "Verification result: ${GLINT_VERIFY_FAIL} check(s) failed"
        if type backend_collect_diagnostics >/dev/null 2>&1; then
            backend_collect_diagnostics
        fi
        if [ "${GLINT_CGI_OK:-1}" -ne 0 ] && [ "${GLINT_V_CONN:-0}" -eq 0 ]; then
            diagnose_cgi_failure
        fi
    fi

    if [ "${GLINT_CGI_OK:-1}" -ne 0 ] && [ "${GLINT_V_CONN:-0}" -eq 0 ] \
        && [ "${GLINT_VERIFY_FAIL:-0}" -eq 0 ]; then
        GLINT_VERIFY_FAIL=1
    fi

    # Nested helpers share globals in POSIX sh; section flags are the source of truth.
    # Auth INCOMPLETE alone must not force FAILURE — overall summary uses PARTIAL.
    if [ "${GLINT_V_AUTH:-0}" -ne 0 ] || [ "${GLINT_V_CONFIG:-0}" -ne 0 ] \
        || [ "${GLINT_V_UTIL:-0}" -ne 0 ] || [ "${GLINT_V_CONN:-0}" -ne 0 ] \
        || [ "${GLINT_AUTH_BYPASS:-0}" -ne 0 ] \
        || [ -n "${GLINT_VERIFY_FAILED:-}" ]; then
        if [ "${GLINT_VERIFY_FAIL:-0}" -eq 0 ]; then
            GLINT_VERIFY_FAIL=1
            log_msg "Verification fail count reconciled from section flags"
        fi
    fi
    if verification_http_auth_enabled && [ "${GLINT_V_AUTH:-0}" -eq 0 ] \
        && [ "${GLINT_V_AUTH_INCOMPLETE:-0}" -eq 0 ] \
        && [ "${GLINT_CGI_OK:-1}" -eq 0 ]; then
        # Auth passed and CGI healthy — application is covered by auth checks.
        GLINT_V_APP=0
    fi

    _verify_print_overall_summary
    return 0
}

print_verification_summary() {
    :
}
