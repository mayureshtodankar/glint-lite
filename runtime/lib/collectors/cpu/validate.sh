# Validation/status classification for cpu (P4 lifecycle)

cpu_validate() {
    _info=${1:-${GLINT_CPU:-}}
    IFS='|' read -r _model _cores _usage _temp _tmin _tmax _freq <<EOF
$_info
EOF

    _status=SUCCESS
    _reason=success
    _message=""
    _backend=proc

    if [ -z "$_info" ] || [ -z "$_model" ] 2>/dev/null; then
        _status=UNAVAILABLE
        _reason=empty_discovery
        _message="CPU collector returned empty payload"
    elif ! [ "${_cores:-0}" -gt 0 ] 2>/dev/null; then
        _status=WARNING
        _reason=partial_data
        _message="CPU core count unavailable"
    elif ! [ "${_usage:-0}" -ge 0 ] 2>/dev/null; then
        _status=WARNING
        _reason=partial_data
        _message="CPU usage unavailable"
    fi

    if type glint_state_set >/dev/null 2>&1; then
        glint_state_set CPU STATUS "$_status"
        glint_state_set CPU REASON "$_reason"
        glint_state_set CPU MESSAGE "$_message"
        glint_state_set CPU BACKEND "$_backend"
        glint_state_set CPU DATA "$_info"
    fi
}
