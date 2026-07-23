# Glint Lite installer — core install-mode helpers and banners.
# Platform detection lives in lib/platform.sh (runtime-shared).

INST_COMMON_LOADED=1

INST_EXISTING_DETECTED=0
INST_INSTALLED_VERSION=""
INST_EXISTING_WS=""
INST_DAMAGE_DETECTED=0
INST_INSTALL_MODE="${INST_INSTALL_MODE:-}"
INST_FILES_UPDATED=0
INST_FILES_REPAIRED=0
INST_SKIP_APP=0
DRY_RUN="${DRY_RUN:-0}"

# Logging uses inst_log_* from lib/platform.sh (loaded by core/loader.sh).

inst_init_installer() {
    _ver=$1
    _dir=$2
    _log=${3:-}

    INST_GLIB_VERSION="$_ver"
    INST_REPO_ROOT="$_dir"
    if [ -n "$_log" ]; then
        INST_LOG_FILE="$_log"
    elif [ "$(id -u 2>/dev/null)" -eq 0 ] 2>/dev/null \
        && touch /var/log/glint-install.log 2>/dev/null; then
        INST_LOG_FILE="/var/log/glint-install.log"
    else
        INST_LOG_FILE="/tmp/glint-install.log"
    fi
    if ! touch "$INST_LOG_FILE" 2>/dev/null; then
        INST_LOG_FILE="/tmp/glint-install.log"
        touch "$INST_LOG_FILE" 2>/dev/null || true
    fi
    inst_detect_colors
    inst_log_msg "Installer initialized (Glint ${INST_GLIB_VERSION})"
}

log_msg() {
    inst_log_msg "$1"
}

inst_preflight_environment() {
    _ok=1
    inst_section "Checking environment..."
    if [ "$(id -u 2>/dev/null)" -eq 0 ] 2>/dev/null; then
        inst_success "Root"
        inst_log_pass "Root privileges"
    else
        inst_error "Root"
        inst_log_fail "Root privileges required"
        _ok=0
    fi
    if [ -n "${POSIXLY_CORRECT:-}" ] || inst_command_exists sh; then
        inst_success "POSIX shell"
        inst_log_pass "POSIX shell available"
    else
        inst_error "POSIX shell"
        inst_log_fail "POSIX shell missing"
        _ok=0
    fi
    if [ -d /proc ] && [ -r /proc/stat ] 2>/dev/null; then
        inst_success "Filesystem"
        inst_log_pass "/proc filesystem accessible"
    else
        inst_warn "Filesystem"
        inst_log_warn "/proc may be unavailable"
    fi
    if inst_command_exists lighttpd || inst_command_exists nginx \
        || inst_command_exists apache2 || inst_command_exists httpd; then
        inst_success "Web server"
        inst_log_pass "Web server with CGI potential detected"
    else
        inst_info "Web server"
        printf '    (none yet — installer can install one)\n'
        inst_log_msg "No web server detected yet (will offer install)"
    fi
    case "$INST_ARCH" in
        x86_64|arm64|arm32|i686|unknown)
            inst_success "Supported architecture"
            inst_log_pass "Architecture: ${INST_ARCH:-unknown}"
            ;;
        *)
            inst_warn "Architecture: ${INST_ARCH:-unknown}"
            inst_log_warn "Unusual architecture: ${INST_ARCH:-unknown}"
            ;;
    esac
    [ "$_ok" -ne 0 ]
}

inst_show_detection_summary() {
    inst_section "Checking operating system..."
    inst_info "Detected:"
    inst_info "$OS_NAME"
    inst_section "Checking package manager..."
    if [ -n "$PKG_MANAGER" ]; then
        inst_info "Detected:"
        inst_info "$(printf '%s' "$PKG_MANAGER" | tr '[:lower:]' '[:upper:]') ($(inst_pkg_status_label))"
    else
        inst_warn "No supported package manager detected"
    fi
    inst_section "Checking web server..."
    inst_info "Detected:"
    inst_info "$INST_WS_LIST"
    if inst_is_officially_supported; then
        inst_success "Ready to install."
    else
        inst_warn "$(inst_compat_label)"
    fi
}

inst_prompt_unsupported_linux() {
    _choice=""
    inst_warn "This Linux distribution is not officially supported."
    inst_info "Glint Lite may still work on your system."
    inst_print_privacy_notice
    if [ "${ASSUME_YES:-0}" -eq 1 ]; then
        inst_info "Non-interactive mode: continuing installation."
        return 0
    fi
    printf '\n'
    inst_info "Choose:"
    inst_info "1) Continue installation (default)"
    inst_info "2) Generate compatibility report"
    inst_info "3) Generate report and show submission instructions"
    inst_info "4) Exit"
    printf 'Choice [1]: '
    read -r _choice || _choice=""
    _choice=$(printf '%s' "$_choice" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    [ -n "$_choice" ] || _choice=1
    case "$_choice" in
        1|"") return 0 ;;
        2)
            inst_generate_compatibility_report
            inst_info "Report saved. Continuing installation."
            return 0
            ;;
        3)
            inst_generate_compatibility_report
            inst_generate_support_bundle
            inst_show_github_issue_helper
            inst_info "Continuing installation."
            return 0
            ;;
        4) exit 0 ;;
        *) return 0 ;;
    esac
}

inst_handle_unsupported_pkg_manager() {
    if [ -n "$PKG_MANAGER" ] && inst_can_auto_install_deps; then
        return 0
    fi
    inst_warn "Unsupported or limited package manager detected."
    if [ -n "$PKG_MANAGER" ]; then
        inst_info "Detected: $PKG_MANAGER ($(inst_pkg_status_label))"
    else
        inst_info "Detected: none"
    fi
    inst_info "Glint Lite cannot automatically install all dependencies."
    inst_info "You may continue manually or generate a compatibility report."
    if [ "${ASSUME_YES:-0}" -eq 1 ]; then
        return 0
    fi
    inst_prompt_unsupported_linux
}

inst_read_installed_version() {
    _dir="${INSTALL_DIR:-/opt/glint-lite}"
    if [ -r "${_dir}/config/glint-lite.conf" ]; then
        INST_INSTALLED_VERSION=$(grep -E '^GLINT_VERSION=' "${_dir}/config/glint-lite.conf" 2>/dev/null \
            | head -1 | cut -d= -f2- | sed 's/^["'"'"']//;s/["'"'"']$//;s/^[[:space:]]*//;s/[[:space:]]*$//')
    fi
    [ -n "$INST_INSTALLED_VERSION" ] || INST_INSTALLED_VERSION="unknown"
}

inst_detect_existing_installation() {
    _dir="${INSTALL_DIR:-/opt/glint-lite}"
    _signals=0

    INST_EXISTING_DETECTED=0
    if [ -d "$_dir/cgi-bin" ] && [ -f "${_dir}/cgi-bin/dashboard.sh" ]; then
        _signals=$((_signals + 1))
    fi
    if [ -x /usr/bin/glintctl ] 2>/dev/null || [ -x /usr/local/bin/glintctl ] 2>/dev/null; then
        _signals=$((_signals + 1))
    fi
    if [ -r "${_dir}/config/glint-lite.conf" ]; then
        _signals=$((_signals + 1))
    fi
    if type paths_glint_config_candidates >/dev/null 2>&1; then
        while IFS= read -r _cfg; do
            [ -n "$_cfg" ] || continue
            if [ -f "$_cfg" ]; then
                _signals=$((_signals + 1))
                break
            fi
        done <<EOF
$(paths_glint_config_candidates)
EOF
    elif [ -f /etc/lighttpd/conf-available/95-glint-lite.conf ] \
        || [ -f /etc/nginx/snippets/glint-lite.conf ] \
        || [ -f /etc/apache2/conf-available/glint-lite.conf ] \
        || [ -f /etc/apache2/conf.d/glint-lite.conf ] \
        || [ -f /etc/httpd/conf.d/glint-lite.conf ]; then
        _signals=$((_signals + 1))
    fi
    if [ "$_signals" -ge 1 ]; then
        INST_EXISTING_DETECTED=1
    fi
    inst_read_installed_version
    inst_log_pass "Existing installation scan: signals=${_signals} detected=${INST_EXISTING_DETECTED}"
}

inst_detect_install_damage() {
    _dir="${INSTALL_DIR:-/opt/glint-lite}"
    if type paths_selected_cgi_symlink >/dev/null 2>&1; then
        _cgi_link=$(paths_selected_cgi_symlink)
    else
        _cgi_link="${INST_CGI_SYMLINK:-/usr/lib/cgi-bin/glint}"
    fi
    _issues=""

    INST_DAMAGE_DETECTED=0
    if [ ! -x "${_dir}/cgi-bin/dashboard.sh" ] 2>/dev/null; then
        _issues="${_issues}missing CGI dashboard;"
        INST_DAMAGE_DETECTED=1
    fi
    if ! [ -x /usr/bin/glintctl ] 2>/dev/null && ! [ -x /usr/local/bin/glintctl ] 2>/dev/null; then
        _issues="${_issues}missing glintctl;"
        INST_DAMAGE_DETECTED=1
    fi
    if [ ! -r "${_dir}/config/glint-lite.conf" ] 2>/dev/null; then
        _issues="${_issues}missing configuration;"
        INST_DAMAGE_DETECTED=1
    fi
    if [ ! -L "$_cgi_link" ] 2>/dev/null && [ ! -d "$_cgi_link" ]; then
        _issues="${_issues}missing CGI symlink;"
        INST_DAMAGE_DETECTED=1
    fi
    if [ "$INST_DAMAGE_DETECTED" -eq 1 ]; then
        inst_log_warn "Installation damage detected: $_issues"
    fi
}

inst_show_version_comparison() {
    _installed="${INST_INSTALLED_VERSION:-unknown}"
    _installer="${INST_GLIB_VERSION:-unknown}"

    inst_section "Version"
    inst_summary_row "Installed Version" "$_installed"
    inst_summary_row "Installer Version" "$_installer"
    if [ "$_installed" != "unknown" ] && [ "$_installed" != "$_installer" ]; then
        inst_warn "Upgrade available"
        inst_log_msg "Version upgrade: ${_installed} -> ${_installer}"
    elif [ "$_installed" = "$_installer" ]; then
        inst_success "Already up-to-date"
    fi
}

inst_show_existing_installation() {
    _dir="${INSTALL_DIR:-/opt/glint-lite}"
    _auth="Disabled"
    _lan="Disabled"
    _ws="${INST_EXISTING_WS:-unknown}"
    _glintctl="Not installed"
    _ws_label="$_ws"

    HTTP_AUTH=0
    LAN_ONLY=0
    if [ -r "${_dir}/config/glint-lite.conf" ]; then
        # shellcheck disable=SC1090
        . "${_dir}/config/glint-lite.conf" 2>/dev/null || true
        [ "${HTTP_AUTH:-0}" = "1" ] && _auth="Enabled"
        [ "${LAN_ONLY:-0}" = "1" ] && _lan="Enabled"
    fi
    if [ -x /usr/bin/glintctl ] 2>/dev/null; then
        _glintctl="Installed (/usr/bin/glintctl)"
    elif [ -x /usr/local/bin/glintctl ] 2>/dev/null; then
        _glintctl="Installed (/usr/local/bin/glintctl)"
    fi
    case "$_ws" in
        lighttpd) _ws_label="Lighttpd" ;;
        nginx) _ws_label="Nginx" ;;
        apache) _ws_label="Apache" ;;
        "") _ws_label="unknown" ;;
    esac

    inst_section "Existing Installation"
    if [ "$INST_EXISTING_DETECTED" -eq 1 ]; then
        printf 'Existing Installation Detected\n'
    else
        inst_info "No existing installation detected"
        return 0
    fi
    inst_summary_row "Version" "${INST_INSTALLED_VERSION:-unknown}"
    inst_summary_row "Install Path" "$_dir"
    if [ -r "${_dir}/config/glint-lite.conf" ]; then
        inst_summary_row "Configuration" "${_dir}/config/glint-lite.conf"
    else
        inst_summary_row "Configuration" "(missing)"
    fi
    if [ -d "${_dir}/data" ]; then
        inst_summary_row "Data Directory" "${_dir}/data"
    else
        inst_summary_row "Data Directory" "(missing)"
    fi
    if [ -f "${_dir}/data/glint.log" ]; then
        inst_summary_row "Logs" "${_dir}/data/glint.log"
    else
        inst_summary_row "Logs" "(none)"
    fi
    inst_summary_row "Web Server" "$_ws_label"
    inst_summary_row "Authentication" "$_auth"
    inst_summary_row "LAN Only" "$_lan"
    inst_summary_row "glintctl" "$_glintctl"
    inst_show_version_comparison
    inst_detect_install_damage
    if [ "$INST_DAMAGE_DETECTED" -eq 1 ]; then
        inst_warn "Installation appears damaged."
        inst_info "Installer can repair this automatically."
    fi
}

inst_choose_install_mode() {
    _choice=""
    _mode="${INST_INSTALL_MODE:-}"

    if [ -n "$_mode" ]; then
        case "$_mode" in
            repair|upgrade|reconfigure|fresh|clean) return 0 ;;
        esac
    fi
    if [ "$INST_EXISTING_DETECTED" -ne 1 ]; then
        INST_INSTALL_MODE="fresh"
        return 0
    fi
    if [ "${ASSUME_YES:-0}" -eq 1 ] || [ "${DRY_RUN:-0}" -eq 1 ]; then
        INST_INSTALL_MODE="repair"
        return 0
    fi
    inst_section "Choose installation mode"
    inst_info "1) Repair"
    inst_info "2) Upgrade"
    inst_info "3) Reconfigure"
    inst_info "4) Fresh Install"
    inst_info "5) Exit"
    printf 'Choice [1]: '
    read -r _choice || _choice=""
    _choice=$(printf '%s' "$_choice" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    [ -n "$_choice" ] || _choice=1
    case "$_choice" in
        1|repair) INST_INSTALL_MODE="repair" ;;
        2|upgrade) INST_INSTALL_MODE="upgrade" ;;
        3|reconfigure) INST_INSTALL_MODE="reconfigure"; INST_SKIP_APP=1 ;;
        4|fresh|clean) INST_INSTALL_MODE="clean" ;;
        5|exit|cancel) INST_INSTALL_MODE="cancel" ;;
        *) INST_INSTALL_MODE="repair" ;;
    esac
    inst_log_msg "Install mode selected: $INST_INSTALL_MODE"
}

inst_is_dry_run() {
    [ "${DRY_RUN:-0}" -eq 1 ]
}

inst_dry_run_note() {
    inst_info "[dry-run] $1"
    inst_log_msg "DRY-RUN: $1"
}

inst_log_session_metadata() {
    _git=""
    _phase=$1

    if [ -n "${INST_REPO_ROOT:-}" ] && [ -d "${INST_REPO_ROOT}/.git" ]; then
        _git=$(git -C "$INST_REPO_ROOT" rev-parse --short HEAD 2>/dev/null || printf '')
    fi
    inst_log_msg "Installer version: ${INST_VERSION:-unknown}"
    inst_log_msg "Glint version: ${INST_GLIB_VERSION:-unknown}"
    [ -n "$_git" ] && inst_log_msg "Git commit: $_git"
    inst_log_msg "OS: ${OS_NAME:-unknown} (${OS_ID:-unknown})"
    inst_log_msg "Package manager: ${PKG_MANAGER:-none}"
    inst_log_msg "Selected web server: ${SELECTED_WS:-none}"
    inst_log_msg "Install mode: ${INST_INSTALL_MODE:-unknown}"
    inst_log_msg "Session phase: $_phase"
    inst_log_msg "Start time: $(inst_timestamp)"
}

inst_show_compatibility_mode_notice() {
    if inst_is_officially_supported; then
        return 0
    fi
    inst_section "Compatibility Mode"
    case "${INST_COMPAT_TIER:-${PLATFORM_COMPAT_TIER:-unknown}}" in
        community)
            inst_info "Community-supported distribution"
            inst_info "Detected OS: $OS_NAME"
            if [ -n "$PKG_MANAGER" ]; then
                inst_info "Detected Package Manager: $PKG_MANAGER ($(inst_pkg_status_label))"
            fi
            inst_info "Installation continues with community support."
            ;;
        experimental|best_effort)
            inst_warn "$(inst_compat_label) distribution"
            inst_info "Detected OS: $OS_NAME"
            if [ -n "$PKG_MANAGER" ]; then
                inst_info "Detected Package Manager: $PKG_MANAGER ($(inst_pkg_status_label))"
            fi
            inst_info "Installer will continue; some features may need manual steps."
            ;;
        *)
            inst_warn "Unsupported distribution"
            inst_info "Detected OS: $OS_NAME"
            if [ -n "$PKG_MANAGER" ]; then
                inst_info "Detected Package Manager: $PKG_MANAGER ($(inst_pkg_status_label))"
                inst_info "Installer will continue in compatibility mode."
            else
                inst_warn "No supported package manager detected."
                inst_info "Manual dependency installation may be required."
            fi
            inst_info "Official support is unavailable."
            ;;
    esac
    inst_log_warn "Compatibility mode: OS=$OS_NAME tier=${INST_COMPAT_TIER:-unknown} PM=${PKG_MANAGER:-none}"
}

inst_offer_system_report() {
    _answer=""
    _report="/tmp/glint-lite-system-report.txt"

    if inst_is_officially_supported && inst_can_auto_install_deps; then
        return 0
    fi
    if [ "${ASSUME_YES:-0}" -eq 1 ]; then
        return 0
    fi
    inst_print_privacy_notice
    printf '\nWould you like to help improve Glint Lite compatibility? [Y/n] '
    read -r _answer || _answer=""
    case "$_answer" in
        n|N|no|NO) return 0 ;;
    esac
    inst_generate_system_report "$_report"
    inst_info "A compatibility report has been generated locally."
    inst_info "Nothing is transmitted automatically."
    inst_info "You can inspect the report before sharing it."
    inst_info "If you would like to help improve Glint Lite, attach this report to a GitHub issue:"
    inst_info "$_report"
    inst_log_pass "System report generated: $_report"
}

inst_install_mode_label() {
    case "${INST_INSTALL_MODE:-fresh}" in
        fresh) printf 'Fresh Install' ;;
        repair) printf 'Repair' ;;
        upgrade) printf 'Upgrade' ;;
        reconfigure) printf 'Reconfigure' ;;
        clean) printf 'Fresh Install' ;;
        *) printf '%s' "${INST_INSTALL_MODE:-Unknown}" ;;
    esac
}

inst_print_professional_summary() {
    _ws_name=$1
    _duration=$2
    _verify_ok=$3
    _auth_label=$4
    _lan_label=$5
    _pkgs_count=$6
    _config_label=$7

    inst_separator
    printf 'Summary\n'
    inst_separator
    inst_summary_row "Installation Mode" "$(inst_install_mode_label)"
    inst_summary_row "Web Server" "$_ws_name"
    case "${INST_INSTALL_MODE:-fresh}" in
        repair|upgrade|reconfigure)
            inst_summary_row "Configuration" "${_config_label:-Preserved}"
            inst_summary_row "Logs" "Preserved"
            if [ "${INST_FILES_UPDATED:-0}" -gt 0 ]; then
                inst_summary_row "Files Updated" "$INST_FILES_UPDATED"
            fi
            if [ "${INST_FILES_REPAIRED:-0}" -gt 0 ]; then
                inst_summary_row "Files Repaired" "$INST_FILES_REPAIRED"
            fi
            ;;
        *)
            inst_summary_row "Configuration" "${_config_label:-Installed}"
            inst_summary_row "Authentication" "$_auth_label"
            inst_summary_row "LAN Only" "$_lan_label"
            if [ "$_pkgs_count" -gt 0 ] 2>/dev/null; then
                inst_summary_row "Packages Installed" "$_pkgs_count"
            fi
            ;;
    esac
    if [ "$_verify_ok" -eq 0 ]; then
        inst_summary_row "Verification" "PASS"
    else
        inst_summary_row "Verification" "FAIL"
    fi
    inst_summary_row "Completed In" "$_duration"
    if [ "$_verify_ok" -eq 0 ]; then
        inst_summary_row "Status" "Ready"
    else
        inst_summary_row "Status" "Not Ready"
    fi
    inst_separator
}

inst_print_install_banner() {
    _ver=$1
    inst_separator
    printf '%s◆ Glint Lite Installer%s\n' "$C_BOLD" "$C_RESET"
    printf 'Version %s\n' "$_ver"
    inst_separator
}

inst_print_uninstall_banner() {
    _ver=$1
    inst_separator
    printf '%s◆ Glint Lite Uninstaller%s\n' "$C_BOLD" "$C_RESET"
    printf 'Version %s\n' "$_ver"
    inst_separator
}

inst_print_install_complete_summary() {
    _install_dir=$1
    _ws_name=$2
    _pkg_mgr=$3
    _config_ok=$4
    _server_addr=$5
    _verify_ok=$6

    _dash="http://127.0.0.1/glint/"
    if inst_is_network_address "$_server_addr"; then
        _dash="http://${_server_addr}/glint/"
    fi

    inst_separator
    printf 'Installation Complete\n'
    inst_separator
    inst_summary_row "Location" "$_install_dir"
    inst_summary_row "Dashboard" "$_dash"
    inst_summary_row "Web Server" "$_ws_name"
    inst_summary_row "Package Manager" "${_pkg_mgr:-Manual}"
    if [ "$_config_ok" -eq 0 ]; then
        inst_summary_row "Configuration" "OK"
    else
        inst_summary_row "Configuration" "Issues detected"
    fi
    inst_summary_row "Compatibility" "$(inst_compat_label)"
    if [ "$_verify_ok" -eq 0 ]; then
        inst_summary_row "Status" "Ready for use"
    else
        inst_summary_row "Status" "Not ready"
    fi
    inst_separator
    printf 'Next Commands\n'
    printf '  glintctl status\n'
    printf '  glintctl compatibility\n'
    printf '  glintctl report\n'
    printf '  glintctl doctor\n'
    inst_separator
}

uninst_record_removed() {
    UNINST_REMOVED_ITEMS="${UNINST_REMOVED_ITEMS}${UNINST_REMOVED_ITEMS:+, }$1"
}

uninst_verify_removal() {
    _dir="${INSTALL_DIR:-/opt/glint-lite}"
    _fail=0

    inst_section "Verification"
    case "${REMOVE_MODE:-full}" in
        full)
            if [ -d "$_dir" ]; then
                inst_error "Install directory still exists"
                _fail=1
            else
                inst_success "Install directory removed"
            fi
            ;;
        app|config)
            if [ ! -d "${_dir}/cgi-bin" ] 2>/dev/null; then
                inst_success "Application files removed"
            else
                inst_warn "Some application files remain"
            fi
            ;;
    esac
    if [ ! -x /usr/bin/glintctl ] 2>/dev/null && [ ! -x /usr/local/bin/glintctl ] 2>/dev/null; then
        inst_success "glintctl removed"
    else
        inst_warn "glintctl still present"
        _fail=1
    fi
    return "$_fail"
}

uninst_print_removal_summary() {
    inst_separator
    printf 'Removal Summary\n'
    inst_separator
    inst_summary_row "Removed" "$UNINST_REMOVED_ITEMS"
    inst_summary_row "Status" "Successfully removed"
    inst_separator
    inst_success "Removal Complete"
}
