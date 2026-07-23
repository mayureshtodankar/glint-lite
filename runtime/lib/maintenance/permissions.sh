# Safe permission repairs — ownership, modes, executable bits only.

glint_repair_permissions() {
    _start=0
    _end=0
    _dur=0
    _web=""
    _group=""
    _file=""
    _changed_before=0
    _cur=""
    _mode=""
    _authf=""

    glint_maint_require_root "repair permissions" || return 1

    _changed_before=${GLINT_REPAIR_CHANGED:-0}
    _start=$(glint_maint_now_ms)
    GLINT_REPAIR_BACKEND=$(glint_maint_backend)
    _web=$(glint_maint_web_user 2>/dev/null || printf '')
    _group=$(glint_maint_web_group 2>/dev/null || printf '')

    printf 'Repairing permissions...\n'
    if [ -n "$_web" ] || [ -n "$_group" ]; then
        printf '  · target identity: %s:%s (backend %s)\n' \
            "${_web:-?}" "${_group:-?}" "${GLINT_REPAIR_BACKEND:-unknown}"
    fi

    # CGI scripts must be executable; directories must be traversable.
    if [ -d "${GLINT_ROOT}/cgi-bin" ]; then
        chmod 755 "${GLINT_ROOT}/cgi-bin" 2>/dev/null || true
        if [ -d "${GLINT_ROOT}/cgi-bin/api" ]; then
            chmod 755 "${GLINT_ROOT}/cgi-bin/api" 2>/dev/null || true
        fi
        for _file in "${GLINT_ROOT}/cgi-bin"/*.sh "${GLINT_ROOT}/cgi-bin"/api/*.sh; do
            [ -f "$_file" ] || continue
            if [ ! -x "$_file" ]; then
                chmod 755 "$_file" 2>/dev/null || true
                glint_maint_mark_changed
            fi
        done
        glint_maint_repair_ok "cgi-bin executables"
    else
        glint_maint_repair_fail "cgi-bin missing"
    fi

    # Readable + traversable (X preserves execute on dirs / existing +x files).
    if [ -d "${GLINT_ROOT}/lib" ]; then
        chmod -R a+rX "${GLINT_ROOT}/lib" 2>/dev/null || true
        glint_maint_repair_ok "lib readable"
    fi
    if [ -d "${GLINT_ROOT}/static" ]; then
        chmod -R a+rX "${GLINT_ROOT}/static" 2>/dev/null || true
        glint_maint_repair_ok "static readable"
    fi

    # Data + cache writable by the web *group* (not the user name as group).
    # SUSE Apache: User wwwrun / Group www — chown root:wwwrun breaks CGI auth.
    mkdir -p "${GLINT_DATA}" "${GLINT_CACHE}" 2>/dev/null || true
    if [ -d "${GLINT_DATA}" ]; then
        _mode=$(stat -c '%a' "${GLINT_DATA}" 2>/dev/null \
            || stat -f '%OLp' "${GLINT_DATA}" 2>/dev/null \
            || printf '')
        case "$_mode" in
            775|2775) ;;
            *)
                chmod 775 "${GLINT_DATA}" 2>/dev/null || true
                glint_maint_mark_changed
                ;;
        esac
        glint_maint_repair_ok "data mode"
    fi
    if [ -d "${GLINT_CACHE}" ]; then
        _mode=$(stat -c '%a' "${GLINT_CACHE}" 2>/dev/null \
            || stat -f '%OLp' "${GLINT_CACHE}" 2>/dev/null \
            || printf '')
        case "$_mode" in
            775|2775) ;;
            *)
                chmod 775 "${GLINT_CACHE}" 2>/dev/null || true
                glint_maint_mark_changed
                ;;
        esac
        glint_maint_repair_ok "cache mode"
    fi

    if [ -n "$_group" ] && getent group "$_group" >/dev/null 2>&1; then
        _cur=$(ls -ld "${GLINT_DATA}" 2>/dev/null | awk '{ print $3":"$4 }')
        if [ "$_cur" != "root:${_group}" ]; then
            chown -R "root:${_group}" "${GLINT_DATA}" 2>/dev/null || true
            glint_maint_mark_changed
        fi
        glint_maint_repair_ok "data ownership (root:${_group})"
    elif [ -n "$_web" ] && id "$_web" >/dev/null 2>&1; then
        # Last resort: primary group of the process user.
        _group=$(id -gn "$_web" 2>/dev/null || printf '%s' "$_web")
        _cur=$(ls -ld "${GLINT_DATA}" 2>/dev/null | awk '{ print $3":"$4 }')
        if [ "$_cur" != "root:${_group}" ]; then
            chown -R "root:${_group}" "${GLINT_DATA}" 2>/dev/null || true
            glint_maint_mark_changed
        fi
        glint_maint_repair_ok "data ownership (root:${_group})"
    else
        glint_maint_repair_skip "data ownership (web identity not detected)"
    fi

    # Auth file modes only — never rewrite contents. Group must match the
    # web server Group directive (www on SUSE Apache) or AuthUserFile → 500.
    _authf=$(glint_maint_auth_file 2>/dev/null || printf '')
    if [ -n "$_authf" ] && [ -f "$_authf" ]; then
        chmod 640 "$_authf" 2>/dev/null || true
        if [ -n "$_group" ] && getent group "$_group" >/dev/null 2>&1; then
            _cur=$(ls -ld "$_authf" 2>/dev/null | awk '{ print $3":"$4 }')
            if [ "$_cur" != "root:${_group}" ]; then
                chown "root:${_group}" "$_authf" 2>/dev/null || true
                glint_maint_mark_changed
            fi
        fi
        glint_maint_repair_ok "auth file modes (root:${_group:-unknown})"
    else
        glint_maint_repair_skip "auth file (absent)"
    fi

    # SELinux: chmod/chown can disturb labels — restore without disabling policy.
    if command -v restorecon >/dev/null 2>&1; then
        restorecon -Rv "${GLINT_ROOT}" >/dev/null 2>&1 || true
        if [ -n "$_authf" ] && [ -f "$_authf" ]; then
            restorecon -F "$_authf" >/dev/null 2>&1 || true
        fi
        glint_maint_repair_ok "SELinux contexts refreshed"
    fi

    _end=$(glint_maint_now_ms)
    _dur=$((_end - _start))
    if [ "$_dur" -lt 0 ] 2>/dev/null; then
        _dur=0
    fi

    if [ "${GLINT_REPAIR_CHANGED}" -gt "$_changed_before" ] 2>/dev/null; then
        glint_maint_log permissions tree SUCCESS "$_dur" "$GLINT_REPAIR_BACKEND" \
            "permissions repaired web=${_web} group=${_group}"
    else
        glint_maint_log permissions tree SUCCESS "$_dur" "$GLINT_REPAIR_BACKEND" \
            "permissions already correct web=${_web} group=${_group}"
        glint_maint_repair_skip "no changes needed"
    fi

    printf 'Done\n'
    return 0
}
