# Diagnostics doctor rendering (P2)

_diagnostics_status_icon() {
    _status=$1
    case "$_status" in
        SUCCESS) printf '✓' ;;
        WARNING) printf '⚠' ;;
        CRITICAL) printf '✕' ;;
        PERMISSION_DENIED) printf '⚠' ;;
        UNAVAILABLE|UNSUPPORTED|NOT_IMPLEMENTED) printf '○' ;;
        *) printf '?' ;;
    esac
}

_diagnostics_status_label() {
    _status=$1
    case "$_status" in
        SUCCESS) printf 'OK' ;;
        PERMISSION_DENIED) printf 'Permission denied' ;;
        UNAVAILABLE) printf 'Unavailable' ;;
        UNSUPPORTED) printf 'Unsupported' ;;
        WARNING) printf 'Warning' ;;
        NOT_IMPLEMENTED) printf 'Not implemented' ;;
        *) printf '%s' "$_status" ;;
    esac
}

diagnostics_render_platform() {
    printf 'Platform\n'
    if [ "${GLINT_CONTEXT_READY:-0}" -eq 1 ] 2>/dev/null; then
        printf '  ✓ Architecture    %s\n' "${GLINT_ARCH:-unknown}"
        printf '  ✓ Init            %s\n' "${GLINT_INIT:-unknown}"
        printf '  ✓ Package Manager %s\n' "${GLINT_PKG_MANAGER:-unknown}"
        printf '  ✓ Web Server      %s\n' "$(detect_web_server 2>/dev/null || printf unknown)"
        if type runtime_security_status >/dev/null 2>&1; then
            printf '  ✓ Security        %s\n' "$(runtime_security_status)"
        else
            printf '  ✓ Security        %s\n' "${GLINT_SECURITY:-none}"
        fi
        printf '  ✓ Runtime user    %s\n' "${GLINT_RUNTIME_USER:-unknown}"
        printf '  ✓ Install root    %s\n' "${GLINT_RUNTIME_ROOT:-$GLINT_ROOT}"
        printf '  ✓ Cache           %s\n' "${GLINT_RUNTIME_CACHE:-$GLINT_CACHE}"
    else
        printf '  ○ Context not initialized\n'
    fi
}

diagnostics_render_collector() {
    _domain=$1
    _label=$2
    _status=$(diagnostics_record_get "$_domain" STATUS)
    _reason=$(diagnostics_record_get "$_domain" REASON)
    _message=$(diagnostics_record_get "$_domain" MESSAGE)
    _backend=$(diagnostics_record_get "$_domain" BACKEND)
    _capability=$(diagnostics_record_get "$_domain" CAPABILITY)
    _permission=$(diagnostics_record_get "$_domain" PERMISSION)
    _fallback=$(diagnostics_record_get "$_domain" FALLBACK)
    _fallback_ok=$(diagnostics_record_get "$_domain" FALLBACK_OK)
    _count=$(diagnostics_record_get "$_domain" RESULT_COUNT)
    _icon=$(_diagnostics_status_icon "$_status")

    if [ "$_status" = SUCCESS ] 2>/dev/null && [ "$_count" -gt 0 ] 2>/dev/null; then
        printf '  %s %s (%s result(s), backend: %s)\n' "$_icon" "$_label" "$_count" "$_backend"
        return 0
    fi

    printf '  %s %s\n' "$_icon" "$_label"
    if [ "$_status" != SUCCESS ] 2>/dev/null || [ "$_count" -eq 0 ] 2>/dev/null; then
        printf '      Status:     %s\n' "$(_diagnostics_status_label "$_status")"
        if [ -n "$_reason" ] && [ "$_reason" != success ] 2>/dev/null; then
            printf '      Reason:     %s\n' "$_reason"
        fi
        if [ -n "$_message" ]; then
            printf '      Detail:     %s\n' "$_message"
        fi
    fi
    printf '      Backend:    %s\n' "$_backend"
    if [ -n "$_capability" ]; then
        printf '      Capability: %s\n' "$_capability"
    fi
    if [ "$_permission" != ok ] && [ "$_permission" != n/a ] 2>/dev/null; then
        printf '      Permission: %s\n' "$_permission"
    fi
    if [ "$_fallback" != none ] && [ -n "$_fallback" ] 2>/dev/null; then
        printf '      Fallback:   %s (%s)\n' "$_fallback" "$_fallback_ok"
    fi
    printf '      Result:     %s\n' "$_count"
}

diagnostics_render_collectors() {
    printf 'Collectors\n'
    diagnostics_render_collector CPU CPU
    diagnostics_render_collector MEMORY Memory
    diagnostics_render_collector STORAGE Storage
    diagnostics_render_collector NETWORK Network
    diagnostics_render_collector SERVICES Services
    diagnostics_render_collector SYSTEM System
    diagnostics_render_collector LOGS Logs
}

diagnostics_render_doctor() {
    diagnostics_probe_all
    diagnostics_render_platform
    printf '\n'
    diagnostics_render_collectors
}

diagnostics_render_collector_only() {
    _name=$1
    case "$_name" in
        cpu|CPU) _domain=CPU ;;
        memory|MEMORY) _domain=MEMORY ;;
        storage|STORAGE) _domain=STORAGE ;;
        network|NETWORK) _domain=NETWORK ;;
        services|SERVICES) _domain=SERVICES ;;
        system|SYSTEM) _domain=SYSTEM ;;
        logs|LOGS) _domain=LOGS ;;
        *) return 1 ;;
    esac
    diagnostics_record_reset "$_domain"
    diagnostics_probe_collector "$_domain"
    diagnostics_render_collector "$_domain" "$_domain"
    if [ "$_domain" = STORAGE ] && type storage_diag_footer >/dev/null 2>&1; then
        storage_diag_footer
    fi
    return 0
}
