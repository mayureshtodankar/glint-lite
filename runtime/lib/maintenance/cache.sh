# Safe cache repairs — recreate, clear stale, rebuild. Never touch config.

glint_repair_cache() {
    _start=0
    _end=0
    _dur=0
    _changed_before=0
    _had_stale=0

    _changed_before=${GLINT_REPAIR_CHANGED:-0}
    _start=$(glint_maint_now_ms)
    GLINT_REPAIR_BACKEND=$(glint_maint_backend)

    printf 'Repairing cache...\n'

    if [ ! -d "${GLINT_CACHE}" ]; then
        mkdir -p "${GLINT_CACHE}" 2>/dev/null || {
            glint_maint_repair_fail "create ${GLINT_CACHE}"
            glint_maint_log cache directory FAILED 0 "$GLINT_REPAIR_BACKEND" \
                "unable to create cache directory"
            return 1
        }
        glint_maint_mark_changed
        glint_maint_repair_ok "cache directory created"
    else
        glint_maint_repair_ok "cache directory"
    fi

    if glint_maint_cache_stale; then
        _had_stale=1
    fi

    # Remove stale cache payloads only (never config/data logs).
    if [ -d "${GLINT_CACHE}" ]; then
        if [ "$_had_stale" -eq 1 ]; then
            for _f in "${GLINT_CACHE}"/*; do
                [ -e "$_f" ] || continue
                case "$_f" in
                    *.glint-cache-meta) continue ;;
                esac
                rm -f "$_f" 2>/dev/null || true
            done
            glint_maint_mark_changed
            glint_maint_repair_ok "stale cache removed"
        else
            glint_maint_repair_skip "cache payloads current"
        fi
    fi

    _meta_missing=0
    if [ ! -f "${GLINT_CACHE}/.glint-cache-meta" ]; then
        _meta_missing=1
    fi

    # Recreate metadata marker for collector version.
    if [ -d "${GLINT_CACHE}" ] && [ -w "${GLINT_CACHE}" ]; then
        _meta="${GLINT_CACHE}/.glint-cache-meta"
        _want="${COLLECTOR_VERSION:-1}"
        _have=$(sed -n '1p' "$_meta" 2>/dev/null || printf '')
        if [ "$_have" != "$_want" ]; then
            printf '%s\n' "$_want" > "$_meta" 2>/dev/null || true
            glint_maint_mark_changed
            glint_maint_repair_ok "cache metadata"
        else
            glint_maint_repair_skip "cache metadata"
        fi
    fi

    # Rebuild monitoring cache only after clearing stale entries or first meta create.
    if [ "$_had_stale" -eq 1 ] || [ "$_meta_missing" -eq 1 ]; then
        if type _seed_monitoring_cache >/dev/null 2>&1; then
            if _seed_monitoring_cache >/dev/null 2>&1; then
                glint_maint_mark_changed
                glint_maint_repair_ok "monitoring cache rebuilt"
            else
                glint_maint_repair_skip "monitoring cache seed skipped"
            fi
        elif type collect_services >/dev/null 2>&1; then
            collect_services 2>/dev/null || true
            glint_maint_mark_changed
            glint_maint_repair_ok "services collector primed"
        else
            glint_maint_repair_skip "rebuild (collectors unavailable)"
        fi
    else
        glint_maint_repair_skip "monitoring cache rebuild unnecessary"
    fi

    _end=$(glint_maint_now_ms)
    _dur=$((_end - _start))
    if [ "$_dur" -lt 0 ] 2>/dev/null; then
        _dur=0
    fi

    if [ "${GLINT_REPAIR_CHANGED}" -gt "$_changed_before" ] 2>/dev/null; then
        glint_maint_log cache tree SUCCESS "$_dur" "$GLINT_REPAIR_BACKEND" \
            "cache repaired"
    else
        glint_maint_log cache tree SUCCESS "$_dur" "$GLINT_REPAIR_BACKEND" \
            "cache already healthy"
        glint_maint_repair_skip "no changes needed"
    fi

    printf 'Done\n'
    return 0
}
