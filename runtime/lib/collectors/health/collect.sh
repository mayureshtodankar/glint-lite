# Health calculations for Glint Lite

GLINT_METRICS_READY=0

_health_collect_step() {
    _name=$1
    _t=$(perf_now_ms)
    shift
    "$@" 2>/dev/null || true
    perf_record_section "$_name" $(( $(perf_now_ms) - _t ))
}

_metric_level_from_usage() {
    _val=$1
    _warn=$2
    _crit=$3

    if [ -z "$_val" ] || ! [ "$_val" -ge 0 ] 2>/dev/null; then
        printf 'unavailable'
        return
    fi
    if [ "$_val" -ge "$_crit" ] 2>/dev/null; then
        printf 'critical'
        return
    fi
    if [ "$_val" -ge "$_warn" ] 2>/dev/null; then
        printf 'warning'
        return
    fi
    printf 'ok'
}

_metric_level_from_temp() {
    _val=$1
    if [ -z "$_val" ] || [ "$_val" -lt 0 ] 2>/dev/null; then
        printf 'unavailable'
        return
    fi
    _metric_level_from_usage "$_val" "${TEMP_WARN:-70}" "${TEMP_CRIT:-80}"
}

_compute_disk_max_percent() {
    printf '%s\n' "$1" | awk -F'|' '{
        p = $4 + 0
        if (p > max) max = p
    } END { print max + 0 }'
}

_get_critical_service_data() {
    _data=""
    for _svc in $(get_critical_services); do
        _svc=$(_trim_service_name "$_svc") || continue
        _status=$(get_service_status "$_svc")
        _data="${_data}${_svc}|${_status}
"
    done
    printf '%s' "$_data" | sed '/^$/d'
}

_health_level_from_services() {
    _crit_list=$(_get_critical_service_data)
    if [ -z "$_crit_list" ]; then
        printf 'ok'
        return
    fi

    _failed=0
    _stopped=0
    _transient=0
    _running=0
    _actionable=0

    while IFS='|' read -r _svc _status; do
        [ -z "$_svc" ] && continue
        case "$_status" in
            failed)
                _failed=$((_failed + 1))
                _actionable=$((_actionable + 1))
                ;;
            stopped|missing|static|masked|unknown)
                _stopped=$((_stopped + 1))
                _actionable=$((_actionable + 1))
                ;;
            starting|stopping)
                _transient=$((_transient + 1))
                _actionable=$((_actionable + 1))
                ;;
            running)
                _running=$((_running + 1))
                _actionable=$((_actionable + 1))
                ;;
        esac
    done <<EOF
$_crit_list
EOF

    if [ "$_actionable" -eq 0 ] 2>/dev/null; then
        printf 'ok'
        return
    fi
    if [ "$_failed" -gt 0 ] 2>/dev/null; then
        printf 'critical'
        return
    fi
    if [ "$_stopped" -gt 0 ] 2>/dev/null || [ "$_transient" -gt 0 ] 2>/dev/null; then
        printf 'warning'
        return
    fi
    printf 'ok'
}

_service_health_detail() {
    if [ "${AUTO_DETECT_SERVICES:-1}" = "0" ] && [ -z "${MONITOR_SERVICES:-}" ]; then
        printf 'Monitoring Disabled'
        return
    fi

    case "$(detect_init_system)" in
        systemd)
            if ! platform_has_systemd; then
                printf 'Not Supported'
                return
            fi
            ;;
    esac

    _summary=$(get_service_summary)
    IFS='|' read -r _running _stopped _failed <<EOF
$_summary
EOF

    if [ "${_failed:-0}" -gt 0 ] 2>/dev/null; then
        printf '%s Failed' "$_failed"
        return
    fi
    if [ "${_stopped:-0}" -gt 0 ] 2>/dev/null; then
        printf '%s Stopped' "$_stopped"
        return
    fi
    _transient=0
    while IFS='|' read -r _svc _status; do
        [ -z "$_svc" ] && continue
        case "$_status" in
            starting|stopping) _transient=$((_transient + 1)) ;;
        esac
    done <<EOF
${GLINT_SERVICE_DATA:-}
EOF
    if [ "$_transient" -gt 0 ] 2>/dev/null; then
        printf '%s Transitioning' "$_transient"
        return
    fi
    if [ "${_running:-0}" -gt 0 ] 2>/dev/null; then
        if [ "${_stopped:-0}" -eq 0 ] 2>/dev/null \
            && [ "${_failed:-0}" -eq 0 ] 2>/dev/null; then
            if [ "${_running:-0}" -eq 1 ] 2>/dev/null; then
                printf '1 Running'
                return
            fi
            printf '%s Running' "$_running"
            return
        fi
    fi

    if [ -z "${GLINT_SERVICE_DATA:-}" ]; then
        printf 'No services detected'
        return
    fi
    printf 'No actionable services'
}

_health_level_from_monitored_services() {
    if [ -z "${GLINT_SERVICE_DATA:-}" ]; then
        printf 'unavailable'
        return
    fi
    _summary=$(get_service_summary)
    IFS='|' read -r _running _stopped _failed <<EOF
$_summary
EOF

    if [ "${_failed:-0}" -gt 0 ] 2>/dev/null; then
        printf 'critical'
        return
    fi

    _transient=0
    while IFS='|' read -r _svc _status; do
        [ -z "$_svc" ] && continue
        case "$_status" in
            starting|stopping) _transient=$((_transient + 1)) ;;
        esac
    done <<EOF
${GLINT_SERVICE_DATA:-}
EOF

    if [ "${_stopped:-0}" -gt 0 ] 2>/dev/null || [ "$_transient" -gt 0 ] 2>/dev/null; then
        printf 'warning'
        return
    fi
    if [ "${_running:-0}" -gt 0 ] 2>/dev/null; then
        printf 'ok'
        return
    fi
    printf 'ok'
}

_health_level_from_network() {
    if [ -z "${GLINT_NET_SUMMARY:-}" ]; then
        if [ -z "${GLINT_NET_IFACES:-}" ]; then
            printf 'offline'
        else
            printf 'unavailable'
        fi
        return
    fi
    IFS='|' read -r _host _primary _ip _gateway _dns _mac _speed _link _rssi <<EOF
${GLINT_NET_SUMMARY}
EOF
    if [ "${_primary:-Unknown}" = "Unknown" ]; then
        if [ -z "${GLINT_NET_IFACES:-}" ]; then
            printf 'offline'
            return
        fi
        printf 'unavailable'
        return
    fi
    if [ "${_link:-Unknown}" = "Disconnected" ] && [ "${_ip:-Unknown}" = "Unknown" ]; then
        printf 'offline'
        return
    fi
    if [ "${_ip:-Unknown}" = "Unknown" ]; then
        printf 'warning'
        return
    fi
    printf 'ok'
}

_network_health_detail() {
    if [ -z "${GLINT_NET_SUMMARY:-}" ]; then
        printf 'Unavailable'
        return
    fi
    IFS='|' read -r _host _primary _ip _gateway _dns _mac _speed _link _rssi <<EOF
${GLINT_NET_SUMMARY}
EOF
    if [ "${_ip:-Unknown}" != "Unknown" ]; then
        printf 'LAN %s' "$_ip"
        return
    fi
    if [ "${_primary:-Unknown}" != "Unknown" ]; then
        if [ "${_link:-Unknown}" = "Disconnected" ]; then
            printf '%s (disconnected)' "$_primary"
            return
        fi
        printf '%s (no IP)' "$_primary"
        return
    fi
    if [ -n "${GLINT_NET_IFACES:-}" ]; then
        printf 'Unavailable'
        return
    fi
    printf 'No link'
}

collect_health_data() {
    if [ "${GLINT_METRICS_READY:-0}" -eq 1 ]; then
        return 0
    fi

    GLINT_HEALTH_STATE_SYNCED=0

    _health_collect_step "System" _health_collect_system
    _health_collect_step "CPU" _health_collect_cpu
    _health_collect_step "Memory" _health_collect_memory
    _health_collect_step "Storage" _health_collect_storage
    _health_collect_step "Network" _health_collect_network
    _health_collect_step "Services" _health_collect_services
    _health_collect_step "Activity" _health_collect_activity
    _health_collect_step "Health" _compute_health_levels

    GLINT_METRICS_READY=1
}

_health_collect_system() {
    if type collect_system >/dev/null 2>&1; then
        collect_system 2>/dev/null || GLINT_SYSTEM=""
    else
        GLINT_SYSTEM=$(get_system_info 2>/dev/null) || GLINT_SYSTEM=""
    fi
    sync_live_uptime 2>/dev/null || true
}

_health_collect_cpu() {
    GLINT_CPU=$(get_cpu_info 2>/dev/null) || GLINT_CPU=""
}

_health_collect_memory() {
    GLINT_MEM=$(get_memory_info 2>/dev/null) || GLINT_MEM=""
}

_health_collect_storage() {
    GLINT_STORAGE_FS=$(get_storage_filesystems 2>/dev/null) || GLINT_STORAGE_FS=""
    if [ -n "${GLINT_STORAGE_FS:-}" ]; then
        GLINT_DISK_MAX=$(_compute_disk_max_percent "$GLINT_STORAGE_FS")
    else
        GLINT_DISK_MAX=""
    fi
    glint_trace health "storage filesystems=$(printf '%s\n' "${GLINT_STORAGE_FS:-}" | sed '/^$/d' | wc -l | tr -d ' ')"
}

_health_collect_services() {
    collect_services 0 read
    glint_trace health \
        "services count=$(_services_line_count "${GLINT_SERVICE_DATA:-}") state=${GLINT_SVC_CACHE_STATE:-unknown}"
}

_health_collect_network() {
    collect_network 2>/dev/null || true
    GLINT_NET_IFACES=${GLINT_NET_IFACES:-}
    GLINT_NET_SUMMARY=${GLINT_NET_SUMMARY:-}
    IFS='|' read -r GLINT_NET_HOST GLINT_NET_PRIMARY GLINT_NET_IP \
        GLINT_NET_GATEWAY GLINT_NET_DNS _rest <<EOF
${GLINT_NET_SUMMARY:-}
EOF
    GLINT_HOSTNAME=${GLINT_NET_HOST:-$(get_hostname 2>/dev/null || printf unknown)}
    glint_trace health \
        "network level=$(_health_level_from_network) primary=${GLINT_NET_PRIMARY:-Unknown} ip=${GLINT_NET_IP:-Unknown}"
}

_health_collect_activity() {
    if type collect_logs >/dev/null 2>&1; then
        collect_logs 2>/dev/null || true
    else
        record_system_boot 2>/dev/null || true
        get_recent_activity 10 >/dev/null 2>&1 || true
    fi
}

get_health_summary() {
    collect_health_data
    printf '%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s' \
        "${GLINT_HEALTH_OVERALL:-unknown}" \
        "${GLINT_HEALTH_CPU_LEVEL:-unavailable}" \
        "${GLINT_HEALTH_MEM_LEVEL:-unavailable}" \
        "${GLINT_HEALTH_DISK_LEVEL:-unavailable}" \
        "${GLINT_HEALTH_TEMP_LEVEL:-unavailable}" \
        "${GLINT_HEALTH_SERVICE_LEVEL:-ok}" \
        "${GLINT_HEALTH_NETWORK_LEVEL:-ok}" \
        "${GLINT_HEALTH_CPU_VAL:-0}" \
        "${GLINT_HEALTH_MEM_VAL:-0}" \
        "${GLINT_HEALTH_DISK_VAL:-0}" \
        "${GLINT_HEALTH_TEMP_VAL:--1}" \
        "${GLINT_HEALTH_SERVICE_DETAIL:-}" \
        "${GLINT_HEALTH_NETWORK_DETAIL:-}"
}

_health_check_json_field() {
    _level=$1
    _value=$2
    _detail=$3
    _domain=$4
    _reason=$(glint_state_get "$_domain" REASON 2>/dev/null) || _reason=""
    _api_level=$(health_api_level "$_level")

    if [ -n "$_detail" ]; then
        if [ -n "$_reason" ]; then
            printf '"level":"%s","value":%s,"reason":"%s","detail":"%s"' \
                "$(json_escape "$_api_level")" \
                "$_value" \
                "$(json_escape "$_reason")" \
                "$(json_escape "$_detail")"
        else
            printf '"level":"%s","value":%s,"detail":"%s"' \
                "$(json_escape "$_api_level")" \
                "$_value" \
                "$(json_escape "$_detail")"
        fi
    else
        if [ -n "$_reason" ] && [ "$_level" != ok ] 2>/dev/null; then
            printf '"level":"%s","value":%s,"reason":"%s"' \
                "$(json_escape "$_api_level")" \
                "$_value" \
                "$(json_escape "$_reason")"
        else
            printf '"level":"%s","value":%s' \
                "$(json_escape "$_api_level")" \
                "$_value"
        fi
    fi
}

_health_text_check_json() {
    _level=$1
    _detail=$2
    _domain=$3
    _reason=$(glint_state_get "$_domain" REASON 2>/dev/null) || _reason=""
    _api_level=$(health_api_level "$_level")

    if [ -n "$_detail" ]; then
        if [ -n "$_reason" ]; then
            printf '"level":"%s","reason":"%s","detail":"%s"' \
                "$(json_escape "$_api_level")" \
                "$(json_escape "$_reason")" \
                "$(json_escape "$_detail")"
        else
            printf '"level":"%s","detail":"%s"' \
                "$(json_escape "$_api_level")" \
                "$(json_escape "$_detail")"
        fi
    else
        printf '"level":"%s"' "$(json_escape "$_api_level")"
    fi
}

get_health_json() {
    collect_health_data
    _overall=$(health_api_level "${GLINT_HEALTH_OVERALL:-unknown}")
    _cpu=$(_health_check_json_field "${GLINT_HEALTH_CPU_LEVEL:-unavailable}" \
        "${GLINT_HEALTH_CPU_VAL:-0}" "" CPU)
    _mem=$(_health_check_json_field "${GLINT_HEALTH_MEM_LEVEL:-unavailable}" \
        "${GLINT_HEALTH_MEM_VAL:-0}" "" MEMORY)
    _disk=$(_health_check_json_field "${GLINT_HEALTH_DISK_LEVEL:-unavailable}" \
        "${GLINT_HEALTH_DISK_VAL:-0}" "${GLINT_HEALTH_DISK_DETAIL:-}" STORAGE)
    _temp=$(_health_check_json_field "${GLINT_HEALTH_TEMP_LEVEL:-unavailable}" \
        "${GLINT_HEALTH_TEMP_VAL:--1}" "" CPU)
    _svc=$(_health_text_check_json "${GLINT_HEALTH_SERVICE_LEVEL:-ok}" \
        "${GLINT_HEALTH_SERVICE_DETAIL:-}" SERVICES)
    _net=$(_health_text_check_json "${GLINT_HEALTH_NETWORK_LEVEL:-ok}" \
        "${GLINT_HEALTH_NETWORK_DETAIL:-}" NETWORK)

    if [ -n "${GLINT_HEALTH_OVERALL_DETAIL:-}" ]; then
        printf '{"status":"%s","detail":"%s","checks":{"cpu":{%s},"memory":{%s},"storage":{%s},"temperature":{%s},"services":{%s},"network":{%s}}}' \
            "$(json_escape "$_overall")" \
            "$(json_escape "${GLINT_HEALTH_OVERALL_DETAIL}")" \
            "$_cpu" "$_mem" "$_disk" "$_temp" "$_svc" "$_net"
    else
        printf '{"status":"%s","checks":{"cpu":{%s},"memory":{%s},"storage":{%s},"temperature":{%s},"services":{%s},"network":{%s}}}' \
            "$(json_escape "$_overall")" \
            "$_cpu" "$_mem" "$_disk" "$_temp" "$_svc" "$_net"
    fi
}

render_health_banner() {
    _host=${GLINT_HOSTNAME:-unknown}
    _uptime=$(format_uptime "${GLINT_UPTIME_SEC:-0}")
    _refresh_time=$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || printf 'Unknown')
    _overall=${GLINT_HEALTH_OVERALL:-unknown}
    _label=$(health_display_label "$_overall")
    _subtitle=$(health_subtitle "$_overall" "${GLINT_HEALTH_OVERALL_DETAIL:-}")
    _overall_css=$(health_level_css "$_overall")
    printf '<section class="health health-%s" id="health">\n' "$_overall_css"
    printf '<p class="health-label">Overall Health</p>\n'
    printf '<h1 class="health-title">%s</h1>\n' "$(html_escape "$_label")"
    printf '<p class="health-subtitle">%s</p>\n' "$(html_escape "$_subtitle")"
    printf '<dl class="health-meta">\n'
    printf '<dt>Hostname</dt><dd>%s</dd>\n' "$(html_escape "$_host")"
    printf '<dt>Uptime</dt><dd>%s</dd>\n' "$(html_escape "$_uptime")"
    printf '<dt>Last Refresh</dt><dd>%s</dd>\n' "$(html_escape "$_refresh_time")"
    printf '</dl>\n'
    printf '<ul class="health-checks">\n'
    _render_health_item "CPU" "${GLINT_HEALTH_CPU_LEVEL:-unavailable}" \
        "${GLINT_HEALTH_CPU_VAL:-0}" "percent" ""
    _render_health_item "Memory" "${GLINT_HEALTH_MEM_LEVEL:-unavailable}" \
        "${GLINT_HEALTH_MEM_VAL:-0}" "percent" ""
    _render_health_item "Storage" "${GLINT_HEALTH_DISK_LEVEL:-unavailable}" \
        "${GLINT_HEALTH_DISK_VAL:-0}" "percent" "${GLINT_HEALTH_DISK_DETAIL:-}"
    _render_health_item "Temperature" "${GLINT_HEALTH_TEMP_LEVEL:-unavailable}" \
        "${GLINT_HEALTH_TEMP_VAL:--1}" "temp" ""
    _render_health_item "Services" "${GLINT_HEALTH_SERVICE_LEVEL:-ok}" \
        "${GLINT_HEALTH_SERVICE_DETAIL:-}" "text" ""
    _render_health_item "Network" "${GLINT_HEALTH_NETWORK_LEVEL:-ok}" \
        "${GLINT_HEALTH_NETWORK_DETAIL:-}" "text" ""
    printf '</ul>\n</section>\n'
}

_render_health_item() {
    _name=$1
    _level=$2
    _val=$3
    _type=$4
    _detail=${5:-}
    _chip=""
    _css=$(health_level_css "$_level")

    case "$_level" in
        permission_denied|unsupported)
            if [ -n "$_detail" ]; then
                _chip="${_name} ${_detail}"
            elif [ "$_type" = text ] && [ -n "$_val" ]; then
                _chip="${_name} ${_val}"
            else
                _chip="${_name} $(health_display_label "$_level")"
            fi
            ;;
        unavailable)
            if [ -n "$_detail" ]; then
                _chip="${_name} ${_detail}"
            elif [ "$_type" = text ] && [ -n "$_val" ]; then
                _chip="${_name} ${_val}"
            else
                _chip="$_name"
            fi
            ;;
        *)
            if [ "$_type" = "percent" ] && [ -n "$_val" ] && [ "$_val" -ge 0 ] 2>/dev/null; then
                _chip="${_name} ${_val}%"
            elif [ "$_type" = "temp" ] && [ -n "$_val" ] && [ "$_val" -ge 0 ] 2>/dev/null; then
                _chip="${_name} ${_val}°C"
            elif [ "$_type" = "text" ] && [ -n "$_val" ]; then
                _chip="${_name} ${_val}"
            else
                _chip="$_name"
            fi
            ;;
    esac

    printf '<li class="check check-%s"><span class="check-chip">%s</span></li>\n' \
        "$_css" "$(html_escape "$_chip")"
}
