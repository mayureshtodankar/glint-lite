# Shared string helpers.

shared_trim() {
    printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

shared_is_network_address() {
    case "$1" in
        ""|localhost) return 1 ;;
        127.*) return 1 ;;
        *) return 0 ;;
    esac
}

shared_urldecode() {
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
