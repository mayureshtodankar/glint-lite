# Validation/status classification for services (P4 lifecycle)

services_validate() {
    _svc_data=${1:-${GLINT_SERVICE_DATA:-}}
    _count=$(_services_line_count "$_svc_data")
    _backend=$(init_detect 2>/dev/null) || _backend=unknown
    _status=SUCCESS
    _reason=success
    _message=""

    if [ "$_count" -gt 0 ] 2>/dev/null; then
        :
    elif [ "${AUTO_DETECT_SERVICES:-1}" = "0" ] \
        && [ -z "${MONITOR_SERVICES:-}" ]; then
        _reason=monitoring_disabled
        _message="Service monitoring disabled"
    elif [ "${GLINT_SVC_DISCOVERED_COUNT:-0}" -eq 0 ] 2>/dev/null \
        && [ "${AUTO_DETECT_SERVICES:-1}" = "1" ] \
        && [ -z "${MONITOR_SERVICES:-}" ]; then
        _status=UNAVAILABLE
        _reason=empty_discovery
        _message="No services discovered"
    elif [ "$_backend" = unknown ] 2>/dev/null; then
        if init_has_systemd || systemd_bin >/dev/null 2>&1; then
            _backend=systemd
            _status=UNAVAILABLE
            _reason=empty_discovery
            _message="No services discovered"
        else
            _status=UNSUPPORTED
            _reason=init_unknown
            _message="Init system not detected"
        fi
    elif [ "$_backend" = systemd ] 2>/dev/null \
        && ! glint_cap_has SYSTEMCTL 2>/dev/null \
        && ! systemd_available 2>/dev/null; then
        _status=UNSUPPORTED
        _reason=systemd_unavailable
        _message="systemd backend not available"
    elif [ -z "$_svc_data" ]; then
        _status=UNAVAILABLE
        _reason=empty_discovery
        _message="No service status data"
    fi

    if type glint_state_set >/dev/null 2>&1; then
        glint_state_set SERVICES STATUS "$_status"
        glint_state_set SERVICES REASON "$_reason"
        glint_state_set SERVICES MESSAGE "$_message"
        glint_state_set SERVICES BACKEND "$_backend"
        glint_state_set SERVICES DATA "$_svc_data"
    fi
}

_services_collect_finalize() {
    GLINT_SERVICES_COLLECTED=1
    services_validate "${GLINT_SERVICE_DATA:-}"
}
