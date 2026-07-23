# Safe runtime directory repairs — recreate missing dirs, default modes.
# Never overwrite configuration.

glint_repair_runtime() {
    _start=0
    _end=0
    _dur=0
    _changed_before=0
    _dir=""

    glint_maint_require_root "repair runtime" || return 1

    _changed_before=${GLINT_REPAIR_CHANGED:-0}
    _start=$(glint_maint_now_ms)
    GLINT_REPAIR_BACKEND=$(glint_maint_backend)

    printf 'Repairing runtime...\n'

    for _dir in \
        "${GLINT_ROOT}/data" \
        "${GLINT_ROOT}/data/cache" \
        "${GLINT_ROOT}/config"
    do
        if [ ! -d "$_dir" ]; then
            mkdir -p "$_dir" 2>/dev/null || {
                glint_maint_repair_fail "create ${_dir}"
                continue
            }
            glint_maint_mark_changed
            glint_maint_repair_ok "created ${_dir}"
        else
            glint_maint_repair_ok "present ${_dir}"
        fi
    done

    # Default writable modes for runtime data paths only.
    if [ -d "${GLINT_DATA}" ]; then
        _mode=$(stat -c '%a' "${GLINT_DATA}" 2>/dev/null \
            || stat -f '%OLp' "${GLINT_DATA}" 2>/dev/null \
            || printf '')
        case "$_mode" in
            775|2775)
                glint_maint_repair_ok "data permissions"
                ;;
            *)
                chmod 775 "${GLINT_DATA}" 2>/dev/null || true
                glint_maint_mark_changed
                glint_maint_repair_ok "data permissions"
                ;;
        esac
    fi
    if [ -d "${GLINT_CACHE}" ]; then
        _mode=$(stat -c '%a' "${GLINT_CACHE}" 2>/dev/null \
            || stat -f '%OLp' "${GLINT_CACHE}" 2>/dev/null \
            || printf '')
        case "$_mode" in
            775|2775)
                glint_maint_repair_ok "cache permissions"
                ;;
            *)
                chmod 775 "${GLINT_CACHE}" 2>/dev/null || true
                glint_maint_mark_changed
                glint_maint_repair_ok "cache permissions"
                ;;
        esac
    fi

    # Ensure activity log path exists without truncating existing log.
    if [ -d "${GLINT_DATA}" ] && [ ! -e "${GLINT_DATA}/glint.log" ]; then
        : > "${GLINT_DATA}/glint.log" 2>/dev/null || true
        glint_maint_mark_changed
        glint_maint_repair_ok "activity log created"
    else
        glint_maint_repair_skip "activity log"
    fi

    # Never rewrite glint-lite.conf — only note if missing.
    if [ ! -f "${GLINT_CONFIG}" ]; then
        glint_maint_repair_fail "configuration missing (not overwritten)"
        glint_maint_log runtime config FAILED 0 "$GLINT_REPAIR_BACKEND" \
            "configuration absent; restore from backup"
    else
        glint_maint_repair_ok "configuration preserved"
    fi

    _end=$(glint_maint_now_ms)
    _dur=$((_end - _start))
    if [ "$_dur" -lt 0 ] 2>/dev/null; then
        _dur=0
    fi

    if [ "${GLINT_REPAIR_CHANGED}" -gt "$_changed_before" ] 2>/dev/null; then
        glint_maint_log runtime tree SUCCESS "$_dur" "$GLINT_REPAIR_BACKEND" \
            "runtime directories repaired"
    else
        glint_maint_log runtime tree SUCCESS "$_dur" "$GLINT_REPAIR_BACKEND" \
            "runtime already intact"
        glint_maint_repair_skip "no changes needed"
    fi

    printf 'Done\n'
    return 0
}
