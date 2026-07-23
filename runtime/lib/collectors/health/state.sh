# Sync runtime state from legacy collection + diagnostics (P3)

health_sync_domain_state() {
    _domain=$1
    _has_data=$2

    if [ "$_domain" = SERVICES ] && [ "$_has_data" -eq 0 ] 2>/dev/null; then
        if type _services_cache_load_relaxed >/dev/null 2>&1 \
            && _services_cache_load_relaxed; then
            _has_data=1
            glint_state_set SERVICES DATA "${GLINT_SERVICE_DATA:-}" 2>/dev/null || true
        fi
    fi

    if [ "$_has_data" -eq 1 ] 2>/dev/null; then
        glint_state_set "$_domain" STATUS SUCCESS
        glint_state_set "$_domain" REASON success
        glint_state_set "$_domain" MESSAGE ""
        return 0
    fi

    if type diagnostics_probe_collector >/dev/null 2>&1; then
        diagnostics_probe_collector "$_domain" 2>/dev/null || true
        return 0
    fi

    glint_state_set "$_domain" STATUS UNAVAILABLE
    glint_state_set "$_domain" REASON empty_discovery
    glint_state_set "$_domain" MESSAGE ""
}

health_sync_states() {
    if [ "${GLINT_HEALTH_STATE_SYNCED:-0}" -eq 1 ] 2>/dev/null; then
        return 0
    fi

    _cpu_data=0
    [ -n "${GLINT_CPU:-}" ] && _cpu_data=1
    health_sync_domain_state CPU "$_cpu_data"

    _mem_data=0
    [ -n "${GLINT_MEM:-}" ] && _mem_data=1
    health_sync_domain_state MEMORY "$_mem_data"

    _storage_data=0
    [ -n "${GLINT_STORAGE_FS:-}" ] && _storage_data=1
    health_sync_domain_state STORAGE "$_storage_data"

    _net_data=0
    if [ -n "${GLINT_NET_SUMMARY:-}" ] || [ -n "${GLINT_NET_IFACES:-}" ]; then
        _net_data=1
    fi
    health_sync_domain_state NETWORK "$_net_data"

    _svc_data=0
    [ -n "${GLINT_SERVICE_DATA:-}" ] && _svc_data=1
    health_sync_domain_state SERVICES "$_svc_data"

    _sys_data=0
    [ -n "${GLINT_SYSTEM:-}" ] && _sys_data=1
    health_sync_domain_state SYSTEM "$_sys_data"

    GLINT_HEALTH_STATE_SYNCED=1
}

health_overall_detail() {
    _worst_level=$1
    case "$_worst_level" in
        permission_denied)
            for _domain in STORAGE NETWORK SERVICES CPU MEMORY; do
                _status=$(glint_state_get "$_domain" STATUS 2>/dev/null) || _status=""
                if [ "$_status" = PERMISSION_DENIED ] 2>/dev/null; then
                    _detail=$(health_detail_from_state "$_domain")
                    if [ -n "$_detail" ]; then
                        printf '%s: %s' "$_domain" "$_detail"
                        return 0
                    fi
                fi
            done
            printf 'Access blocked by permissions or security policy'
            ;;
        unsupported)
            for _domain in STORAGE NETWORK SERVICES; do
                _status=$(glint_state_get "$_domain" STATUS 2>/dev/null) || _status=""
                if [ "$_status" = UNSUPPORTED ] 2>/dev/null; then
                    _detail=$(health_detail_from_state "$_domain")
                    if [ -n "$_detail" ]; then
                        printf '%s: %s' "$_domain" "$_detail"
                        return 0
                    fi
                fi
            done
            printf 'Platform lacks required monitoring backend'
            ;;
        *)
            printf ''
            ;;
    esac
}
