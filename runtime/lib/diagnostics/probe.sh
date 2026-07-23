# Collector diagnostics probes (P2)

_diagnostics_cap_summary() {
    _parts=$1
    _out=""
    for _cap in $_parts; do
        if glint_cap_has "$_cap" 2>/dev/null; then
            _out="${_out}${_cap}=1 "
        else
            _out="${_out}${_cap}=0 "
        fi
    done
    printf '%s' "$_out" | sed 's/ $//'
}

_diagnostics_path_permission() {
    _path=$1
    if [ -r "$_path" ] 2>/dev/null; then
        printf 'ok'
        return 0
    fi
    if [ -e "$_path" ] 2>/dev/null && ! [ -r "$_path" ] 2>/dev/null; then
        if glint_cap_has SELINUX 2>/dev/null \
            && [ "$(getenforce 2>/dev/null)" = "Enforcing" ]; then
            printf 'denied_selinux'
        else
            printf 'denied'
        fi
        return 0
    fi
    printf 'unavailable'
}

_diagnostics_probe_cpu() {
    _cap=$(_diagnostics_cap_summary "PROC")
    _perm=$(_diagnostics_path_permission /proc/stat)
    _backend=proc
    _status=UNAVAILABLE
    _reason=proc_unavailable
    _message=""
    _count=0

    if [ "$_perm" = "denied" ] || [ "$_perm" = "denied_selinux" ]; then
        _status=PERMISSION_DENIED
        _reason=proc_permission_denied
        _message="Cannot read /proc/stat"
        diagnostics_record CPU "$_status" "$_reason" "$_message" "$_backend" \
            "$_cap" "$_perm" none n/a 0
        return 0
    fi

    if type get_cpu_info >/dev/null 2>&1; then
        GLINT_CPU=""
        _info=$(get_cpu_info 2>/dev/null) || _info=""
        if [ -n "$_info" ]; then
            _status=SUCCESS
            _reason=success
            _count=1
            glint_state_set CPU DATA "$_info" 2>/dev/null || true
        fi
    fi

    diagnostics_record CPU "$_status" "$_reason" "$_message" "$_backend" \
        "$_cap" "$_perm" none n/a "$_count"
}

_diagnostics_probe_memory() {
    _cap=$(_diagnostics_cap_summary "PROC")
    _perm=$(_diagnostics_path_permission /proc/meminfo)
    _backend=proc
    _status=UNAVAILABLE
    _reason=proc_unavailable
    _message=""
    _count=0

    if [ "$_perm" = "denied" ] || [ "$_perm" = "denied_selinux" ]; then
        _status=PERMISSION_DENIED
        _reason=proc_permission_denied
        _message="Cannot read /proc/meminfo"
        diagnostics_record MEMORY "$_status" "$_reason" "$_message" "$_backend" \
            "$_cap" "$_perm" none n/a 0
        return 0
    fi

    if type get_memory_info >/dev/null 2>&1; then
        GLINT_MEM=""
        _info=$(get_memory_info 2>/dev/null) || _info=""
        if [ -n "$_info" ]; then
            _status=SUCCESS
            _reason=success
            _count=1
            glint_state_set MEMORY DATA "$_info" 2>/dev/null || true
        fi
    fi

    diagnostics_record MEMORY "$_status" "$_reason" "$_message" "$_backend" \
        "$_cap" "$_perm" none n/a "$_count"
}

_diagnostics_probe_storage() {
    _cap=$(_diagnostics_cap_summary "PROC DF STAT")
    _perm=$(_diagnostics_path_permission /proc/mounts)
    _backend=proc+df
    _fallback=stat
    _fallback_ok=no
    _status=UNAVAILABLE
    _reason=empty_discovery
    _message=""
    _count=0

    if [ "$_perm" = "denied" ] || [ "$_perm" = "denied_selinux" ]; then
        _status=PERMISSION_DENIED
        _reason=proc_permission_denied
        _message="Cannot read /proc/mounts"
        diagnostics_record STORAGE "$_status" "$_reason" "$_message" "$_backend" \
            "$_cap" "$_perm" "$_fallback" "$_fallback_ok" 0
        return 0
    fi

    if ! glint_cap_has DF 2>/dev/null; then
        _backend=proc+stat
        if glint_cap_has STAT 2>/dev/null; then
            _fallback_ok=partial
        fi
    elif ! platform_storage_df_ok 2>/dev/null; then
        _backend=proc+stat
        if platform_storage_use_stat 2>/dev/null; then
            _fallback_ok=yes
        else
            _fallback_ok=no
        fi
    fi

    if type collect_storage >/dev/null 2>&1; then
        GLINT_STORAGE_FS=""
        collect_storage || true
        _fs="${GLINT_STORAGE_FS:-}"
        _count=$(_storage_row_count "$_fs")
        if [ "$_count" -gt 0 ] 2>/dev/null; then
            _status=SUCCESS
            _reason=success
            _message=""
            glint_state_set STORAGE DATA "$_fs" 2>/dev/null || true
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
            _perm=denied_selinux
        elif type storage_build_empty_message >/dev/null 2>&1; then
            _message=$(storage_build_empty_message)
        elif [ -n "$(glint_state_get STORAGE MESSAGE 2>/dev/null)" ]; then
            _message=$(glint_state_get STORAGE MESSAGE 2>/dev/null)
        fi
    elif type get_storage_filesystems >/dev/null 2>&1; then
        GLINT_STORAGE_FS=""
        _fs=$(get_storage_filesystems 2>/dev/null) || _fs=""
        _count=$(printf '%s\n' "$_fs" | awk -F'|' 'NF >= 4 && $1 ~ /^\// { n++ } END { print n + 0 }')
        if [ "$_count" -gt 0 ] 2>/dev/null; then
            _status=SUCCESS
            _reason=success
            glint_state_set STORAGE DATA "$_fs" 2>/dev/null || true
        elif ! glint_cap_has PROC 2>/dev/null; then
            _status=UNSUPPORTED
            _reason=proc_unavailable
            _message="PROC capability unavailable"
        fi
    fi

    diagnostics_record STORAGE "$_status" "$_reason" "$_message" "$_backend" \
        "$_cap" "$_perm" "$_fallback" "$_fallback_ok" "$_count"
}

_diagnostics_probe_network() {
    _cap=$(_diagnostics_cap_summary "IP PROC SYS")
    _perm=ok
    _backend=ip
    _fallback=none
    _fallback_ok=n/a
    _status=UNAVAILABLE
    _reason=empty_discovery
    _message=""
    _count=0

    if glint_cap_network_ip_ok 2>/dev/null; then
        _backend=ip
    else
        _backend=sysfs+proc
        _fallback=sysfs+proc
        if [ -d /sys/class/net ] 2>/dev/null || safe_read /proc/net/dev >/dev/null 2>&1; then
            _fallback_ok=yes
        else
            _fallback_ok=no
            if glint_cap_has SELINUX 2>/dev/null \
                && [ "$(getenforce 2>/dev/null)" = "Enforcing" ]; then
                _perm=denied_selinux
                _status=PERMISSION_DENIED
                _reason=ip_selinux_denied
                _message="ip blocked under SELinux Enforcing; sysfs/proc fallback failed"
            fi
        fi
    fi

    if [ "$_status" != PERMISSION_DENIED ] && type collect_network >/dev/null 2>&1; then
        GLINT_NET_READY=0
        GLINT_NET_SUMMARY=""
        GLINT_NET_IFACES=""
        collect_network 2>/dev/null || true
        _count=$(printf '%s\n' "${GLINT_NET_IFACES:-}" | sed '/^$/d' | wc -l | tr -d ' ')
        if [ "$_count" -gt 0 ] 2>/dev/null; then
            _status=SUCCESS
            _reason=success
            glint_state_set NETWORK DATA "${GLINT_NET_SUMMARY:-}" 2>/dev/null || true
        elif [ -n "${GLINT_NET_SUMMARY:-}" ]; then
            _status=WARNING
            _reason=partial_data
            _message="Summary present but no active interfaces"
            _count=0
        fi
    fi

    diagnostics_record NETWORK "$_status" "$_reason" "$_message" "$_backend" \
        "$_cap" "$_perm" "$_fallback" "$_fallback_ok" "$_count"
}

_diagnostics_probe_services() {
    _init=${GLINT_INIT:-unknown}
    if [ "$_init" = unknown ] && type init_detect >/dev/null 2>&1; then
        _init=$(init_detect 2>/dev/null) || _init=unknown
    fi
    _backend=$_init
    _cap=$(_diagnostics_cap_summary "SYSTEMCTL OPENRC SYSV RUNIT S6")
    _perm=ok
    _fallback=sysv
    _fallback_ok=n/a
    _status=UNAVAILABLE
    _reason=empty_discovery
    _message=""
    _count=0

    case "$_init" in
        systemd)
            if ! glint_cap_has SYSTEMCTL 2>/dev/null && ! systemd_available 2>/dev/null; then
                _status=UNSUPPORTED
                _reason=systemd_unavailable
                _message="systemd backend not available"
            fi
            ;;
        openrc)
            if ! glint_cap_has OPENRC 2>/dev/null; then
                _status=UNSUPPORTED
                _reason=openrc_unavailable
            fi
            ;;
        unknown)
            if init_has_systemd 2>/dev/null \
                || systemd_bin >/dev/null 2>&1; then
                _init=systemd
                _backend=systemd
                _status=UNAVAILABLE
                _reason=empty_discovery
                _message=""
            else
                _status=UNSUPPORTED
                _reason=init_unknown
                _message="Init system not detected"
            fi
            ;;
    esac

    if [ "$_status" != UNSUPPORTED ] && type collect_services >/dev/null 2>&1; then
        GLINT_SERVICE_DATA=""
        GLINT_SVC_DETECTED=""
        collect_services 0 read 2>/dev/null || true
        if type _services_line_count >/dev/null 2>&1; then
            _count=$(_services_line_count "${GLINT_SERVICE_DATA:-}")
        else
            _count=$(printf '%s\n' "${GLINT_SERVICE_DATA:-}" | sed '/^$/d' | wc -l | tr -d ' ')
        fi
        if [ "$_count" -gt 0 ] 2>/dev/null; then
            _status=SUCCESS
            _reason=success
            glint_state_set SERVICES DATA "${GLINT_SERVICE_DATA:-}" 2>/dev/null || true
        elif type _services_cache_load_relaxed >/dev/null 2>&1 \
            && _services_cache_load_relaxed; then
            _count=$(_services_line_count "${GLINT_SERVICE_DATA:-}")
            _status=SUCCESS
            _reason=success
            _message=""
            glint_state_set SERVICES DATA "${GLINT_SERVICE_DATA:-}" 2>/dev/null || true
        elif type init_list_running_units >/dev/null 2>&1; then
            _units=$(init_list_running_units 2>/dev/null) || _units=""
            if [ -z "$_units" ] && [ "$_init" = systemd ]; then
                _perm=denied
                _status=PERMISSION_DENIED
                _reason=systemd_permission_denied
                _message="systemctl list-units returned no data"
            fi
        fi
    fi

    diagnostics_record SERVICES "$_status" "$_reason" "$_message" "$_backend" \
        "$_cap" "$_perm" "$_fallback" "$_fallback_ok" "$_count"
}

_diagnostics_probe_system() {
    _cap=$(_diagnostics_cap_summary "PROC UNAME HOSTNAME")
    _perm=$(_diagnostics_path_permission /proc/uptime)
    _backend=proc
    _status=UNAVAILABLE
    _reason=empty_discovery
    _message=""
    _count=0

    if [ "$_perm" = "denied" ] || [ "$_perm" = "denied_selinux" ]; then
        _status=PERMISSION_DENIED
        _reason=proc_permission_denied
        _message="Cannot read /proc/uptime"
        diagnostics_record SYSTEM "$_status" "$_reason" "$_message" "$_backend" \
            "$_cap" "$_perm" none n/a 0
        return 0
    fi

    if type collect_system >/dev/null 2>&1; then
        GLINT_SYSTEM=""
        collect_system 2>/dev/null || true
        _status=$(glint_state_get SYSTEM STATUS 2>/dev/null) || _status=UNAVAILABLE
        _reason=$(glint_state_get SYSTEM REASON 2>/dev/null) || _reason=empty_discovery
        _message=$(glint_state_get SYSTEM MESSAGE 2>/dev/null) || _message=""
        if [ -n "${GLINT_SYSTEM:-}" ]; then
            _count=1
        fi
    elif type get_system_info >/dev/null 2>&1; then
        GLINT_SYSTEM=""
        _info=$(get_system_info 2>/dev/null) || _info=""
        if [ -n "$_info" ]; then
            _status=SUCCESS
            _reason=success
            _count=1
            glint_state_set SYSTEM DATA "$_info" 2>/dev/null || true
        fi
    fi

    diagnostics_record SYSTEM "$_status" "$_reason" "$_message" "$_backend" \
        "$_cap" "$_perm" none n/a "$_count"
}

_diagnostics_probe_logs() {
    _log="${GLINT_DATA}/glint.log"
    _cap=""
    _perm=$(_diagnostics_path_permission "$_log")
    _backend=file
    _fallback=none
    _fallback_ok=n/a
    _status=UNAVAILABLE
    _reason=empty_discovery
    _message=""
    _count=0

    if [ -e "$_log" ] 2>/dev/null && ! [ -r "$_log" ] 2>/dev/null; then
        _status=PERMISSION_DENIED
        _reason=log_permission_denied
        _message="Cannot read activity log"
        _perm=denied
        diagnostics_record LOGS "$_status" "$_reason" "$_message" "$_backend" \
            "$_cap" "$_perm" "$_fallback" "$_fallback_ok" 0
        return 0
    fi

    if type collect_logs >/dev/null 2>&1; then
        GLINT_ACTIVITY_ROWS=""
        collect_logs 2>/dev/null || true
        _status=$(glint_state_get LOGS STATUS 2>/dev/null) || _status=UNAVAILABLE
        _reason=$(glint_state_get LOGS REASON 2>/dev/null) || _reason=empty_discovery
        _message=$(glint_state_get LOGS MESSAGE 2>/dev/null) || _message=""
        if [ -n "${GLINT_ACTIVITY_ROWS:-}" ]; then
            _count=$(printf '%s\n' "$GLINT_ACTIVITY_ROWS" | sed '/^$/d' | wc -l | tr -d ' ')
        fi
    fi

    diagnostics_record LOGS "$_status" "$_reason" "$_message" "$_backend" \
        "$_cap" "$_perm" "$_fallback" "$_fallback_ok" "$_count"
}

_diagnostics_load_collectors() {
    # shellcheck disable=SC1091
    . "${GLINT_ROOT}/lib/cpu.sh"
    # shellcheck disable=SC1091
    . "${GLINT_ROOT}/lib/memory.sh"
    # shellcheck disable=SC1091
    . "${GLINT_ROOT}/lib/storage.sh"
    # shellcheck disable=SC1091
    . "${GLINT_ROOT}/lib/network.sh"
    # shellcheck disable=SC1091
    . "${GLINT_ROOT}/lib/system.sh"
    # shellcheck disable=SC1091
    . "${GLINT_ROOT}/lib/logs.sh"
}

diagnostics_probe_collector() {
    _domain=$1
    case "$_domain" in
        CPU) _diagnostics_probe_cpu ;;
        MEMORY) _diagnostics_probe_memory ;;
        STORAGE) _diagnostics_load_collectors; _diagnostics_probe_storage ;;
        NETWORK) _diagnostics_load_collectors; _diagnostics_probe_network ;;
        SERVICES) _diagnostics_probe_services ;;
        SYSTEM) _diagnostics_load_collectors; _diagnostics_probe_system ;;
        LOGS) _diagnostics_load_collectors; _diagnostics_probe_logs ;;
        *) return 1 ;;
    esac
}

diagnostics_probe_all() {
    diagnostics_reset_all
    _diagnostics_load_collectors
    for _domain in SYSTEM CPU MEMORY STORAGE NETWORK SERVICES LOGS; do
        diagnostics_probe_collector "$_domain"
    done
    GLINT_DIAG_READY=1
    return 0
}
