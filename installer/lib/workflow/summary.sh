# Glint Lite installer — final summary report.

format_duration() {
    _start=${1:-0}
    _end=$(date +%s 2>/dev/null || printf '0')
    _secs=$((_end - _start))
    if [ "$_secs" -lt 0 ] 2>/dev/null; then
        _secs=0
    fi
    _mins=$((_secs / 60))
    _rem=$((_secs % 60))
    if [ "$_mins" -gt 0 ]; then
        if [ "$_mins" -eq 1 ]; then
            printf '1 minute %s seconds' "$_rem"
        else
            printf '%s minutes %s seconds' "$_mins" "$_rem"
        fi
        return
    fi
    if [ "$_secs" -eq 1 ]; then
        printf '1 second'
    else
        printf '%s seconds' "$_secs"
    fi
}

print_summary() {
    _ws_name=$(display_webserver_name "$SELECTED_WS")
    _auth_label="Disabled"
    [ "${INSTALL_HTTP_AUTH:-0}" = "1" ] && _auth_label="Enabled"
    _lan_label="No"
    [ "${INSTALL_LAN_ONLY:-0}" = "1" ] && _lan_label="Yes"
    _duration=$(format_duration "$INSTALL_START_TIME")
    _dash="http://127.0.0.1/glint/"
    _status="SUCCESS"
    _finish=$(inst_timestamp)

    if is_network_address "$SERVER_ADDR"; then
        _dash="http://${SERVER_ADDR}/glint/"
    fi

    if [ "${GLINT_VERIFY_FAIL:-0}" -gt 0 ]; then
        _status="PARTIAL SUCCESS"
    elif [ "${GLINT_INSTALL_WARN:-0}" -gt 0 ]; then
        _status="SUCCESS WITH WARNINGS"
    fi

    load_install_config 2>/dev/null || true

    printf '\n'
    printf '====================================\n'
    printf 'Glint Lite Installation Complete\n'
    printf '====================================\n'
    summary_row "Version" "$GLINT_VERSION"
    summary_row "Operating System" "$OS_NAME"
    summary_row "Package Manager" "$(pkg_manager_label 2>/dev/null || printf '%s' "${PKG_MANAGER:-Manual}")"
    summary_row "Web Server" "$_ws_name"
    summary_row "Authentication" "$_auth_label"
    summary_row "LAN Only" "$_lan_label"
    summary_row "Install Path" "$INSTALL_DIR"
    if [ "${SELINUX_PRESENT:-0}" -eq 1 ]; then
        summary_row "SELinux Mode" "${SELINUX_MODE:-Unknown}"
        summary_row "SELinux Policy" "${SELINUX_POLICY_STATUS:-No}"
        summary_row "SELinux Data Context" "${SELINUX_DATA_CONTEXT_STATUS:-Not Configured}"
        summary_row "Writable Cache" "${SELINUX_CACHE_WRITABLE:-No}"
        summary_row "Monitoring Status" "${SELINUX_MONITORING_STATUS:-Limited}"
        summary_row "Security Status" "${SELINUX_SECURITY_STATUS:-Limited Monitoring}"
        if [ "${SELINUX_SECURITY_STATUS:-}" != "Enterprise Ready" ]; then
            summary_row "Recommendation" "Run installer with --selinux-policy"
        fi
    fi
    summary_row "Dashboard" "$_dash"
    summary_row "Log File" "${INST_LOG_FILE:-$LOG_FILE}"
    summary_row "Duration" "$_duration"
    summary_row "Status" "$_status"
    printf '====================================\n'

    print_verification_summary

    if [ "${INSTALL_HTTP_AUTH:-0}" = "1" ] && [ -n "$AUTH_GENERATED_PASSWORD" ]; then
        inst_separator
        printf 'Authentication\n'
        printf 'Username\n'
        printf '  %s\n' "${AUTH_USERNAME:-admin}"
        printf 'Password\n'
        printf '  %s\n' "$AUTH_GENERATED_PASSWORD"
        printf 'IMPORTANT\n'
        printf '  This password will not be shown again.\n'
        inst_separator
    fi

    printf '\n'
    if [ "${GLINT_VERIFY_FAIL:-0}" -eq 0 ]; then
        success "Glint Lite is ready."
    else
        warn "Glint Lite installed, but verification failed."
        warn "Manual intervention is required before Glint Lite is ready."
        info "Review the verification results above."
    fi

    log_msg "Finish time: $_finish"
    log_msg "Duration: $_duration"
    log_msg "Exit status: $_status"

    printf '\nTo remove Glint Lite:\n  sudo sh uninstall.sh\n'
    printf '  (or: sudo sh installer/uninstall.sh)\n'
    printf 'Thank you for using Glint Lite.\n'
}
