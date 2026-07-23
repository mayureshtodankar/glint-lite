# Read-only glintctl doctor — never modifies the system.

glint_doctor_check_runtime() {
    _dir=""
    _web=""
    _owner=""

    glint_maint_section "Runtime"

    if [ -d "${GLINT_ROOT}" ] && [ -d "${GLINT_ROOT}/lib" ] && [ -d "${GLINT_ROOT}/cgi-bin" ]; then
        glint_maint_ok "Installed"
    else
        glint_maint_fail "Installed"
        glint_maint_reason "Install tree incomplete at ${GLINT_ROOT}"
        glint_maint_suggest "Re-run install.sh or: glintctl repair runtime"
    fi

    if [ -r "${GLINT_CONFIG}" ]; then
        glint_maint_ok "Configuration exists"
    else
        glint_maint_fail "Configuration exists"
        glint_maint_reason "Missing ${GLINT_CONFIG}"
        glint_maint_suggest "Restore config from backup or re-run install.sh"
    fi

    if [ -n "${GLINT_VERSION:-}" ]; then
        glint_maint_ok "Runtime version ${GLINT_VERSION}"
    else
        glint_maint_warn "Runtime version unknown"
    fi

    for _dir in cgi-bin lib static config; do
        if [ -d "${GLINT_ROOT}/${_dir}" ]; then
            glint_maint_ok "Directory ${_dir}"
        else
            glint_maint_fail "Directory ${_dir}"
            glint_maint_reason "Missing ${GLINT_ROOT}/${_dir}"
            glint_maint_suggest "glintctl repair runtime"
        fi
    done

    if [ -d "${GLINT_DATA}" ]; then
        glint_maint_ok "Directory data"
    else
        glint_maint_fail "Directory data"
        glint_maint_reason "Missing ${GLINT_DATA}"
        glint_maint_suggest "glintctl repair runtime"
    fi

    if [ -d "${GLINT_DATA}" ]; then
        _owner=$(ls -ld "${GLINT_DATA}" 2>/dev/null | awk '{ print $3":"$4 }')
        _web=$(glint_maint_web_user 2>/dev/null || printf '')
        _group=$(glint_maint_web_group 2>/dev/null || printf '')
        if [ -n "$_group" ] && [ -n "$_owner" ]; then
            case "$_owner" in
                "root:${_group}")
                    glint_maint_ok "Data ownership (${_owner})"
                    ;;
                *)
                    glint_maint_warn "Data ownership (${_owner})"
                    glint_maint_reason "Expected root:${_group} for web server write access"
                    glint_maint_suggest "glintctl repair permissions"
                    ;;
            esac
        elif [ -n "$_web" ] && [ -n "$_owner" ]; then
            glint_maint_ok "Data directory present (${_owner})"
        else
            glint_maint_ok "Data directory present"
        fi
    fi
}

glint_doctor_check_cache() {
    glint_maint_section "Cache"

    if [ -d "${GLINT_CACHE}" ]; then
        glint_maint_ok "Cache directory exists"
    else
        glint_maint_fail "Cache directory exists"
        glint_maint_reason "Missing ${GLINT_CACHE}"
        glint_maint_suggest "glintctl repair cache"
        return 0
    fi

    if [ -w "${GLINT_CACHE}" ]; then
        glint_maint_ok "Writable"
    else
        glint_maint_fail "Writable"
        glint_maint_reason "Permission denied writing ${GLINT_CACHE}"
        glint_maint_suggest "glintctl repair permissions"
    fi

    if glint_maint_cache_stale; then
        glint_maint_warn "Stale cache detected"
        glint_maint_reason "Collector version mismatch (expected ${COLLECTOR_VERSION:-1})"
        glint_maint_suggest "glintctl repair cache"
    else
        glint_maint_ok "Cache version current"
    fi
}

glint_doctor_check_data() {
    glint_maint_section "Data"

    if [ -d "${GLINT_DATA}" ]; then
        glint_maint_ok "Data directory exists"
    else
        glint_maint_fail "Data directory exists"
        glint_maint_reason "Missing ${GLINT_DATA}"
        glint_maint_suggest "glintctl repair runtime"
        return 0
    fi

    if [ -w "${GLINT_DATA}" ]; then
        glint_maint_ok "Writable"
    else
        glint_maint_fail "Writable"
        glint_maint_reason "Permission denied writing ${GLINT_DATA}"
        glint_maint_suggest "glintctl repair permissions"
    fi
}

glint_doctor_check_logs() {
    _log="${GLINT_DATA}/glint.log"

    glint_maint_section "Logs"

    if [ -d "${GLINT_DATA}" ]; then
        glint_maint_ok "Log directory exists"
    else
        glint_maint_fail "Log directory exists"
        glint_maint_reason "Missing ${GLINT_DATA}"
        glint_maint_suggest "glintctl repair runtime"
        return 0
    fi

    if [ -e "$_log" ]; then
        if [ -w "$_log" ]; then
            glint_maint_ok "Log writable"
        else
            glint_maint_fail "Log writable"
            glint_maint_reason "Cannot write ${_log}"
            glint_maint_suggest "glintctl repair permissions"
        fi
    elif [ -w "${GLINT_DATA}" ]; then
        glint_maint_ok "Log writable (will be created)"
    else
        glint_maint_fail "Log writable"
        glint_maint_reason "Data directory not writable"
        glint_maint_suggest "glintctl repair permissions"
    fi
}

glint_doctor_check_webserver() {
    _ws=""
    _cgi=""

    glint_maint_section "Web Server"

    _ws=$(detect_web_server 2>/dev/null || printf 'unknown')
    if [ "$_ws" != "unknown" ] && [ -n "$_ws" ]; then
        glint_maint_ok "Backend detected (${_ws})"
        GLINT_REPAIR_BACKEND=$_ws
    else
        glint_maint_fail "Backend detected"
        glint_maint_reason "No supported web server found"
        glint_maint_suggest "Install nginx, apache, or lighttpd via install.sh"
        return 0
    fi

    if glint_maint_config_installed; then
        glint_maint_ok "Configuration installed"
    else
        glint_maint_fail "Configuration installed"
        glint_maint_reason "Glint Lite web snippet not found"
        glint_maint_suggest "Re-run install.sh (repair does not rewrite web config)"
    fi

    _cgi=$(glint_maint_find_cgi_symlink 2>/dev/null || printf '')
    if [ -n "$_cgi" ] && [ -x "${GLINT_ROOT}/cgi-bin/dashboard.sh" ]; then
        if [ -L "$_cgi" ] && [ -x "${_cgi}/dashboard.sh" ]; then
            glint_maint_ok "CGI endpoint configured"
        else
            glint_maint_warn "CGI endpoint configured"
            glint_maint_reason "Symlink or executables incomplete at ${_cgi}"
            glint_maint_suggest "glintctl repair webserver"
        fi
    else
        glint_maint_fail "CGI endpoint configured"
        glint_maint_reason "CGI symlink missing under /usr/lib/cgi-bin/glint (or equivalent)"
        glint_maint_suggest "glintctl repair webserver"
    fi

    if type webserver_configtest >/dev/null 2>&1; then
        if webserver_configtest >/dev/null 2>&1; then
            glint_maint_ok "Configuration syntax valid"
        else
            glint_maint_fail "Configuration syntax valid"
            glint_maint_reason "webserver_configtest failed for ${_ws}"
            glint_maint_suggest "glintctl repair webserver"
        fi
    else
        glint_maint_warn "Configuration syntax (validator unavailable)"
    fi
}

glint_doctor_check_auth() {
    _authf=""
    _code=""

    [ "${HTTP_AUTH:-0}" = "1" ] || return 0

    glint_maint_section "Authentication"

    _authf=$(glint_maint_auth_file 2>/dev/null || printf '')
    if [ -n "$_authf" ] && [ -r "$_authf" ]; then
        glint_maint_ok "Credentials file present"
    else
        glint_maint_fail "Credentials file present"
        glint_maint_reason "HTTP_AUTH=1 but htpasswd missing"
        glint_maint_suggest "glintctl passwd"
        return 0
    fi

    if type _ctl_http_status >/dev/null 2>&1; then
        _code=$(_ctl_http_status "http://127.0.0.1/glint/" 2>/dev/null) || _code=""
        case "$_code" in
            401)
                glint_maint_ok "Challenge present (HTTP 401)"
                ;;
            200)
                glint_maint_warn "Challenge present"
                glint_maint_reason "Dashboard returned HTTP 200 without credentials"
                glint_maint_suggest "Verify AuthUserFile wiring in web server config"
                ;;
            "")
                glint_maint_warn "Challenge present (HTTP probe unavailable)"
                ;;
            *)
                glint_maint_warn "Challenge present (HTTP ${_code})"
                glint_maint_reason "Unexpected response while probing auth"
                glint_maint_suggest "glintctl test"
                ;;
        esac
    else
        glint_maint_warn "Challenge present (HTTP probe unavailable)"
    fi
}

glint_doctor_check_security() {
    _name=""
    _status=""
    _label=""
    _runtime=""
    _rec=""
    _ctx=""
    _pol=""

    glint_maint_section "Security"

    if type runtime_security_init >/dev/null 2>&1; then
        runtime_security_init
    fi

    if type runtime_security_field >/dev/null 2>&1; then
        _name=$(runtime_security_field name)
        _status=$(runtime_security_field status)
        _label=$(runtime_security_status)
        _runtime=$(runtime_security_field runtime)
        _rec=$(runtime_security_field recommendation)
        _ctx=$(runtime_security_field context)
        _pol=$(runtime_security_field policy)

        glint_maint_ok "Framework ${_label}"
        case "$_name" in
            SELinux)
                glint_maint_ok "Mode ${_status}"
                [ -n "$_pol" ] && [ "$_pol" != "unknown" ] \
                    && glint_maint_ok "Policy ${_pol}"
                case "$_ctx" in
                    Valid) glint_maint_ok "Filesystem contexts valid" ;;
                    Invalid)
                        glint_maint_fail "Filesystem contexts"
                        glint_maint_reason "Install tree labels incorrect or missing"
                        glint_maint_suggest "glintctl repair security"
                        ;;
                esac
                if type selinux_glint_policy_installed >/dev/null 2>&1; then
                    if selinux_glint_policy_installed; then
                        glint_maint_ok "Glint SELinux policy installed"
                    else
                        case "$_status" in
                            Enforcing)
                                glint_maint_fail "Glint SELinux policy"
                                glint_maint_reason "Glint policy module not installed"
                                glint_maint_suggest "sudo sh extras/selinux/install.sh"
                                ;;
                            *)
                                glint_maint_warn "Glint SELinux policy not installed"
                                ;;
                        esac
                    fi
                fi
                ;;
            AppArmor)
                glint_maint_ok "Status ${_status}"
                [ -n "$_pol" ] && glint_maint_ok "Profiles ${_pol}"
                glint_maint_warn "AppArmor profiles are not managed by repair"
                glint_maint_reason "Profile install is out of scope for glintctl repair"
                glint_maint_suggest "Use distro AppArmor tooling; never disable AppArmor"
                ;;
            None)
                glint_maint_ok "No MAC framework detected"
                ;;
            *)
                glint_maint_warn "Security status ${_label}"
                ;;
        esac
        glint_maint_ok "Runtime ${_runtime}"
        if [ -n "$_rec" ]; then
            glint_maint_suggest "$_rec"
        fi
        return 0
    fi

    # Fallback if security API unavailable
    glint_maint_warn "Runtime security API unavailable"
}

glint_doctor_check_endpoints() {
    _code=""

    glint_maint_section "Endpoints"

    if [ -x "${GLINT_ROOT}/cgi-bin/dashboard.sh" ]; then
        glint_maint_ok "Dashboard CGI executable"
    else
        glint_maint_fail "Dashboard CGI executable"
        glint_maint_reason "Missing execute bit on dashboard.sh"
        glint_maint_suggest "glintctl repair permissions"
    fi

    if [ -x "${GLINT_ROOT}/cgi-bin/api/health.sh" ]; then
        glint_maint_ok "Health API script executable"
    else
        glint_maint_fail "Health API script executable"
        glint_maint_reason "Missing execute bit on api/health.sh"
        glint_maint_suggest "glintctl repair permissions"
    fi

    if type _ctl_http_status >/dev/null 2>&1; then
        _code=$(_ctl_http_status "http://127.0.0.1/glint/" 2>/dev/null) || _code=""
        case "$_code" in
            200|401)
                glint_maint_ok "Dashboard reachable (HTTP ${_code})"
                ;;
            "")
                glint_maint_warn "Dashboard reachable (HTTP probe unavailable)"
                ;;
            *)
                glint_maint_fail "Dashboard reachable"
                glint_maint_reason "HTTP ${_code} from http://127.0.0.1/glint/"
                glint_maint_suggest "glintctl repair webserver"
                ;;
        esac

        _code=$(_ctl_http_status "http://127.0.0.1/glint/api/health" 2>/dev/null) || _code=""
        case "$_code" in
            200|401)
                glint_maint_ok "Health API reachable (HTTP ${_code})"
                ;;
            "")
                glint_maint_warn "Health API reachable (HTTP probe unavailable)"
                ;;
            *)
                glint_maint_warn "Health API reachable (HTTP ${_code})"
                glint_maint_suggest "glintctl repair webserver"
                ;;
        esac
    else
        glint_maint_warn "HTTP reachability (probe unavailable)"
    fi
}

glint_doctor_check_collectors() {
    _domain=""
    _status=""
    _count=""
    _reason=""

    glint_maint_section "Collectors"

    if ! type diagnostics_probe_all >/dev/null 2>&1; then
        glint_maint_warn "Diagnostics layer unavailable"
        return 0
    fi

    diagnostics_probe_all

    for _domain in CPU MEMORY STORAGE NETWORK SERVICES; do
        _status=$(diagnostics_record_get "$_domain" STATUS)
        _count=$(diagnostics_record_get "$_domain" RESULT_COUNT)
        _reason=$(diagnostics_record_get "$_domain" REASON)
        case "$_status" in
            SUCCESS)
                if [ "$_count" -gt 0 ] 2>/dev/null; then
                    glint_maint_ok "${_domain} (${_count} result(s))"
                else
                    glint_maint_warn "${_domain} empty (${_reason})"
                fi
                ;;
            PERMISSION_DENIED)
                glint_maint_warn "${_domain} permission denied (${_reason})"
                glint_maint_suggest "glintctl repair security"
                ;;
            UNAVAILABLE|UNSUPPORTED)
                glint_maint_warn "${_domain} ${_status} (${_reason})"
                ;;
            *)
                glint_maint_warn "${_domain} (${_status:-unknown})"
                ;;
        esac
    done
}

# Full doctor report. Exit 1 when any FAIL was recorded.
glint_doctor_run() {
    _start=0
    _end=0
    _elapsed=0

    glint_maint_reset_counters
    GLINT_REPAIR_BACKEND=$(glint_maint_backend)

    _start=$(date +%s 2>/dev/null || printf 0)

    printf 'Glint Lite doctor\n'
    printf 'Install: %s\n' "$GLINT_ROOT"
    printf 'Mode: read-only (never modifies the system)\n'

    glint_doctor_check_runtime
    glint_doctor_check_cache
    glint_doctor_check_data
    glint_doctor_check_logs
    glint_doctor_check_webserver
    glint_doctor_check_auth
    glint_doctor_check_security
    glint_doctor_check_endpoints
    glint_doctor_check_collectors

    _end=$(date +%s 2>/dev/null || printf 0)
    _elapsed=$((_end - _start))
    glint_maint_summary "$_elapsed"

    if [ "${GLINT_MAINT_FAIL}" -gt 0 ] 2>/dev/null; then
        return 1
    fi
    return 0
}
