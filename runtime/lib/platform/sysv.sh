# SysV init backend

sysv_available() {
    [ -d /etc/init.d ]
}

sysv_list_services() {
    for _script in /etc/init.d/*; do
        [ -x "$_script" ] || continue
        basename "$_script"
    done
}

sysv_service_status() {
    _svc=$1
    if [ ! -x "/etc/init.d/$_svc" ]; then
        printf 'missing'
        return
    fi
    if "/etc/init.d/$_svc" status >/dev/null 2>&1; then
        printf 'running'
        return
    fi
    _code=$?
    if [ "$_code" -eq 1 ] || [ "$_code" -eq 3 ]; then
        printf 'stopped'
        return
    fi
    printf 'unknown'
}

sysv_service_restart() {
    [ -x "/etc/init.d/$1" ] || return 1
    "/etc/init.d/$1" restart 2>/dev/null
}

sysv_service_reload() {
    [ -x "/etc/init.d/$1" ] || return 1
    "/etc/init.d/$1" reload 2>/dev/null
}

sysv_service_active() {
    [ "$(sysv_service_status "$1")" = "running" ]
}
