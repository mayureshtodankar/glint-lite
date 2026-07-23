html_escape() {
    printf '%s' "$1" | sed \
        -e 's/&/\&amp;/g' \
        -e 's/</\&lt;/g' \
        -e 's/>/\&gt;/g' \
        -e "s/'/\&#39;/g" \
        -e 's/"/\&quot;/g'
}

html_attr_escape() {
    _value=""

    _value=$(html_escape "$1")
    printf '%s' "$_value" | tr '\n\r\t' ' '
}

json_escape() {
    printf '%s' "$1" | awk '
        BEGIN { ORS = "" }
        {
            gsub(/\\/, "\\\\")
            gsub(/"/, "\\\"")
            gsub(/\t/, "\\t")
            gsub(/\r/, "\\r")
            if (NR > 1) printf "\\n"
            printf "%s", $0
        }'
}

format_bytes() {
    _bytes=$1
    if [ -z "$_bytes" ] || [ "$_bytes" -lt 0 ] 2>/dev/null; then
        printf '—'
        return
    fi
    if [ "$_bytes" -lt 1024 ]; then
        printf '%s B' "$_bytes"
    elif [ "$_bytes" -lt 1048576 ]; then
        printf '%s KB' $((_bytes / 1024))
    elif [ "$_bytes" -lt 1073741824 ]; then
        printf '%s MB' $((_bytes / 1048576))
    else
        printf '%s GB' $((_bytes / 1073741824))
    fi
}

format_uptime() {
    _secs=$1
    if [ -z "$_secs" ] || [ "$_secs" -lt 0 ] 2>/dev/null; then
        printf '—'
        return
    fi
    _days=$((_secs / 86400))
    _hours=$(( (_secs % 86400) / 3600 ))
    _mins=$(( (_secs % 3600) / 60 ))
    _secs_rem=$(( _secs % 60 ))
    if [ "$_days" -gt 0 ] 2>/dev/null; then
        printf '%dd %dh %dm' "$_days" "$_hours" "$_mins"
        return
    fi
    if [ "$_hours" -gt 0 ] 2>/dev/null; then
        if [ "$_secs_rem" -gt 0 ] 2>/dev/null; then
            printf '%dh %dm %ds' "$_hours" "$_mins" "$_secs_rem"
        else
            printf '%dh %dm' "$_hours" "$_mins"
        fi
        return
    fi
    if [ "$_mins" -gt 0 ] 2>/dev/null; then
        if [ "$_secs_rem" -gt 0 ] 2>/dev/null; then
            printf '%dm %ds' "$_mins" "$_secs_rem"
        else
            printf '%dm' "$_mins"
        fi
        return
    fi
    printf '%ds' "$_secs_rem"
}

format_architecture() {
    _arch=$1
    if [ -z "$_arch" ]; then
        _arch=$(uname -m 2>/dev/null)
    fi
    case "$_arch" in
        armv6l|armv6) printf 'ARMv6' ;;
        armv7l|armv7) printf 'ARMv7' ;;
        aarch64|arm64) printf 'ARM64' ;;
        x86_64|amd64) printf 'x86_64' ;;
        i686|i386) printf 'x86' ;;
        riscv64) printf 'RISC-V 64' ;;
        *)
            if [ -n "$_arch" ]; then
                printf '%s' "$_arch"
            else
                printf 'Unknown'
            fi
            ;;
    esac
}

sync_live_uptime() {
    GLINT_UPTIME_SEC=$(awk '{ print int($1) }' /proc/uptime 2>/dev/null)
    if [ -z "$GLINT_UPTIME_SEC" ]; then
        GLINT_UPTIME_SEC=0
    fi
    if [ -n "${GLINT_SYSTEM:-}" ]; then
        IFS='|' read -r _sh _so _sk _sa _old_up _sl <<EOF
${GLINT_SYSTEM}
EOF
        GLINT_SYSTEM="${_sh}|${_so}|${_sk}|${_sa}|${GLINT_UPTIME_SEC}|${_sl}"
    fi
}
read_proc_kv() {
    _file=$1
    _key=$2
    _default=${3:-0}
    _val=$(awk -v k="$_key" '$1 == k { print $2; exit }' "$_file" 2>/dev/null)
    if [ -n "$_val" ]; then
        printf '%s' "$_val"
    else
        printf '%s' "$_default"
    fi
}
detect_init_system() {
    init_detect
}

detect_web_server() {
    if [ -n "${GLINT_WEB_SERVER:-}" ]; then
        printf '%s' "$GLINT_WEB_SERVER"
        return
    fi
    if [ -n "${SERVER_SOFTWARE:-}" ]; then
        case "$SERVER_SOFTWARE" in
            *lighttpd*) GLINT_WEB_SERVER=lighttpd ;;
            *nginx*) GLINT_WEB_SERVER=nginx ;;
            *Apache*) GLINT_WEB_SERVER=apache ;;
            *) GLINT_WEB_SERVER="$SERVER_SOFTWARE" ;;
        esac
    elif command -v lighttpd >/dev/null 2>&1 \
        && [ -d /etc/lighttpd ]; then
        GLINT_WEB_SERVER=lighttpd
    elif command -v nginx >/dev/null 2>&1; then
        GLINT_WEB_SERVER=nginx
    elif command -v apache2 >/dev/null 2>&1 || command -v httpd >/dev/null 2>&1; then
        GLINT_WEB_SERVER=apache
    else
        GLINT_WEB_SERVER=unknown
    fi
    printf '%s' "$GLINT_WEB_SERVER"
}
