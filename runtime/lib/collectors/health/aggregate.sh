# Health level aggregation from state + legacy metrics (P3)

_compute_health_levels() {
    health_sync_states

    IFS='|' read -r _cm _cc _cu _ct _tmin _tmax _freq <<EOF
${GLINT_CPU:-}
EOF
    IFS='|' read -r _rt _ru _ra _rp _st _su _sf _sp _zt _zu _zp <<EOF
${GLINT_MEM:-}
EOF

    GLINT_HEALTH_CPU_VAL=${_cu:-0}
    GLINT_HEALTH_MEM_VAL=${_rp:-0}
    GLINT_HEALTH_TEMP_VAL=${_ct:--1}
    GLINT_HEALTH_DISK_DETAIL=""

    if [ -n "${GLINT_STORAGE_FS:-}" ]; then
        GLINT_HEALTH_DISK_VAL=${GLINT_DISK_MAX:-0}
        GLINT_HEALTH_DISK_LEVEL=$(_metric_level_from_usage "$GLINT_DISK_MAX" \
            "${DISK_WARN:-80}" "${DISK_CRIT:-90}")
    else
        GLINT_HEALTH_DISK_VAL=-1
        GLINT_HEALTH_DISK_LEVEL=$(health_level_from_state STORAGE)
        GLINT_HEALTH_DISK_DETAIL=$(health_detail_from_state STORAGE)
    fi

    if [ -n "${GLINT_CPU:-}" ]; then
        GLINT_HEALTH_CPU_LEVEL=$(_metric_level_from_usage "$_cu" \
            "${CPU_WARN:-70}" "${CPU_CRIT:-90}")
    else
        GLINT_HEALTH_CPU_LEVEL=$(health_level_from_state CPU)
    fi

    if [ -n "${GLINT_MEM:-}" ]; then
        GLINT_HEALTH_MEM_LEVEL=$(_metric_level_from_usage "$_rp" \
            "${MEM_WARN:-80}" "${MEM_CRIT:-95}")
    else
        GLINT_HEALTH_MEM_LEVEL=$(health_level_from_state MEMORY)
    fi

    GLINT_HEALTH_TEMP_LEVEL=$(_metric_level_from_temp "$_ct")

    if [ -n "$(get_critical_services)" ]; then
        GLINT_HEALTH_SERVICE_LEVEL=$(_health_level_from_services)
        GLINT_HEALTH_SERVICE_DETAIL=$(_service_health_detail)
    elif [ "${AUTO_DETECT_SERVICES:-1}" = "1" ] || [ -n "${MONITOR_SERVICES:-}" ]; then
        if [ -n "${GLINT_SERVICE_DATA:-}" ]; then
            GLINT_HEALTH_SERVICE_LEVEL=$(_health_level_from_monitored_services)
            GLINT_HEALTH_SERVICE_DETAIL=$(_service_health_detail)
        else
            GLINT_HEALTH_SERVICE_LEVEL=$(health_level_from_state SERVICES)
            GLINT_HEALTH_SERVICE_DETAIL=$(health_detail_from_state SERVICES)
            if [ -z "$GLINT_HEALTH_SERVICE_DETAIL" ]; then
                GLINT_HEALTH_SERVICE_DETAIL=$(_service_health_detail)
            fi
        fi
    else
        GLINT_HEALTH_SERVICE_LEVEL=ok
        GLINT_HEALTH_SERVICE_DETAIL=$(_service_health_detail)
    fi

    if [ -n "${GLINT_NET_SUMMARY:-}" ] || [ -n "${GLINT_NET_IFACES:-}" ]; then
        GLINT_HEALTH_NETWORK_LEVEL=$(_health_level_from_network)
        GLINT_HEALTH_NETWORK_DETAIL=$(_network_health_detail)
    else
        GLINT_HEALTH_NETWORK_LEVEL=$(health_level_from_state NETWORK)
        GLINT_HEALTH_NETWORK_DETAIL=$(health_detail_from_state NETWORK)
        if [ -z "$GLINT_HEALTH_NETWORK_DETAIL" ]; then
            GLINT_HEALTH_NETWORK_DETAIL=$(_network_health_detail)
        fi
    fi

    _levels=""
    _collected=0

    if [ -n "${GLINT_CPU:-}" ] || [ "$(health_level_from_state CPU)" != unavailable ]; then
        _collected=1
        _levels="${_levels} ${GLINT_HEALTH_CPU_LEVEL}"
    fi
    if [ -n "${GLINT_MEM:-}" ] || [ "$(health_level_from_state MEMORY)" != unavailable ]; then
        _collected=1
        _levels="${_levels} ${GLINT_HEALTH_MEM_LEVEL}"
    fi
    if [ -n "${GLINT_STORAGE_FS:-}" ] \
        || [ "$(health_level_from_state STORAGE)" != unavailable ]; then
        _collected=1
        _levels="${_levels} ${GLINT_HEALTH_DISK_LEVEL}"
    fi
    if [ "$GLINT_HEALTH_TEMP_LEVEL" != unavailable ]; then
        _collected=1
        _levels="${_levels} ${GLINT_HEALTH_TEMP_LEVEL}"
    fi
    if [ -n "$(get_critical_services)" ]; then
        _collected=1
        _levels="${_levels} ${GLINT_HEALTH_SERVICE_LEVEL}"
    elif [ "${AUTO_DETECT_SERVICES:-1}" = "1" ] || [ -n "${MONITOR_SERVICES:-}" ]; then
        _collected=1
        _levels="${_levels} ${GLINT_HEALTH_SERVICE_LEVEL}"
    fi
    if [ -n "${GLINT_NET_SUMMARY:-}" ] || [ -n "${GLINT_NET_IFACES:-}" ] \
        || [ "$(health_level_from_state NETWORK)" != unavailable ]; then
        _collected=1
        _levels="${_levels} ${GLINT_HEALTH_NETWORK_LEVEL}"
    fi

    if [ "$_collected" -eq 0 ] 2>/dev/null; then
        GLINT_HEALTH_OVERALL=unknown
        GLINT_HEALTH_OVERALL_DETAIL=""
    else
        # shellcheck disable=SC2086
        GLINT_HEALTH_OVERALL=$(health_worst_level $_levels)
        GLINT_HEALTH_OVERALL_DETAIL=$(health_overall_detail "$GLINT_HEALTH_OVERALL")
    fi
}
