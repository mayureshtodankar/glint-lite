# Shared SELinux helpers for Glint Lite policy install and verification.
# Runtime module — installer and extras/selinux/lib.sh source this file.

selinux_glint_module_name() {
    printf 'glint_lite'
}

selinux_glint_pp_name() {
    printf 'glint_lite.pp'
}

selinux_glint_install_root() {
    printf '%s' "${1:-${GLINT_INSTALL_DIR:-${GLINT_ROOT:-/opt/glint-lite}}}"
}

selinux_glint_tool_available() {
    command -v "$1" >/dev/null 2>&1
}

selinux_glint_policy_installed() {
    selinux_glint_tool_available semodule || return 1
    semodule -l 2>/dev/null | awk -v m="$(selinux_glint_module_name)" '
        $1 == m {
            found = 1
        }
        END {
            exit (found ? 0 : 1)
        }
    '
}

selinux_glint_fcontext_ensure() {
    _pattern=$1
    _type=$2

    selinux_glint_tool_available semanage || return 1
    if semanage fcontext -l 2>/dev/null | grep -F "$_pattern" >/dev/null 2>&1; then
        semanage fcontext -m -t "$_type" "$_pattern" >/dev/null 2>&1
        return $?
    fi
    semanage fcontext -a -t "$_type" "$_pattern" >/dev/null 2>&1
}

selinux_glint_fcontext_configured() {
    _pattern=$1
    _type=$2

    selinux_glint_tool_available semanage || return 1
    semanage fcontext -l 2>/dev/null | grep -F "$_pattern" | grep -q "$_type"
}

selinux_glint_path_labeled() {
    _dir=$1
    _type=$2

    [ -d "$_dir" ] || return 1
    selinux_glint_tool_available ls || return 1
    ls -Zd "$_dir" 2>/dev/null | grep -q "$_type"
}

selinux_glint_configure_contexts() {
    _root=$(selinux_glint_install_root "$1")

    if ! selinux_glint_tool_available semanage; then
        return 1
    fi

    selinux_glint_fcontext_ensure "${_root}/cgi-bin(/.*)?" httpd_sys_script_exec_t || return 1
    selinux_glint_fcontext_ensure "${_root}/static(/.*)?" httpd_sys_content_t || return 1
    selinux_glint_fcontext_ensure "${_root}/lib(/.*)?" httpd_sys_content_t || return 1
    selinux_glint_fcontext_ensure "${_root}/config(/.*)?" httpd_sys_content_t || return 1
    selinux_glint_fcontext_ensure "${_root}/data(/.*)?" httpd_sys_rw_content_t || return 1

    # EPEL fcgiwrap socket dir — nginx (httpd_t) needs httpd_var_run_t to connect.
    # Best-effort: do not fail install contexts if fcgiwrap is absent.
    selinux_glint_fcontext_ensure '/run/fcgiwrap(/.*)?' httpd_var_run_t || true
    selinux_glint_fcontext_ensure '/var/run/fcgiwrap(/.*)?' httpd_var_run_t || true

    if selinux_glint_tool_available restorecon && [ -d "$_root" ]; then
        restorecon -Rv "$_root" >/dev/null 2>&1 || return 1
    fi
    if selinux_glint_tool_available restorecon; then
        restorecon -Rv /run/fcgiwrap /var/run/fcgiwrap >/dev/null 2>&1 || true
    fi

    return 0
}

selinux_glint_fcontexts_configured() {
    _root=$(selinux_glint_install_root "$1")

    selinux_glint_fcontext_configured "${_root}/cgi-bin(/.*)?" httpd_sys_script_exec_t \
        && selinux_glint_fcontext_configured "${_root}/static(/.*)?" httpd_sys_content_t \
        && selinux_glint_fcontext_configured "${_root}/lib(/.*)?" httpd_sys_content_t \
        && selinux_glint_fcontext_configured "${_root}/config(/.*)?" httpd_sys_content_t \
        && selinux_glint_fcontext_configured "${_root}/data(/.*)?" httpd_sys_rw_content_t
}

selinux_glint_path_labels_ok() {
    _root=$(selinux_glint_install_root "$1")

    selinux_glint_path_labeled "${_root}/cgi-bin" httpd_sys_script_exec_t \
        && selinux_glint_path_labeled "${_root}/static" httpd_sys_content_t \
        && selinux_glint_path_labeled "${_root}/data" httpd_sys_rw_content_t
}

selinux_glint_contexts_status() {
    _root=$(selinux_glint_install_root "$1")

    if selinux_glint_path_labels_ok "$_root"; then
        printf 'Correct'
        return 0
    fi
    printf 'Not Configured'
}

selinux_glint_web_user() {
    _user=""

    if [ -n "${GLINT_WEB_USER:-}" ] && id "${GLINT_WEB_USER}" >/dev/null 2>&1; then
        printf '%s' "${GLINT_WEB_USER}"
        return 0
    fi

    for _user in apache wwwrun www-data nginx lighttpd httpd; do
        if id "$_user" >/dev/null 2>&1; then
            printf '%s' "$_user"
            return 0
        fi
    done
    return 1
}

selinux_glint_cache_writable_for_web() {
    _root=$(selinux_glint_install_root "$1")
    _cache="${_root}/data/cache"
    _user=""
    _tmp=""

    [ -d "$_cache" ] || return 1
    _user=$(selinux_glint_web_user) || return 1
    _tmp="${_cache}/.glint-selinux-test.$$"

    if selinux_glint_tool_available runuser; then
        runuser -u "$_user" -- sh -c "touch '$_tmp'" 2>/dev/null \
            && runuser -u "$_user" -- rm -f "$_tmp" 2>/dev/null \
            && return 0
    fi
    if selinux_glint_tool_available su; then
        su -s /bin/sh "$_user" -c "touch '$_tmp' && rm -f '$_tmp'" 2>/dev/null \
            && return 0
    fi
    rm -f "$_tmp" 2>/dev/null
    return 1
}

selinux_glint_cache_writable_status() {
    if selinux_glint_cache_writable_for_web "$1"; then
        printf 'Yes'
    else
        printf 'No'
    fi
}

selinux_glint_policy_status() {
    if selinux_glint_policy_installed; then
        printf 'Yes'
    else
        printf 'No'
    fi
}

selinux_glint_monitoring_status() {
    _mode=${1:-${SELINUX_MODE:-Unknown}}
    _root=$(selinux_glint_install_root "$2")

    case "$_mode" in
        Enforcing|Permissive)
            if selinux_glint_enterprise_ready "$_root" "$_mode"; then
                printf 'Full'
            else
                printf 'Limited'
            fi
            ;;
        *)
            printf 'Full'
            ;;
    esac
}

selinux_glint_enterprise_ready() {
    _root=$(selinux_glint_install_root "$1")
    _mode=${2:-Enforcing}

    case "$_mode" in
        Enforcing)
            selinux_glint_policy_installed \
                && selinux_glint_path_labels_ok "$_root" \
                && selinux_glint_cache_writable_for_web "$_root"
            ;;
        *)
            selinux_glint_policy_installed \
                && selinux_glint_path_labels_ok "$_root"
            ;;
    esac
}

selinux_glint_status_label() {
    if selinux_glint_enterprise_ready "$@"; then
        printf 'Enterprise Ready'
    else
        printf 'Limited Monitoring'
    fi
}

selinux_glint_print_recommendations() {
    _root=$(selinux_glint_install_root "$1")
    _mode=${2:-Enforcing}
    _printed=0

    if ! selinux_glint_policy_installed; then
        printf '    sudo sh extras/selinux/install.sh\n'
        _printed=1
    fi

    if selinux_glint_tool_available semanage \
        && ! selinux_glint_fcontexts_configured "$_root"; then
        [ "$_printed" -eq 0 ] || printf '\n'
        printf '    sudo sh installer/install.sh --selinux-policy\n'
        printf '    # or configure mappings manually:\n'
        printf '    sudo semanage fcontext -a -t httpd_sys_script_exec_t "%s/cgi-bin(/.*)?"\n' "$_root"
        printf '    sudo semanage fcontext -a -t httpd_sys_content_t "%s/static(/.*)?"\n' "$_root"
        printf '    sudo semanage fcontext -a -t httpd_sys_content_t "%s/lib(/.*)?"\n' "$_root"
        printf '    sudo semanage fcontext -a -t httpd_sys_content_t "%s/config(/.*)?"\n' "$_root"
        printf '    sudo semanage fcontext -a -t httpd_sys_rw_content_t "%s/data(/.*)?"\n' "$_root"
        _printed=1
    fi

    if selinux_glint_fcontexts_configured "$_root" \
        && ! selinux_glint_path_labels_ok "$_root"; then
        [ "$_printed" -eq 0 ] || printf '\n'
        printf '    sudo restorecon -Rv %s\n' "$_root"
        _printed=1
    fi

    if [ "$_mode" = "Enforcing" ] \
        && selinux_glint_path_labels_ok "$_root" \
        && ! selinux_glint_cache_writable_for_web "$_root"; then
        [ "$_printed" -eq 0 ] || printf '\n'
        printf '    # cache labels are correct but Apache cannot write;\n'
        printf '    # check Unix permissions on %s/data/cache\n' "$_root"
        _printed=1
    fi

    [ "$_printed" -eq 1 ]
}

selinux_glint_verify_install() {
    _root=$(selinux_glint_install_root "$1")
    _fail=0

    if ! selinux_glint_policy_installed; then
        printf 'Policy: not installed\n' >&2
        _fail=1
    else
        printf 'Policy: installed (%s)\n' "$(selinux_glint_module_name)"
    fi

    if ! selinux_glint_fcontexts_configured "$_root"; then
        printf 'File contexts: semanage mappings missing\n' >&2
        _fail=1
    else
        printf 'File contexts: semanage mappings present\n'
    fi

    if ! selinux_glint_path_labels_ok "$_root"; then
        printf 'Labels: incorrect (check ls -Zd %s/{cgi-bin,static,data})\n' "$_root" >&2
        _fail=1
    else
        printf 'Labels: correct\n'
    fi

    if selinux_glint_cache_writable_for_web "$_root"; then
        printf 'Writable cache: yes\n'
    else
        printf 'Writable cache: no\n' >&2
        _fail=1
    fi

    if [ "$_fail" -eq 0 ]; then
        printf 'Status: Enterprise Ready\n'
        return 0
    fi
    printf 'Status: Limited Monitoring\n' >&2
    selinux_glint_print_recommendations "$_root" Enforcing >&2
    return 1
}

selinux_glint_policy_version() {
    _te=""
    for _te in "${GLINT_ROOT:-}/extras/selinux/glint-lite.te" \
        "${GLINT_ROOT:-}/../extras/selinux/glint-lite.te"; do
        if [ -r "$_te" ]; then
            awk '/^module glint_lite/ { sub(/;$/, "", $3); print $3; exit }' "$_te"
            return 0
        fi
    done
    printf 'unknown'
}

selinux_glint_expected_contexts() {
    _root=$(selinux_glint_install_root "$1")
    printf '%s/cgi-bin -> httpd_sys_script_exec_t\n' "$_root"
    printf '%s/static -> httpd_sys_content_t\n' "$_root"
    printf '%s/lib -> httpd_sys_content_t\n' "$_root"
    printf '%s/config -> httpd_sys_content_t\n' "$_root"
    printf '%s/data -> httpd_sys_rw_content_t\n' "$_root"
}

selinux_glint_mode() {
    if selinux_glint_tool_available getenforce; then
        getenforce 2>/dev/null || printf 'Unknown'
        return 0
    fi
    if selinux_glint_tool_available selinuxenabled && selinuxenabled 2>/dev/null; then
        printf 'Enabled'
        return 0
    fi
    printf 'Not Present'
}

selinux_glint_avc_source() {
    if selinux_glint_tool_available ausearch; then
        printf 'ausearch'
        return 0
    fi
    if [ -r /var/log/audit/audit.log ]; then
        printf 'audit.log'
        return 0
    fi
    printf 'unavailable'
}

selinux_glint_avc_count() {
    _count=""

    if selinux_glint_tool_available ausearch; then
        _count=$(ausearch -m avc --raw 2>/dev/null | grep -c '^type=AVC' || true)
        printf '%s' "${_count:-0}"
        return 0
    fi
    if [ -r /var/log/audit/audit.log ]; then
        _count=$(grep -c 'type=AVC' /var/log/audit/audit.log 2>/dev/null || true)
        printf '%s' "${_count:-0}"
        return 0
    fi
    printf 'unknown'
}

selinux_glint_last_avc_timestamp() {
    _line=""

    if selinux_glint_tool_available ausearch; then
        _line=$(ausearch -m avc --raw 2>/dev/null | tail -n 1)
    elif [ -r /var/log/audit/audit.log ]; then
        _line=$(grep 'type=AVC' /var/log/audit/audit.log 2>/dev/null | tail -n 1)
    fi
    [ -n "$_line" ] || return 1

    _ts=$(printf '%s' "$_line" | sed -n 's/.*msg=audit(\([^:)]*\).*/\1/p')
    if [ -n "$_ts" ]; then
        date -d "@$_ts" '+%Y-%m-%d %H:%M:%S' 2>/dev/null \
            || date -r "$_ts" '+%Y-%m-%d %H:%M:%S' 2>/dev/null \
            || printf '%s' "$_ts"
        return 0
    fi
    return 1
}

selinux_glint_security_report() {
    _root=$(selinux_glint_install_root "$1")
    _mode=$(selinux_glint_mode)

    printf 'SELinux Mode:\n    %s\n' "$_mode"
    printf 'Policy Module:\n    %s\n' "$(selinux_glint_module_name)"
    printf 'Policy Version:\n    %s\n' "$(selinux_glint_policy_version)"
    printf 'Policy Installed:\n    %s\n' "$(selinux_glint_policy_status)"
    printf 'File Context Mappings:\n    %s\n' \
        "$(selinux_glint_fcontexts_configured "$_root" && printf 'Configured' || printf 'Missing')"
    printf 'Applied Labels:\n    %s\n' "$(selinux_glint_contexts_status "$_root")"
    printf 'Writable Cache:\n    %s\n' "$(selinux_glint_cache_writable_status "$_root")"
    printf 'Monitoring Status:\n    %s\n' "$(selinux_glint_monitoring_status "$_mode" "$_root")"
    printf 'AVC Source:\n    %s\n' "$(selinux_glint_avc_source)"
    printf 'AVC Count:\n    %s\n' "$(selinux_glint_avc_count)"
    _last=$(selinux_glint_last_avc_timestamp 2>/dev/null) || _last="none"
    printf 'Last AVC:\n    %s\n' "$_last"
    printf 'Status:\n    %s\n' "$(selinux_glint_status_label "$_root" "$_mode")"
    printf 'Expected Contexts:\n'
    selinux_glint_expected_contexts "$_root" | sed 's/^/    /'
}

selinux_glint_data_dir() {
    printf '%s/data' "$(selinux_glint_install_root "$1")"
}

selinux_glint_data_context_ok() {
    selinux_glint_path_labeled "$(selinux_glint_data_dir "$1")" httpd_sys_rw_content_t
}

selinux_glint_data_context_status() {
    selinux_glint_contexts_status "$1"
}

selinux_glint_apply_install_contexts() {
    selinux_glint_configure_contexts "$1"
}
