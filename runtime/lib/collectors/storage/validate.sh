# Validation/status classification for storage (P4 lifecycle)

_storage_line_count() {
    printf '%s\n' "$1" | sed '/^$/d' | wc -l | tr -d ' '
}

storage_validate() {
    _fs=${1:-${GLINT_STORAGE_FS:-}}
    _status=SUCCESS
    _reason=success
    _message=""
    _backend=proc+df

    if platform_storage_use_df 2>/dev/null; then
        _backend=proc+df
    elif platform_storage_use_stat 2>/dev/null; then
        _backend=proc+stat
    fi

    _count=$(_storage_row_count "$_fs")
    if [ "$_count" -eq 0 ] 2>/dev/null; then
        if [ -e /proc/mounts ] 2>/dev/null && ! [ -r /proc/mounts ] 2>/dev/null; then
            _status=PERMISSION_DENIED
            _reason=proc_permission_denied
            _message="Cannot read /proc/mounts"
        elif ! glint_cap_has PROC 2>/dev/null; then
            _status=UNSUPPORTED
            _reason=proc_unavailable
            _message="PROC capability unavailable"
        elif [ "${GLINT_STORAGE_SCAN_PHASE:-}" = proc_mounts_unreadable ]; then
            _status=PERMISSION_DENIED
            _reason=proc_permission_denied
            _message="Cannot read /proc/mounts"
        elif ! platform_storage_use_df 2>/dev/null \
            && ! platform_storage_use_stat 2>/dev/null \
            && glint_cap_has SELINUX 2>/dev/null \
            && [ "$(getenforce 2>/dev/null)" = "Enforcing" ]; then
            _status=PERMISSION_DENIED
            _reason=selinux_denied
            _message="Storage metrics blocked under SELinux Enforcing (df and stat failed)"
            if type storage_build_empty_message >/dev/null 2>&1; then
                _message=$(storage_build_empty_message)
            fi
        else
            _status=UNAVAILABLE
            _reason=empty_discovery
            if type storage_build_empty_message >/dev/null 2>&1; then
                _message=$(storage_build_empty_message)
            else
                _message="No monitorable filesystems discovered"
            fi
        fi
    fi

    if type glint_state_set >/dev/null 2>&1; then
        glint_state_set STORAGE STATUS "$_status"
        glint_state_set STORAGE REASON "$_reason"
        glint_state_set STORAGE MESSAGE "$_message"
        glint_state_set STORAGE BACKEND "$_backend"
        glint_state_set STORAGE DATA "$_fs"
    fi
}
