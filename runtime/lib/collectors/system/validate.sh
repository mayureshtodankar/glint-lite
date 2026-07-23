# Validation/status classification for system (P4 lifecycle)

system_validate() {
    _info=${1:-${GLINT_SYSTEM:-}}
    IFS='|' read -r _host _os _kern _arch _up _load <<EOF
$_info
EOF

    _status=SUCCESS
    _reason=success
    _message=""
    _backend=proc

    if [ -z "$_info" ] || [ -z "$_host" ] 2>/dev/null; then
        if [ -e /proc/uptime ] 2>/dev/null && ! [ -r /proc/uptime ] 2>/dev/null; then
            _status=PERMISSION_DENIED
            _reason=proc_permission_denied
            _message="Cannot read /proc/uptime"
        else
            _status=UNAVAILABLE
            _reason=empty_discovery
            _message="System collector returned empty payload"
        fi
    elif [ "${_kern:-unknown}" = unknown ] 2>/dev/null \
        || [ "${_arch:-unknown}" = unknown ] 2>/dev/null; then
        _status=WARNING
        _reason=partial_data
        _message="Kernel or architecture unavailable"
    fi

    if type glint_state_set >/dev/null 2>&1; then
        glint_state_set SYSTEM STATUS "$_status"
        glint_state_set SYSTEM REASON "$_reason"
        glint_state_set SYSTEM MESSAGE "$_message"
        glint_state_set SYSTEM BACKEND "$_backend"
        glint_state_set SYSTEM DATA "$_info"
    fi
}
