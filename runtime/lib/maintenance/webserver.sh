# Safe web server repairs — verify, restore CGI symlink, reload.
# Never replace or rewrite user-customized configuration content.

glint_repair_webserver_ensure_cgi_symlink() {
    _target="${GLINT_ROOT}/cgi-bin"
    _link=""
    _parent=""
    _existing=""

    [ -d "$_target" ] || return 1

    _existing=$(glint_maint_find_cgi_symlink 2>/dev/null || printf '')
    if [ -n "$_existing" ]; then
        if [ -L "$_existing" ]; then
            _cur=$(readlink "$_existing" 2>/dev/null || printf '')
            if [ "$_cur" = "$_target" ] || [ "$_cur" = "${_target}/" ]; then
                glint_maint_repair_ok "CGI symlink ${_existing}"
                return 0
            fi
            # Existing symlink points elsewhere — do not overwrite.
            glint_maint_repair_skip "CGI symlink exists (${_existing} → ${_cur})"
            return 0
        fi
        if [ -d "$_existing" ]; then
            glint_maint_repair_skip "CGI path is a directory (${_existing})"
            return 0
        fi
    fi

    # Prefer Debian/Ubuntu CGI path when parent exists.
    for _link in /usr/lib/cgi-bin/glint /usr/lib64/cgi-bin/glint; do
        _parent=$(dirname "$_link")
        if [ -d "$_parent" ]; then
            if ln -sfn "$_target" "$_link" 2>/dev/null; then
                glint_maint_mark_changed
                glint_maint_repair_ok "CGI symlink created (${_link})"
                return 0
            fi
        fi
    done

    glint_maint_repair_skip "CGI symlink (no cgi-bin parent directory)"
    return 0
}

glint_repair_webserver() {
    _start=0
    _end=0
    _dur=0
    _changed_before=0
    _ws=""
    _ok=1

    glint_maint_require_root "repair webserver" || return 1

    _changed_before=${GLINT_REPAIR_CHANGED:-0}
    _start=$(glint_maint_now_ms)
    _ws=$(detect_web_server 2>/dev/null || printf 'unknown')
    GLINT_REPAIR_BACKEND=$_ws

    printf 'Repairing webserver...\n'

    if [ "$_ws" = "unknown" ] || [ -z "$_ws" ]; then
        glint_maint_repair_fail "backend not detected"
        glint_maint_log webserver backend FAILED 0 none "web server not detected"
        printf 'Done\n'
        return 1
    fi
    glint_maint_repair_ok "backend ${_ws}"

    if glint_maint_config_installed; then
        glint_maint_repair_ok "configuration present"
    else
        glint_maint_repair_fail "configuration missing"
        glint_maint_log webserver config FAILED 0 "$_ws" \
            "snippet missing; re-run install.sh (repair will not rewrite config)"
        _ok=0
    fi

    glint_repair_webserver_ensure_cgi_symlink

    if type webserver_configtest >/dev/null 2>&1; then
        if webserver_configtest >/dev/null 2>&1; then
            glint_maint_repair_ok "syntax valid"
            # Reload only when this repair changed something (e.g. CGI symlink).
            if [ "${GLINT_REPAIR_CHANGED}" -gt "$_changed_before" ] 2>/dev/null; then
                if type webserver_reload >/dev/null 2>&1 \
                    && webserver_reload >/dev/null 2>&1; then
                    glint_maint_repair_ok "web server reloaded"
                elif type service_reload >/dev/null 2>&1; then
                    _svc=$(webserver_service 2>/dev/null || printf '')
                    if [ -n "$_svc" ] && service_reload "$_svc" >/dev/null 2>&1; then
                        glint_maint_repair_ok "web server reloaded"
                    else
                        glint_maint_repair_skip "reload skipped (service unavailable)"
                    fi
                else
                    glint_maint_repair_skip "reload helper unavailable"
                fi
            else
                glint_maint_repair_skip "reload unnecessary"
            fi
        else
            glint_maint_repair_fail "syntax invalid — reload skipped"
            glint_maint_log webserver configtest FAILED 0 "$_ws" \
                "configtest failed; not reloading"
            _ok=0
        fi
    else
        glint_maint_repair_skip "configtest unavailable"
    fi

    _end=$(glint_maint_now_ms)
    _dur=$((_end - _start))
    if [ "$_dur" -lt 0 ] 2>/dev/null; then
        _dur=0
    fi

    if [ "$_ok" -eq 1 ]; then
        glint_maint_log webserver "$_ws" SUCCESS "$_dur" "$_ws" "webserver repair complete"
    else
        glint_maint_log webserver "$_ws" FAILED "$_dur" "$_ws" "webserver repair incomplete"
    fi

    if [ "${GLINT_REPAIR_CHANGED}" -le "$_changed_before" ] 2>/dev/null; then
        glint_maint_repair_skip "no changes needed"
    fi

    printf 'Done\n'
    [ "$_ok" -eq 1 ]
}
