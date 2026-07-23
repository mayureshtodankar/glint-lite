# Glint Lite installer — existing install detection and modes.

confirm_clean_install() {
    _answer=""

    if [ "${ASSUME_YES:-0}" -eq 1 ]; then
        return 0
    fi
    section "Clean Install"
    warn "This will remove the existing Glint Lite installation."
    info "The following will be removed:"
    info "  Application files under $INSTALL_DIR"
    info "  Configuration, cache, and logs"
    info "  Web server integration (Glint Lite snippets)"
    info "  glintctl command"
    printf '\nProceed with clean install? [y/N] '
    read -r _answer || _answer=""
    case "$_answer" in
        y|Y|yes|YES) return 0 ;;
        *) return 1 ;;
    esac
}

run_clean_install_prep() {
    if ! confirm_clean_install; then
        info "Clean install cancelled."
        exit 0
    fi
    info "Removing existing installation..."
    log_msg "Clean install: invoking uninstall.sh --full --yes"
    if ! sh "${INSTALLER_DIR}/uninstall.sh" --full --yes; then
        error "Failed to remove existing installation"
        exit "$INSTALL_EXIT_FAIL"
    fi
    INST_EXISTING_DETECTED=0
    INST_DAMAGE_DETECTED=0
    success "Existing installation removed"
}

prompt_reconfigure_options() {
    _choice=""

    load_install_config
    if [ "${ASSUME_YES:-0}" -eq 1 ]; then
        return 0
    fi
    section "Reconfigure Options"
    info "Current authentication: $([ "${INSTALL_HTTP_AUTH:-0}" = "1" ] && printf Enabled || printf Disabled)"
    info "Current LAN-only: $([ "${INSTALL_LAN_ONLY:-0}" = "1" ] && printf Enabled || printf Disabled)"
    info "Current web server: $(display_webserver_name "${SELECTED_WS:-unknown}")"
    info "1) Keep current settings (default)"
    info "2) Change authentication"
    info "3) Change LAN-only"
    info "4) Change web server"
    info "5) Change all of the above"
    printf 'Choice [1]: '
    read -r _choice || _choice=""
    _choice=$(printf '%s' "$_choice" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    [ -n "$_choice" ] || _choice=1
    case "$_choice" in
        2)
            printf 'Enable HTTP authentication? [y/N] '
            read -r _choice || _choice=""
            case "$_choice" in
                y|Y|yes|YES) CLI_HTTP_AUTH=1 ;;
                *) CLI_HTTP_AUTH=0; INSTALL_HTTP_AUTH=0 ;;
            esac
            ;;
        3)
            printf 'Restrict to LAN only? [y/N] '
            read -r _choice || _choice=""
            case "$_choice" in
                y|Y|yes|YES) CLI_LAN_ONLY=1 ;;
                *) CLI_LAN_ONLY=0; INSTALL_LAN_ONLY=0 ;;
            esac
            ;;
        4)
            CLI_WEBSERVER=""
            SELECTED_WS=""
            choose_webserver
            ensure_webserver_installed || exit "$INSTALL_EXIT_FAIL"
            ;;
        5)
            CLI_WEBSERVER=""
            SELECTED_WS=""
            choose_webserver
            ensure_webserver_installed || exit "$INSTALL_EXIT_FAIL"
            printf 'Enable HTTP authentication? [y/N] '
            read -r _choice || _choice=""
            case "$_choice" in
                y|Y|yes|YES) CLI_HTTP_AUTH=1 ;;
                *) CLI_HTTP_AUTH=0; INSTALL_HTTP_AUTH=0 ;;
            esac
            printf 'Restrict to LAN only? [y/N] '
            read -r _choice || _choice=""
            case "$_choice" in
                y|Y|yes|YES) CLI_LAN_ONLY=1 ;;
                *) CLI_LAN_ONLY=0; INSTALL_LAN_ONLY=0 ;;
            esac
            ;;
    esac
    apply_cli_config_flags
    log_msg "Reconfigure options applied"
}

resolve_install_mode() {
    INST_EXISTING_WS=$(detect_previous_webserver)
    if type paths_selected_cgi_symlink >/dev/null 2>&1; then
        INST_CGI_SYMLINK=$(paths_selected_cgi_symlink)
    else
        INST_CGI_SYMLINK="${LIGHTTPD_CGI_SYMLINK:-/usr/lib/cgi-bin/glint}"
    fi
    inst_detect_existing_installation
    inst_show_existing_installation

    if [ -z "$INST_INSTALL_MODE" ]; then
        if [ "$INST_EXISTING_DETECTED" -eq 1 ]; then
            inst_choose_install_mode
        else
            INST_INSTALL_MODE="fresh"
        fi
    fi

    case "$INST_INSTALL_MODE" in
        repair)
            log_msg "Install mode: repair"
            ;;
        upgrade)
            log_msg "Install mode: upgrade"
            ;;
        reconfigure)
            INST_SKIP_APP=1
            log_msg "Install mode: reconfigure"
            ;;
        fresh)
            INST_INSTALL_MODE="fresh"
            log_msg "Install mode: fresh"
            ;;
        clean)
            if inst_is_dry_run; then
                inst_dry_run_note "Would remove existing installation (fresh install)"
                INST_INSTALL_MODE="fresh"
            else
                run_clean_install_prep
                INST_INSTALL_MODE="fresh"
                log_msg "Install mode: clean install completed, proceeding fresh"
            fi
            ;;
        cancel)
            info "Installation cancelled."
            exit 0
            ;;
    esac
}

