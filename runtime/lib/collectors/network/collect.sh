# Network information for Glint Lite

_net_ignore_iface() {
    case "$1" in
        lo|docker*|veth*|br-*|virbr*) return 0 ;;
    esac
    return 1
}

_net_preferred_iface() {
    case "$1" in
        eth*|en*|wlan*|wwan*|bond*|bridge*|wg*|tailscale*) return 0 ;;
    esac
    return 1
}

_net_iface_link_line() {
    _if=$1
    platform_network_use_ip || return 1
    platform_ip -o link show dev "$_if" 2>/dev/null
}

# Sysfs/proc are always safe as a secondary source. Primary backend selection
# still uses platform_network_use_ip(); this only gates fallback reads when
# ip(8) returned nothing for a field (common under unprivileged CGI).
_net_sysfs_fallback_ok() {
    return 0
}

_net_iface_operstate() {
    _if=$1
    _line=""

    _line=$(_net_iface_link_line "$_if") || _line=""
    if [ -n "$_line" ]; then
        case "$_line" in
            *LOWER_UP*|*,UP,*|*state*UP*) printf 'up'; return ;;
            *NO-CARRIER*|*state*DOWN*) printf 'down'; return ;;
            *DORMANT*) printf 'dormant'; return ;;
        esac
    fi

    if _net_sysfs_fallback_ok; then
        _state=$(safe_read "/sys/class/net/${_if}/operstate")
        if [ -n "$_state" ]; then
            printf '%s' "$_state"
            return
        fi
    fi
    printf 'unknown'
}

_net_iface_carrier() {
    _if=$1
    _line=""

    _line=$(_net_iface_link_line "$_if") || _line=""
    if [ -n "$_line" ]; then
        case "$_line" in
            *LOWER_UP*) printf '1'; return ;;
            *NO-CARRIER*) printf '0'; return ;;
        esac
    fi

    if _net_sysfs_fallback_ok; then
        _state=$(safe_read "/sys/class/net/${_if}/carrier")
        if [ -n "$_state" ]; then
            printf '%s' "$_state"
            return
        fi
    fi
    printf '0'
}

_net_iface_ip_link_active() {
    _if=$1
    platform_network_use_ip || return 1
    _line=$(safe_capture platform_ip -o link show "$_if")
    [ -n "$_line" ] || return 1
    case "$_line" in
        *UP*) ;;
        *) return 1 ;;
    esac
    case "$_line" in
        *LOWER_UP*) return 0 ;;
    esac
    return 1
}

_net_iface_is_active() {
    _if=$1
    _state=$(_net_iface_operstate "$_if")
    _carrier=$(_net_iface_carrier "$_if")

    case "$_state" in
        up)
            return 0
            ;;
        unknown)
            if [ "$_carrier" = "1" ] 2>/dev/null; then
                return 0
            fi
            ;;
    esac

    if [ "$_carrier" = "1" ] 2>/dev/null; then
        return 0
    fi

    if _net_iface_ip_link_active "$_if"; then
        return 0
    fi

    return 1
}

_hex_route_to_ip() {
    _hex=$1
    case "$_hex" in
        ''|00000000) return 1 ;;
    esac
    if [ ${#_hex} -ne 8 ]; then
        return 1
    fi
    _b1=$((0x$(printf '%s' "$_hex" | cut -c7-8)))
    _b2=$((0x$(printf '%s' "$_hex" | cut -c5-6)))
    _b3=$((0x$(printf '%s' "$_hex" | cut -c3-4)))
    _b4=$((0x$(printf '%s' "$_hex" | cut -c1-2)))
    printf '%s.%s.%s.%s' "$_b1" "$_b2" "$_b3" "$_b4"
}

_read_default_route() {
    if platform_network_use_ip; then
        _route=$(safe_capture platform_ip -4 route show default | awk '
            /default/ {
                for (i = 1; i <= NF; i++) {
                    if ($i == "dev") { print $(i + 1); exit }
                }
            }
        ' | awk 'NF { print $0 "|00000000"; exit }')
        if [ -n "$_route" ]; then
            printf '%s\n' "$_route"
            return 0
        fi
    fi
    if ! _net_sysfs_fallback_ok; then
        glint_debug network "proc/net/route fallback unavailable"
        return 1
    fi
    glint_debug network "fallback used for default route"
    if ! safe_read /proc/net/route >/dev/null; then
        return 1
    fi
    awk '$2 == "00000000" && $3 != "00000000" {
        print $1 "|" $3
        exit
    }' /proc/net/route 2>/dev/null
}

_read_gateway_ip() {
    if platform_network_use_ip; then
        _gw=$(safe_capture platform_ip -4 route show default | awk '
            /default/ {
                for (i = 1; i <= NF; i++) {
                    if ($i == "via") { print $(i + 1); exit }
                }
            }
        ')
        if [ -n "$_gw" ]; then
            printf '%s' "$_gw"
            return 0
        fi
    fi
    if _route=$(_read_default_route); then
        _gw_hex=$(printf '%s' "$_route" | cut -d'|' -f2)
        if _hex_route_to_ip "$_gw_hex"; then
            return 0
        fi
    fi
    return 1
}

_read_dns_servers() {
    if [ ! -r /etc/resolv.conf ]; then
        printf 'Unknown'
        return
    fi
    _dns=$(awk '/^nameserver[[:space:]]+/ {
        if (n++) printf ", "
        printf "%s", $2
    } END {
        if (n == 0) printf "Unknown"
    }' /etc/resolv.conf 2>/dev/null)
    if [ -z "$_dns" ]; then
        printf 'Unknown'
        return
    fi
    printf '%s' "$_dns"
}

_read_iface_ip_map_proc() {
    _result=""
    _primary_if=""
    _primary_ip=""

    if _route=$(_read_default_route 2>/dev/null); then
        _primary_if=$(printf '%s' "$_route" | cut -d'|' -f1)
    fi
    if platform_has_hostname_cmd; then
        _primary_ip=$(platform_hostname -I 2>/dev/null | awk '{ print $1 }')
    fi
    [ -n "$_primary_ip" ] || _primary_ip=$(hostname -I 2>/dev/null | awk '{ print $1 }')
    [ -n "$_primary_ip" ] || return 1

    while read -r _if; do
        [ -z "$_if" ] && continue
        _net_ignore_iface "$_if" && continue
        _ifip="-"
        if [ -n "$_primary_if" ] && [ "$_if" = "$_primary_if" ]; then
            _ifip=$_primary_ip
        elif [ -z "$_primary_if" ] && _net_preferred_iface "$_if"; then
            _ifip=$_primary_ip
            _primary_if=$_if
        fi
        _result="${_result}${_if}=${_ifip}
"
    done <<EOF
$(_list_sysfs_ifaces)
EOF
    printf '%s' "$_result"
}

_read_iface_ip_map() {
    if platform_network_use_ip; then
        _map=$(safe_capture platform_ip -4 -o addr show | awk '{
            split($4, a, "/")
            print $2 "=" a[1]
        }')
        if [ -n "$_map" ]; then
            printf '%s' "$_map"
            return
        fi
    fi
    glint_debug network "fallback used for interface addresses"
    if _map=$(_read_iface_ip_map_proc 2>/dev/null); then
        [ -n "$_map" ] || return 1
        printf '%s' "$_map"
        return
    fi
    if platform_has_ifconfig && [ "${GLINT_FORCE_NETWORK_IFCONFIG:-0}" = "1" ]; then
        safe_capture platform_ifconfig | awk '
            /^[a-zA-Z0-9]/ { iface = $1; sub(/:$/, "", iface) }
            /inet / { print iface "=" $2 }
        '
    fi
}

_lookup_iface_ip() {
    _iface=$1
    _map=$2
    printf '%s\n' "$_map" | awk -F= -v i="$_iface" '$1 == i { print $2; exit }'
}

_list_net_ifaces() {
    if platform_network_use_ip; then
        _ifaces=$(safe_capture platform_ip -o link show | awk '{ print $2 }' | sed 's/:$//')
        if [ -n "$_ifaces" ]; then
            printf '%s\n' "$_ifaces"
            return 0
        fi
        GLINT_NETWORK_IP_USABLE=0
        glint_debug network "ip link empty; disabling ip backend for fallbacks"
    fi
    glint_debug network "fallback used for interface list"
    if [ -d /sys/class/net ]; then
        for _entry in /sys/class/net/*; do
            [ -e "$_entry" ] || continue
            _if=${_entry##*/}
            _net_ignore_iface "$_if" && continue
            printf '%s\n' "$_if"
        done
        return 0
    fi
    if _net_sysfs_fallback_ok && safe_read /proc/net/dev >/dev/null; then
        awk -F: 'NR > 2 {
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", $1)
            if ($1 != "") print $1
        }' /proc/net/dev 2>/dev/null
        return 0
    fi
    return 1
}

_list_sysfs_ifaces() {
    _list_net_ifaces
}

_read_iface_stats() {
    _if=$1

    if platform_network_use_ip; then
        _stats=$(safe_capture platform_ip -s link show dev "$_if" | awk '
            /^[[:space:]]+RX: bytes/ { want = "rx"; next }
            /^[[:space:]]+TX: bytes/ { want = "tx"; next }
            want == "rx" && /^[[:space:]]+[0-9]/ {
                rx = $1 + 0
                want = ""
                next
            }
            want == "tx" && /^[[:space:]]+[0-9]/ {
                tx = $1 + 0
                exit
            }
            END {
                print (rx + 0) "|" (tx + 0)
            }
        ')
        if [ -n "$_stats" ]; then
            printf '%s' "$_stats"
            return 0
        fi
    fi

    if ! _net_sysfs_fallback_ok; then
        printf '0|0'
        return 0
    fi
    glint_debug network "fallback used for interface stats"

    if ! safe_read /proc/net/dev >/dev/null; then
        printf '0|0'
        return 0
    fi
    awk -v i="$_if" '
        $1 ~ (i ":") {
            print $2 + 0 "|" $10 + 0
            exit
        }
        END {
            if (!found) print "0|0"
        }
    ' /proc/net/dev 2>/dev/null
}

_read_proc_net_dev_stats() {
    _read_iface_stats "$1"
}

_pick_primary_iface() {
    _ip_map=$1
    _primary="Unknown"

    if _route=$(_read_default_route 2>/dev/null); then
        _primary=$(printf '%s' "$_route" | cut -d'|' -f1)
        if _net_ignore_iface "$_primary"; then
            _primary="Unknown"
        fi
    fi

    if [ "$_primary" = "Unknown" ] && platform_network_use_ip; then
        _primary=$(safe_capture platform_ip -4 route show default | awk '
            /default/ {
                for (i = 1; i <= NF; i++) {
                    if ($i == "dev") { print $(i + 1); exit }
                }
            }')
        if _net_ignore_iface "$_primary"; then
            _primary="Unknown"
        fi
    fi

    if [ "$_primary" != "Unknown" ] && _net_iface_is_active "$_primary"; then
        printf '%s' "$_primary"
        return
    fi

    _primary="Unknown"
    _best=""
    while read -r _if; do
        [ -z "$_if" ] && continue
        _net_ignore_iface "$_if" && continue
        _net_iface_is_active "$_if" || continue
        _ip=$(_lookup_iface_ip "$_if" "$_ip_map")
        [ -n "$_ip" ] || continue
        if _net_preferred_iface "$_if"; then
            printf '%s' "$_if"
            return
        fi
        [ -z "$_best" ] && _best=$_if
    done <<EOF
$(_list_net_ifaces)
EOF

    if [ -n "$_best" ]; then
        printf '%s' "$_best"
        return
    fi

    while read -r _if; do
        [ -z "$_if" ] && continue
        _net_ignore_iface "$_if" && continue
        _net_iface_is_active "$_if" || continue
        printf '%s' "$_if"
        return
    done <<EOF
$(_list_net_ifaces)
EOF

    printf 'Unknown'
}

collect_network() {
    if [ "${GLINT_NET_READY:-0}" -eq 1 ]; then
        network_validate "${GLINT_NET_SUMMARY:-}" "${GLINT_NET_IFACES:-}"
        return 0
    fi

    if _blob=$(network_cache_read_blob 2>/dev/null); then
        GLINT_NET_SUMMARY=$(printf '%s\n' "$_blob" | awk '
            /^---SUMMARY---$/ { s = 1; next }
            /^---IFACES---$/ { s = 0; next }
            s == 1 { print; exit }
        ')
        GLINT_NET_IFACES=$(printf '%s\n' "$_blob" | awk '
            /^---IFACES---$/ { s = 1; next }
            s == 1 && NF > 0 { print }
        ')
        GLINT_NET_READY=1
        glint_trace network \
            "cache hit interfaces=$(printf '%s\n' "$GLINT_NET_IFACES" | sed '/^$/d' | wc -l | tr -d ' ')"
        network_validate "${GLINT_NET_SUMMARY:-}" "${GLINT_NET_IFACES:-}"
        return 0
    fi

    glint_trace network \
        "collecting ip_backend=$(platform_network_use_ip && printf ip || printf fallback)"
    _ip_map=$(_read_iface_ip_map)
    _primary=$(_pick_primary_iface "$_ip_map")
    _gateway="Unknown"
    if _gw=$(_read_gateway_ip); then
        _gateway=$_gw
    fi

    _host=${GLINT_HOSTNAME:-}
    if [ -z "$_host" ]; then
        if type get_hostname >/dev/null 2>&1; then
            _host=$(get_hostname 2>/dev/null)
        else
            _host=$(uname -n 2>/dev/null)
            [ -n "$_host" ] || _host=$(hostname 2>/dev/null)
            [ -n "$_host" ] || _host=unknown
        fi
    fi

    _ip="Unknown"
    if [ "$_primary" != "Unknown" ]; then
        _ip=$(_lookup_iface_ip "$_primary" "$_ip_map")
        [ -n "$_ip" ] || _ip="Unknown"
    fi

    _dns=$(_read_dns_servers)
    _mac="Unknown"
    _speed="Unknown"
    _link="Unknown"
    _rssi=""
    if [ "$_primary" != "Unknown" ]; then
        if _m=$(_read_iface_mac "$_primary"); then
            _mac=$_m
        fi
        _speed=$(_read_iface_speed "$_primary")
        _link=$(_read_iface_link_status "$_primary")
        if _r=$(_read_iface_rssi "$_primary"); then
            _rssi=$_r
        else
            case "$_primary" in
                wlan*|wl*)
                    _rssi="Unavailable"
                    ;;
            esac
        fi
    fi
    GLINT_NET_SUMMARY="${_host}|${_primary}|${_ip}|${_gateway}|${_dns}|${_mac}|${_speed}|${_link}|${_rssi}"

    GLINT_NET_IFACES=""
    while read -r _if; do
        [ -z "$_if" ] && continue
        _stats=$(_read_proc_net_dev_stats "$_if")
        _rx=${_stats%%|*}
        _tx=${_stats#*|}
        _ifip=$(_lookup_iface_ip "$_if" "$_ip_map")
        [ -n "$_ifip" ] || _ifip="-"
        if _net_iface_is_active "$_if" || [ "$_ifip" != "-" ]; then
            GLINT_NET_IFACES="${GLINT_NET_IFACES}${_if}|${_rx}|${_tx}|${_ifip}
"
        fi
    done <<EOF
$(_list_net_ifaces)
EOF
    GLINT_NET_IFACES=$(printf '%s' "$GLINT_NET_IFACES" | sed '/^$/d')

    glint_trace network \
        "summary primary=${_primary} ip=${_ip} gateway=${_gateway} interfaces=$(printf '%s\n' "$GLINT_NET_IFACES" | sed '/^$/d' | wc -l | tr -d ' ')"

    network_cache_write_blob "$(printf '%s\n%s\n%s\n%s' \
        '---SUMMARY---' \
        "$GLINT_NET_SUMMARY" \
        '---IFACES---' \
        "$GLINT_NET_IFACES")"

    GLINT_NET_READY=1
    network_validate "${GLINT_NET_SUMMARY:-}" "${GLINT_NET_IFACES:-}"
    return 0
}

_collect_network_data() {
    collect_network
}

get_primary_interface() {
    collect_network
    IFS='|' read -r _host _primary _ip _gateway _dns <<EOF
${GLINT_NET_SUMMARY:-}
EOF
    printf '%s' "${_primary:-Unknown}"
}

_read_gateway() {
    collect_network
    IFS='|' read -r _host _primary _ip _gateway _dns <<EOF
${GLINT_NET_SUMMARY:-}
EOF
    printf '%s' "${_gateway:-Unknown}"
}

get_network_interfaces() {
    collect_network
    if [ -n "${GLINT_NET_IFACES:-}" ]; then
        printf '%s\n' "$GLINT_NET_IFACES"
    fi
}

get_network_summary() {
    collect_network
    if [ -n "${GLINT_NET_SUMMARY:-}" ]; then
        printf '%s' "$GLINT_NET_SUMMARY"
    fi
}

_read_iface_mac() {
    _if=$1

    if platform_network_use_ip; then
        _mac=$(safe_capture platform_ip -o link show dev "$_if" | awk '{
            for (i = 1; i <= NF; i++) {
                if ($i ~ /^([0-9a-f]{2}:){5}[0-9a-f]{2}$/) {
                    print $i
                    exit
                }
            }
        }')
        if [ -n "$_mac" ]; then
            printf '%s' "$_mac"
            return 0
        fi
    fi

    if _net_sysfs_fallback_ok; then
        glint_debug network "fallback used for MAC address"
        _mac=$(safe_read "/sys/class/net/${_if}/address")
        if [ -n "$_mac" ]; then
            printf '%s' "$_mac"
            return 0
        fi
    fi
    return 1
}

_read_iface_speed() {
    _if=$1

    if platform_has_ethtool; then
        _speed=$(safe_capture platform_ethtool "$_if" | awk -F: '/Speed:/ {
            gsub(/[^0-9]/, "", $2)
            if ($2 + 0 > 0) print $2 + 0
            exit
        }')
        if [ -n "$_speed" ] && [ "$_speed" -gt 0 ] 2>/dev/null; then
            printf '%s Mbps' "$_speed"
            return 0
        fi
    fi

    if _net_sysfs_fallback_ok; then
        glint_debug network "fallback used for link speed"
        _speed=$(safe_read "/sys/class/net/${_if}/speed")
        if [ -n "$_speed" ] && [ "$_speed" -gt 0 ] 2>/dev/null; then
            printf '%s Mbps' "$_speed"
            return 0
        fi
    fi
    case "$_if" in
        wlan*|wl*) printf 'Wi-Fi' ;;
        wwan*) printf 'Mobile' ;;
        *) printf '—' ;;
    esac
}

_read_iface_link_status() {
    _if=$1
    if _net_iface_is_active "$_if"; then
        printf 'Connected'
        return
    fi
    _state=$(_net_iface_operstate "$_if")
    case "$_state" in
        down) printf 'Disconnected' ;;
        dormant) printf 'Dormant' ;;
        *) printf 'No link' ;;
    esac
}

_read_iface_rssi() {
    _if=$1
    _dbm=""

    case "$_if" in
        wlan*|wl*) ;;
        *) return 1 ;;
    esac

    if platform_has_iw; then
        _dbm=$(safe_capture platform_iw dev "$_if" link | awk '
            /signal:/ {
                for (i = 1; i <= NF; i++) {
                    if ($i == "signal:") {
                        print $(i + 1)
                        exit
                    }
                }
            }
        ')
    fi

    if [ -z "$_dbm" ] && _net_sysfs_fallback_ok && safe_read /proc/net/wireless >/dev/null; then
        glint_debug network "fallback used for wireless signal"
        _dbm=$(awk -v i="$_if" '
            $1 ~ (i ":") {
                v = $4 + 0
                if (v > 0) {
                    print "-" v
                    exit
                }
            }
        ' /proc/net/wireless 2>/dev/null)
    fi

    if [ -z "$_dbm" ]; then
        return 1
    fi

    _dbm_val=${_dbm#-}
    _dbm_val=${_dbm_val%dBm}
    case "$_dbm" in
        -*) _dbm="-${_dbm_val}" ;;
        *) _dbm="-${_dbm_val}" ;;
    esac

    _level=$((0 - _dbm_val))
    if [ "$_level" -le 50 ] 2>/dev/null; then
        printf 'Excellent (%s dBm)' "$_dbm"
        return 0
    fi
    if [ "$_level" -le 60 ] 2>/dev/null; then
        printf 'Good (%s dBm)' "$_dbm"
        return 0
    fi
    if [ "$_level" -le 70 ] 2>/dev/null; then
        printf 'Fair (%s dBm)' "$_dbm"
        return 0
    fi
    printf 'Poor (%s dBm)' "$_dbm"
}

_parse_net_summary() {
    _summary=$1
    IFS='|' read -r GLINT_NET_HOST GLINT_NET_PRIMARY GLINT_NET_IP \
        GLINT_NET_GATEWAY GLINT_NET_DNS GLINT_NET_MAC GLINT_NET_SPEED \
        GLINT_NET_LINK GLINT_NET_RSSI <<EOF
$_summary
EOF
}

_link_status_class() {
    case "$1" in
        Connected) printf 'ok' ;;
        Disconnected|No\ link) printf 'critical' ;;
        Dormant) printf 'warn' ;;
        *) printf 'unknown' ;;
    esac
}

_format_iface_ip() {
    _ip=$1
    if [ -z "$_ip" ] || [ "$_ip" = "-" ]; then
        printf '—'
        return
    fi
    printf '%s' "$_ip"
}

