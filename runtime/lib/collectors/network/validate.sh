# Validation/status classification for network (P4 lifecycle)

_network_iface_count() {
    printf '%s\n' "$1" | sed '/^$/d' | wc -l | tr -d ' '
}

network_validate() {
    _netv_summary=${1:-${GLINT_NET_SUMMARY:-}}
    _netv_ifaces=${2:-${GLINT_NET_IFACES:-}}

    _status=SUCCESS
    _reason=success
    _message=""
    _backend=ip

    _iface_count=$(_network_iface_count "$_netv_ifaces")
    IFS='|' read -r _host _primary _ip _gateway _dns _mac _speed _link _rssi <<EOF
$_netv_summary
EOF

    if ! platform_network_use_ip; then
        _backend=sysfs+proc
    fi

    if [ -z "$_netv_summary" ] && [ "$_iface_count" -eq 0 ] 2>/dev/null; then
        _status=UNAVAILABLE
        _reason=empty_discovery
        _message="No network summary or interfaces discovered"
    elif [ "$_iface_count" -eq 0 ] 2>/dev/null; then
        _status=WARNING
        _reason=partial_data
        _message="Summary available but no active interfaces"
    elif [ "${_ip:-Unknown}" = "Unknown" ] 2>/dev/null; then
        _status=WARNING
        _reason=partial_data
        _message="Primary interface has no IPv4 address"
    fi

    if type glint_state_set >/dev/null 2>&1; then
        glint_state_set NETWORK STATUS "$_status"
        glint_state_set NETWORK REASON "$_reason"
        glint_state_set NETWORK MESSAGE "$_message"
        glint_state_set NETWORK BACKEND "$_backend"
        glint_state_set NETWORK DATA "$_netv_summary"
    fi
}
