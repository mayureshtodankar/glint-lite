# s6 init backend (best effort)

s6_available() {
    command -v s6-svstat >/dev/null 2>&1 || [ -d /etc/s6 ]
}

s6_list_services() {
    _dir=""
    for _dir in /etc/s6 /run/service; do
        [ -d "$_dir" ] || continue
        for _svc in "$_dir"/*; do
            [ -d "$_svc" ] || continue
            basename "$_svc"
        done
    done
}

s6_service_status() {
    _svc=$1
    if command -v s6-svstat >/dev/null 2>&1 && [ -d "/run/service/$_svc" ]; then
        if s6-svstat "/run/service/$_svc" 2>/dev/null | grep -q '^up '; then
            printf 'running'
            return
        fi
        printf 'stopped'
        return
    fi
    printf 'unknown'
}

s6_service_active() {
    [ "$(s6_service_status "$1")" = "running" ]
}

s6_service_restart() {
    command -v s6-svc >/dev/null 2>&1 && s6-svc -r "/run/service/$1" 2>/dev/null
}

s6_service_reload() {
    command -v s6-svc >/dev/null 2>&1 && s6-svc -1 "/run/service/$1" 2>/dev/null
}
