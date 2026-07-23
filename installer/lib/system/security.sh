# Glint Lite installer — optional host security integrations.

_SELINUX_LIB="${REPO_ROOT}/runtime/lib/security/selinux.sh"

_selinux_load_helpers() {
    if [ -f "$_SELINUX_LIB" ]; then
        # shellcheck disable=SC1090
        . "$_SELINUX_LIB"
    fi
}

selinux_detect() {
    SELINUX_PRESENT=0
    SELINUX_MODE="Not Present"
    SELINUX_POLICY_STATUS="No"
    SELINUX_DATA_CONTEXT_STATUS="Not Configured"
    SELINUX_CACHE_WRITABLE="No"
    SELINUX_MONITORING_STATUS="Limited"
    SELINUX_SECURITY_STATUS="Limited Monitoring"

    if ! command -v getenforce >/dev/null 2>&1; then
        return 0
    fi

    SELINUX_PRESENT=1
    SELINUX_MODE=$(getenforce 2>/dev/null || printf 'Unknown')
    _selinux_load_helpers

    if type selinux_glint_policy_status >/dev/null 2>&1; then
        SELINUX_POLICY_STATUS=$(selinux_glint_policy_status)
        SELINUX_DATA_CONTEXT_STATUS=$(selinux_glint_contexts_status "${INSTALL_DIR:-/opt/glint-lite}")
        SELINUX_CACHE_WRITABLE=$(selinux_glint_cache_writable_status "${INSTALL_DIR:-/opt/glint-lite}")
        SELINUX_MONITORING_STATUS=$(selinux_glint_monitoring_status \
            "${SELINUX_MODE:-}" "${INSTALL_DIR:-/opt/glint-lite}")
        SELINUX_SECURITY_STATUS=$(selinux_glint_status_label \
            "${INSTALL_DIR:-/opt/glint-lite}" "${SELINUX_MODE:-}")
        return 0
    fi

    if selinux_policy_installed; then
        SELINUX_POLICY_STATUS="Yes"
    fi
}

selinux_policy_installed() {
    _selinux_load_helpers
    if type selinux_glint_policy_installed >/dev/null 2>&1; then
        selinux_glint_policy_installed
        return $?
    fi
    return 1
}

selinux_data_context_status() {
    _selinux_load_helpers
    if type selinux_glint_contexts_status >/dev/null 2>&1; then
        selinux_glint_contexts_status "${INSTALL_DIR:-/opt/glint-lite}"
        return 0
    fi
    printf 'Not Configured'
}

selinux_apply_data_contexts() {
    _selinux_load_helpers
    if type selinux_glint_configure_contexts >/dev/null 2>&1; then
        selinux_glint_configure_contexts "${INSTALL_DIR:-/opt/glint-lite}"
        return $?
    fi
    return 1
}

selinux_monitoring_status() {
    _selinux_load_helpers
    if type selinux_glint_status_label >/dev/null 2>&1; then
        selinux_glint_status_label "${INSTALL_DIR:-/opt/glint-lite}" "${SELINUX_MODE:-}"
        return 0
    fi
    printf 'Limited Monitoring'
}

selinux_policy_script() {
    printf '%s/extras/selinux/install.sh' "$REPO_ROOT"
}

selinux_prompt_policy() {
    _answer=""

    if [ "${SELINUX_PRESENT:-0}" -ne 1 ]; then
        return 0
    fi
    if [ "${SELINUX_POLICY_STATUS:-}" = "Yes" ]; then
        return 0
    fi
    if [ "${SELINUX_INSTALL_POLICY:-0}" -eq 1 ]; then
        SELINUX_POLICY_REQUESTED=1
        return 0
    fi
    if [ "${ASSUME_YES:-0}" -eq 1 ] || inst_is_dry_run; then
        SELINUX_POLICY_REQUESTED=0
        return 0
    fi

    printf '\nInstall SELinux policy?\n'
    printf '  [Y] Install\n'
    printf '  [N] Continue without policy\n'
    printf 'Choice [Y/n]: '
    IFS= read -r _answer || _answer=""
    case "$_answer" in
        n|N|no|NO)
            SELINUX_POLICY_REQUESTED=0
            ;;
        *)
            SELINUX_POLICY_REQUESTED=1
            ;;
    esac
}

run_security_detection() {
    section "Security Framework"
    selinux_detect

    if [ "${SELINUX_PRESENT:-0}" -ne 1 ]; then
        info "SELinux not detected"
        log_msg "SELinux: not detected"
        return 0
    fi

    success "SELinux detected"
    printf 'Mode:\n'
    printf '    %s\n' "${SELINUX_MODE:-Unknown}"
    printf 'Glint Lite can operate under SELinux.\n'
    printf 'For complete monitoring functionality,\n'
    printf 'install the optional Glint Lite SELinux policy.\n'
    printf 'Recommended:\n'
    printf '    Install Policy\n'
    printf 'Alternative:\n'
    printf '    Continue with limited monitoring\n'
    if [ "${SELINUX_POLICY_STATUS:-}" = "Yes" ]; then
        success_kv "Policy" "Installed"
    fi

    log_msg "SELinux: mode=${SELINUX_MODE:-unknown} policy=${SELINUX_POLICY_STATUS:-unknown}"
    selinux_prompt_policy
}

run_security_policy() {
    _script=""

    if [ "${SELINUX_PRESENT:-0}" -ne 1 ]; then
        return 0
    fi
    if [ "${SELINUX_POLICY_REQUESTED:-0}" -ne 1 ] \
        && [ "${SELINUX_POLICY_STATUS:-}" = "Yes" ]; then
        if selinux_apply_data_contexts; then
            selinux_detect
        else
            warn "SELinux file contexts could not be configured"
            GLINT_INSTALL_WARN=$((GLINT_INSTALL_WARN + 1))
        fi
        return 0
    fi
    if [ "${SELINUX_POLICY_REQUESTED:-0}" -ne 1 ]; then
        warn "SELinux policy not installed; monitoring may be limited in Enforcing mode"
        return 0
    fi
    if inst_is_dry_run; then
        inst_dry_run_note "Would install optional SELinux policy"
        return 0
    fi

    section "SELinux Policy"
    _script=$(selinux_policy_script)
    if [ ! -f "$_script" ]; then
        warn "SELinux policy installer not found: $_script"
        GLINT_INSTALL_WARN=$((GLINT_INSTALL_WARN + 1))
        return 0
    fi

    if GLINT_INSTALL_DIR="$INSTALL_DIR" sh "$_script"; then
        selinux_detect
        if [ "${SELINUX_SECURITY_STATUS:-}" != "Enterprise Ready" ]; then
            warn "SELinux integration is incomplete"
            if type selinux_glint_print_recommendations >/dev/null 2>&1; then
                info "Recommended actions:"
                selinux_glint_print_recommendations "$INSTALL_DIR" "${SELINUX_MODE:-Enforcing}"
            fi
            GLINT_INSTALL_WARN=$((GLINT_INSTALL_WARN + 1))
        else
            success "SELinux integration complete"
        fi
    else
        warn "SELinux policy installation failed; continuing without policy"
        GLINT_INSTALL_WARN=$((GLINT_INSTALL_WARN + 1))
    fi
}

# Restore SELinux file contexts (no-op when restorecon is absent).
security_restore_context() {
    _path=""

    command -v restorecon >/dev/null 2>&1 || return 0
    for _path in "$@"; do
        [ -n "$_path" ] || continue
        if [ -e "$_path" ] || [ -L "$_path" ]; then
            restorecon -F "$_path" 2>/dev/null || true
        fi
    done
    return 0
}
