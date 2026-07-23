_is_private_ip() {
    _addr=$1
    case "$_addr" in
        127.*|10.*|192.168.*|::1|fe80:*|fd*|fc*)
            return 0
            ;;
        172.*)
            _octet=$(printf '%s' "$_addr" | cut -d. -f2)
            if [ "$_octet" -ge 16 ] 2>/dev/null && [ "$_octet" -le 31 ] 2>/dev/null; then
                return 0
            fi
            ;;
    esac
    return 1
}

get_client_address() {
    if [ -n "${HTTP_X_FORWARDED_FOR:-}" ]; then
        printf '%s' "$HTTP_X_FORWARDED_FOR" | cut -d, -f1 \
            | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
        return
    fi
    printf '%s' "${REMOTE_ADDR:-}"
}

check_access_allowed() {
    if [ "${LAN_ONLY:-0}" != "1" ]; then
        return 0
    fi
    _addr=$(get_client_address)
    if [ -z "$_addr" ]; then
        return 0
    fi
    if _is_private_ip "$_addr"; then
        return 0
    fi
    cgi_status "403 Forbidden"
    cgi_content_type "text/plain"
    printf 'Access restricted to local network\n'
    exit 0
}
_urldecode() {
    printf '%s' "$1" | awk '
        function hex(c,   h) {
            h = index("0123456789ABCDEF", toupper(c))
            return h > 0 ? h - 1 : 0
        }
        {
            gsub(/\+/, " ")
            while (match($0, /%[0-9A-Fa-f][0-9A-Fa-f]/)) {
                s = substr($0, RSTART + 1, 2)
                c = sprintf("%c", hex(substr(s, 1, 1)) * 16 + hex(substr(s, 2, 1)))
                $0 = substr($0, 1, RSTART - 1) c substr($0, RSTART + 3)
            }
            print
        }'
}
