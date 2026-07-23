# OpenRC backend

openrc_available() {
    command -v rc-status >/dev/null 2>&1 \
        || command -v rc-service >/dev/null 2>&1
}

openrc_status_snapshot() {
    if [ -n "${GLINT_OPENRC_STATUS:-}" ]; then
        printf '%s' "$GLINT_OPENRC_STATUS"
        return 0
    fi
    if cache_valid openrc_status 30; then
        GLINT_OPENRC_STATUS=$(cache_body openrc_status)
        printf '%s' "$GLINT_OPENRC_STATUS"
        return 0
    fi
    if ! command -v rc-status >/dev/null 2>&1; then
        return 1
    fi
    glint_cmd_inc
    GLINT_OPENRC_STATUS=$(rc-status -s 2>/dev/null)
    cache_write openrc_status "$GLINT_OPENRC_STATUS" 30 "${COLLECTOR_VERSION:-3}"
    printf '%s' "$GLINT_OPENRC_STATUS"
}

openrc_list_running_services() {
    _status=$(openrc_status_snapshot) || return 1
    if [ -n "$_status" ]; then
        printf '%s\n' "$_status" | awk '/^[[:space:]]+[a-zA-Z0-9]/ {
            svc = $1
            if (svc == "Status") next
            if ($0 ~ /started|running/) print svc
        }'
        return 0
    fi
    for _script in /etc/init.d/*; do
        [ -x "$_script" ] || continue
        basename "$_script"
    done
}

openrc_service_status() {
    _svc=$1
    _out=$(openrc_status_snapshot) || return 1
    _line=$(printf '%s\n' "$_out" | awk -v s="$_svc" '$1 == s { line = $0 } END { print line }')
    case "$_line" in
        *stopped*|*not*running*) printf 'stopped' ;;
        *started*|*running*) printf 'running' ;;
        *crashed*|*failed*) printf 'failed' ;;
        *)
            if [ -x "/etc/init.d/$_svc" ]; then
                printf 'stopped'
            else
                printf 'missing'
            fi
            ;;
    esac
}

openrc_service_restart() {
    command -v rc-service >/dev/null 2>&1 || return 1
    rc-service "$1" restart 2>/dev/null
}

openrc_service_reload() {
    command -v rc-service >/dev/null 2>&1 || return 1
    rc-service "$1" reload 2>/dev/null
}

openrc_service_enable() {
    command -v rc-update >/dev/null 2>&1 || return 1
    rc-update add "$1" default 2>/dev/null
}

openrc_service_active() {
    [ "$(openrc_service_status "$1")" = "running" ]
}
