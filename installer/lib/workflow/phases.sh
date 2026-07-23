# Glint Lite installer — install phases (called by the orchestrator).

run_preflight() {
    log_msg "Installation started"
    INST_STAGE="preflight"
    inst_run_full_detection
    inst_log_session_metadata "start"

    if ! inst_preflight_environment; then
        INST_FAILURE_REASON="Environment preflight failed (root required)"
        error "Installation cannot continue without root privileges."
        exit "$INSTALL_EXIT_FAIL"
    fi

    if ! inst_is_officially_supported; then
        inst_show_compatibility_mode_notice
    fi
    if [ -z "$PKG_MANAGER" ] || ! inst_can_auto_install_deps; then
        inst_handle_unsupported_pkg_manager
    fi
}

run_detection() {
    section "Operating System"
    detect_os
    detect_init
    detect_pkg_manager

    section "Package Manager"
    if [ -n "$PKG_MANAGER" ]; then
        success_kv "Detected" "$(pkg_manager_label) ($(inst_pkg_status_label))"
        log_msg "Package manager: $PKG_MANAGER status=$INST_PKG_MANAGER_STATUS"
    else
        warn "No supported package manager detected"
        log_msg "No package manager detected"
    fi
}

run_install_mode() {
    resolve_install_mode
}

run_webserver_select() {
    section "Web Server"
    inst_detect_webservers_list
    detect_webservers

    if [ "$INST_INSTALL_MODE" = "reconfigure" ]; then
        if [ -z "$SELECTED_WS" ] && [ -n "$INST_EXISTING_WS" ]; then
            SELECTED_WS="$INST_EXISTING_WS"
            success_kv "Current" "$(display_webserver_name "$SELECTED_WS")"
        fi
        if [ "${ASSUME_YES:-0}" -ne 1 ] && ! inst_is_dry_run; then
            prompt_reconfigure_options
        else
            load_install_config
            apply_cli_config_flags
        fi
    elif [ -z "$SELECTED_WS" ]; then
        choose_webserver
    fi

    if [ -z "$SELECTED_WS" ]; then
        error "No web server selected."
        log_msg "Installation aborted: no web server selected"
        log_install_activity "Installation failed: no web server selected"
        exit 1
    fi

    if inst_is_dry_run; then
        if ! command -v lighttpd >/dev/null 2>&1 \
            && ! command -v nginx >/dev/null 2>&1 \
            && ! command -v apache2 >/dev/null 2>&1 \
            && ! command -v httpd >/dev/null 2>&1; then
            inst_dry_run_note "Would install $(display_webserver_name "$SELECTED_WS")"
        fi
    else
        if ! backend_install; then
            error "Web server installation failed"
            exit "$INSTALL_EXIT_FAIL"
        fi
    fi

    log_msg "Selected web server: $SELECTED_WS"
    inst_log_session_metadata "webserver-selected"
    backend_prepare
}

run_dry_run() {
    _pkg=""
    _mapped=""
    _missing=""
    _svc=""
    _ws_name=""

    if [ "$INST_INSTALL_MODE" != "reconfigure" ]; then
        section "Dependencies"
        display_dependency_table
    fi

    section "Dry Run Plan"
    info "Mode: $(inst_install_mode_label 2>/dev/null || printf '%s' "${INST_INSTALL_MODE:-fresh}")"
    info "Install path: $INSTALL_DIR"

    section "Packages that would be installed"
    if [ -z "$PKG_MANAGER" ]; then
        warn "No package manager detected"
    else
        display_dependency_table
        for _pkg in $(dependency_packages); do
            _mapped=$(pkg_map_name "$_pkg")
            if ! pkg_installed "$_mapped"; then
                _missing="${_missing}${_missing:+ }${_mapped}"
            fi
        done
        if [ -n "$_missing" ]; then
            info "Would install: $_missing"
        else
            success "All required packages already installed"
        fi
    fi

    section "Files that would be copied"
    info "${REPO_ROOT}/cgi-bin -> ${INSTALL_DIR}/cgi-bin"
    info "${REPO_ROOT}/lib -> ${INSTALL_DIR}/lib"
    info "${REPO_ROOT}/static -> ${INSTALL_DIR}/static"
    info "${REPO_ROOT}/glintctl -> /usr/bin/glintctl"
    info "${REPO_ROOT}/lib/platform.sh -> ${INSTALL_DIR}/lib/platform.sh"
    if [ -f "${INSTALL_DIR}/config/glint-lite.conf" ]; then
        info "Configuration preserved: ${INSTALL_DIR}/config/glint-lite.conf"
    else
        info "${REPO_ROOT}/config/glint-lite.conf -> ${INSTALL_DIR}/config/glint-lite.conf"
    fi

    section "Configuration files that would change"
    backend_dry_run_configs

    section "Services that would restart"
    _svc=$(webserver_service_name)
    _ws_name=$(display_webserver_name "$SELECTED_WS")
    if [ -n "$_svc" ]; then
        info "Would reload/restart: $_svc ($_ws_name)"
    else
        warn "No web server service selected"
    fi

    section "Summary"
    summary_row "Version" "$GLINT_VERSION"
    summary_row "Operating System" "$OS_NAME"
    summary_row "Package Manager" "$(pkg_manager_label)"
    summary_row "Web Server" "$_ws_name"
    summary_row "Install Path" "$INSTALL_DIR"
    summary_row "Install Mode" "${INST_INSTALL_MODE:-fresh}"
    if [ "${SELINUX_PRESENT:-0}" -eq 1 ]; then
        summary_row "SELinux" "${SELINUX_MODE:-Unknown}"
        if [ "${SELINUX_INSTALL_POLICY:-0}" -eq 1 ]; then
            summary_row "SELinux Policy" "Would install"
        else
            summary_row "SELinux Policy" "${SELINUX_POLICY_STATUS:-Not Installed}"
        fi
        summary_row "Security Status" "$(selinux_monitoring_status)"
    fi
    if [ "$CLI_HTTP_AUTH" -eq 1 ] || [ "${INSTALL_HTTP_AUTH:-0}" = "1" ]; then
        summary_row "Authentication" "Enabled"
    else
        summary_row "Authentication" "Disabled"
    fi
    if [ "$CLI_LAN_ONLY" -eq 1 ] || [ "${INSTALL_LAN_ONLY:-0}" = "1" ]; then
        summary_row "LAN Only" "Yes"
    else
        summary_row "LAN Only" "No"
    fi

    printf '\n'
    printf 'DRY RUN\n'
    printf 'No system changes were made.\n'
    log_msg "Dry run completed; no system changes were made"
}

run_dependencies() {
    if [ "$INST_INSTALL_MODE" = "reconfigure" ]; then
        return 0
    fi
    section "Dependencies"
    INST_STAGE="dependencies"
    install_dependencies
    ensure_sudo
    if [ -n "$PKG_INSTALLED_LIST" ]; then
        enable_webserver_service
    fi
}

run_installation() {
    if [ "${INST_SKIP_APP:-0}" -eq 1 ]; then
        load_install_config
        apply_cli_config_flags
        info "Skipping application reinstall (reconfigure mode)"
        log_msg "Reconfigure mode: application files not reinstalled"
        return 0
    fi
    section "Installation"
    INST_STAGE="installation"
    install_files
    install_glintctl
    apply_cli_config_flags
}

run_configuration() {
    section "Configuration"
    INST_STAGE="configuration"
    GLINT_DEFER_AUDIT_OUTPUT=1

    # Ensure --auth / conf flags are applied before module enablement (SUSE sysconfig).
    load_install_config

    if ! backend_enable_modules; then
        error "Required web server modules could not be enabled"
        log_msg "Installation aborted: module enablement failed"
        log_install_activity "Installation failed: web server modules unavailable"
        exit "$INSTALL_EXIT_FAIL"
    fi

    info "Rendering and validating $(display_webserver_name "$SELECTED_WS") configuration"
    log_msg "Rendering web server configuration from template"

    if ! backend_configure; then
        error "Configuration setup failed"
        if [ -n "$CONFIG_PATH" ]; then
            info "Configuration file: $CONFIG_PATH"
        fi
        if [ -n "${GLINT_VALIDATE_OUTPUT:-}" ]; then
            print_config_validation_output
        else
            backend_validator_hint
        fi
        info "Correct the template or configuration and rerun install.sh"
        log_msg "Configuration setup failed"
        log_install_activity "Installation failed: configuration setup failed"
        exit "$INSTALL_EXIT_FAIL"
    fi

    # Auth modules may need a second pass after setup_http_auth.
    if ! backend_ensure_auth; then
        error "Authentication modules are required when --auth is enabled"
        exit "$INSTALL_EXIT_FAIL"
    fi

    if ! backend_configure_firewall; then
        error "Firewall configuration failed"
        log_msg "Installation aborted: firewall configuration failed"
        log_install_activity "Installation failed: firewall configuration failed"
        exit "$INSTALL_EXIT_FAIL"
    fi

    if ! backend_enable_service; then
        error "Web server service enablement failed"
        log_msg "Installation aborted: service enablement failed"
        log_install_activity "Installation failed: service enablement failed"
        exit "$INSTALL_EXIT_FAIL"
    fi

    if ! backend_verify_infrastructure; then
        error "Web server CGI infrastructure is not ready"
        log_msg "Installation aborted: CGI infrastructure checks failed"
        log_install_activity "Installation failed: CGI infrastructure incomplete"
        exit "$INSTALL_EXIT_FAIL"
    fi
}

run_reload() {
    section "Reload Web Server"
    backend_pre_reload
    if ! backend_reload; then
        error "Web server reload failed"
        if [ -n "$CONFIG_PATH" ]; then
            rollback_install_config "$CONFIG_PATH" 1
        fi
        log_msg "Web server reload failed"
        log_install_activity "Installation failed: web server reload failed"
        exit "$INSTALL_EXIT_FAIL"
    fi

    if ! backend_post_reload; then
        error "Post-reload configuration audit failed"
        log_msg "Post-reload configuration audit failed"
        log_install_activity "Installation failed: effective configuration audit failed"
        exit "$INSTALL_EXIT_FAIL"
    fi
}

run_verification() {
    INST_STAGE="verification"
    SERVER_ADDR=$(get_server_address)
    GLINT_VERIFY_FAIL=0
    GLINT_CGI_OK=1
    warm_monitoring_cache || true
    verify_http
    inst_offer_system_report
}

run_summary() {
    print_summary

    if [ "${GLINT_VERIFY_FAIL:-0}" -gt 0 ]; then
        log_msg "Installation finished with verification errors"
        log_install_activity "Installation completed with verification errors"
        log_msg "Exit code: $INSTALL_EXIT_WARN"
        exit "$INSTALL_EXIT_WARN"
    fi

    log_msg "Installation finished"
    log_install_activity "Installation completed"
    log_msg "Exit code: $INSTALL_EXIT_SUCCESS"
    exit "$INSTALL_EXIT_SUCCESS"
}
