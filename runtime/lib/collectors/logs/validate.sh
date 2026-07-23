# Validation/status classification for logs/activity (P4 lifecycle)

_logs_activity_count() {
    printf '%s\n' "$1" | sed '/^$/d' | wc -l | tr -d ' '
}

logs_validate() {
    _rows=${1:-${GLINT_ACTIVITY_ROWS:-}}
    _log="${GLINT_DATA}/glint.log"
    _status=SUCCESS
    _reason=success
    _message=""
    _backend=file
    _count=$(_logs_activity_count "$_rows")

    if [ "$_count" -gt 0 ] 2>/dev/null; then
        :
    elif [ -r "$_log" ] 2>/dev/null; then
        _reason=no_recent_activity
        _message="Activity log readable but no recent entries"
    elif [ -e "$_log" ] 2>/dev/null && ! [ -r "$_log" ] 2>/dev/null; then
        _status=PERMISSION_DENIED
        _reason=log_permission_denied
        _message="Cannot read activity log"
    elif [ ! -d "${GLINT_DATA}" ] 2>/dev/null; then
        _status=UNAVAILABLE
        _reason=data_dir_unavailable
        _message="Activity data directory unavailable"
    else
        _status=UNAVAILABLE
        _reason=empty_discovery
        _message="No activity log entries found"
    fi

    if type glint_state_set >/dev/null 2>&1; then
        glint_state_set LOGS STATUS "$_status"
        glint_state_set LOGS REASON "$_reason"
        glint_state_set LOGS MESSAGE "$_message"
        glint_state_set LOGS BACKEND "$_backend"
        glint_state_set LOGS DATA "$_rows"
    fi
}
