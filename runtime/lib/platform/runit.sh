# Runit init backend (best effort)

runit_available() {
    [ -d /etc/sv ] || [ -d /service ]
}

runit_list_services() {
    _dir=""
    for _dir in /etc/sv /service; do
        [ -d "$_dir" ] || continue
        for _svc in "$_dir"/*; do
            [ -d "$_svc" ] || continue
            basename "$_svc"
        done
    done
}

runit_service_status() {
    _svc=$1
    if command -v sv >/dev/null 2>&1; then
        if sv status "$_svc" 2>/dev/null | grep -q 'run:'; then
            printf 'running'
            return
        fi
        if sv status "$_svc" 2>/dev/null | grep -q 'down:'; then
            printf 'stopped'
            return
        fi
    fi
    printf 'unknown'
}

runit_service_active() {
    [ "$(runit_service_status "$1")" = "running" ]
}

runit_service_restart() {
    command -v sv >/dev/null 2>&1 && sv restart "$1" 2>/dev/null
}

runit_service_reload() {
    command -v sv >/dev/null 2>&1 && sv reload "$1" 2>/dev/null
}
