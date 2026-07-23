# Safe security repairs — restore contexts/labels only.
# Never disable SELinux or AppArmor. Never setenforce 0.

glint_repair_security() {
    _start=0
    _end=0
    _dur=0
    _changed_before=0
    _mode=""
    _ok=1

    glint_maint_require_root "repair security" || return 1

    _changed_before=${GLINT_REPAIR_CHANGED:-0}
    _start=$(glint_maint_now_ms)
    GLINT_REPAIR_BACKEND=$(glint_maint_backend)
    glint_maint_ensure_selinux_lib

    printf 'Repairing security...\n'

    if type platform_has_selinux >/dev/null 2>&1 && platform_has_selinux; then
        _mode=$(selinux_glint_mode 2>/dev/null || printf 'Unknown')
        glint_maint_repair_ok "SELinux ${_mode}"

        # Restore file contexts only — never change enforcing mode.
        if type selinux_glint_path_labels_ok >/dev/null 2>&1 \
            && selinux_glint_path_labels_ok "$GLINT_ROOT"; then
            glint_maint_repair_skip "labels already correct"
        else
            if type selinux_glint_configure_contexts >/dev/null 2>&1; then
                if selinux_glint_configure_contexts "$GLINT_ROOT"; then
                    glint_maint_mark_changed
                    glint_maint_repair_ok "SELinux contexts restored"
                else
                    # Fall back to restorecon alone when semanage unavailable.
                    if command -v restorecon >/dev/null 2>&1; then
                        restorecon -Rv "$GLINT_ROOT" >/dev/null 2>&1 || true
                        glint_maint_mark_changed
                        glint_maint_repair_ok "restorecon applied"
                    else
                        glint_maint_repair_fail "unable to restore SELinux contexts"
                        _ok=0
                    fi
                fi
            elif command -v restorecon >/dev/null 2>&1; then
                restorecon -Rv "$GLINT_ROOT" >/dev/null 2>&1 || true
                glint_maint_mark_changed
                glint_maint_repair_ok "restorecon applied"
            else
                glint_maint_repair_skip "restorecon unavailable"
            fi
        fi

        if type selinux_glint_policy_installed >/dev/null 2>&1; then
            if selinux_glint_policy_installed; then
                glint_maint_repair_ok "policy installed"
            else
                glint_maint_repair_skip "policy missing (install via extras/selinux/install.sh)"
                glint_maint_log security policy SKIPPED 0 "$GLINT_REPAIR_BACKEND" \
                    "policy install out of scope for repair"
            fi
        fi
    else
        glint_maint_repair_ok "SELinux not present"
    fi

    if [ -d /sys/kernel/security/apparmor ] 2>/dev/null \
        || command -v aa-status >/dev/null 2>&1; then
        glint_maint_repair_skip "AppArmor present (profiles not modified)"
        glint_maint_log security apparmor SKIPPED 0 "$GLINT_REPAIR_BACKEND" \
            "AppArmor never disabled or altered by repair"
    else
        glint_maint_repair_ok "AppArmor not present"
    fi

    _end=$(glint_maint_now_ms)
    _dur=$((_end - _start))
    if [ "$_dur" -lt 0 ] 2>/dev/null; then
        _dur=0
    fi

    if [ "$_ok" -eq 1 ]; then
        if [ "${GLINT_REPAIR_CHANGED}" -gt "$_changed_before" ] 2>/dev/null; then
            glint_maint_log security tree SUCCESS "$_dur" "$GLINT_REPAIR_BACKEND" \
                "security contexts repaired"
        else
            glint_maint_log security tree SUCCESS "$_dur" "$GLINT_REPAIR_BACKEND" \
                "security already healthy"
            glint_maint_repair_skip "no changes needed"
        fi
    else
        glint_maint_log security tree FAILED "$_dur" "$GLINT_REPAIR_BACKEND" \
            "security repair incomplete"
    fi

    printf 'Done\n'
    [ "$_ok" -eq 1 ]
}
