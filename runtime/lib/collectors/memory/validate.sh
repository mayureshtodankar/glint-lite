# Validation/status classification for memory (P4 lifecycle)

memory_validate() {
    _info=${1:-${GLINT_MEM:-}}
    IFS='|' read -r _rt _ru _ra _rp _st _su _sf _sp _zt _zu _zp <<EOF
$_info
EOF

    _status=SUCCESS
    _reason=success
    _message=""
    _backend=proc

    if [ -z "$_info" ]; then
        _status=UNAVAILABLE
        _reason=empty_discovery
        _message="Memory collector returned empty payload"
    elif ! [ "${_rt:-0}" -gt 0 ] 2>/dev/null; then
        if [ -e /proc/meminfo ] 2>/dev/null && ! [ -r /proc/meminfo ] 2>/dev/null; then
            _status=PERMISSION_DENIED
            _reason=proc_permission_denied
            _message="Cannot read /proc/meminfo"
        else
            _status=UNAVAILABLE
            _reason=proc_unavailable
            _message="Memory metrics unavailable"
        fi
    elif ! [ "${_rp:-0}" -ge 0 ] 2>/dev/null; then
        _status=WARNING
        _reason=partial_data
        _message="RAM usage percent unavailable"
    fi

    if type glint_state_set >/dev/null 2>&1; then
        glint_state_set MEMORY STATUS "$_status"
        glint_state_set MEMORY REASON "$_reason"
        glint_state_set MEMORY MESSAGE "$_message"
        glint_state_set MEMORY BACKEND "$_backend"
        glint_state_set MEMORY DATA "$_info"
    fi
}
