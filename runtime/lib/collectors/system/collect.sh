# System information for Glint Lite

get_hostname() {
    if [ -n "${GLINT_HOSTNAME:-}" ]; then
        printf '%s' "$GLINT_HOSTNAME"
        return
    fi
    GLINT_HOSTNAME=$(uname -n 2>/dev/null)
    glint_cmd_inc
    if [ -z "$GLINT_HOSTNAME" ]; then
        GLINT_HOSTNAME=$(hostname 2>/dev/null)
        glint_cmd_inc
    fi
    [ -n "$GLINT_HOSTNAME" ] || GLINT_HOSTNAME=unknown
    printf '%s' "$GLINT_HOSTNAME"
}

get_kernel_version() {
    if [ -n "${GLINT_KERNEL:-}" ]; then
        printf '%s' "$GLINT_KERNEL"
        return
    fi
    GLINT_KERNEL=$(uname -r 2>/dev/null)
    glint_cmd_inc
    [ -n "$GLINT_KERNEL" ] || GLINT_KERNEL=unknown
    printf '%s' "$GLINT_KERNEL"
}

get_os_pretty_name() {
    if [ -r /etc/os-release ]; then
        _name=$(grep -m1 '^PRETTY_NAME=' /etc/os-release 2>/dev/null \
            | cut -d= -f2- | tr -d '"')
        if [ -n "$_name" ]; then
            printf '%s' "$_name"
            return
        fi
    fi
    if [ -r /etc/debian_version ]; then
        printf 'Debian %s' "$(cat /etc/debian_version 2>/dev/null)"
        return
    fi
    uname -s 2>/dev/null || printf 'Linux'
}

get_uptime_seconds() {
    if [ -n "${GLINT_UPTIME_SEC:-}" ]; then
        printf '%s' "$GLINT_UPTIME_SEC"
        return
    fi
    _up=$(awk '{ print int($1) }' /proc/uptime 2>/dev/null)
    if [ -n "$_up" ]; then
        GLINT_UPTIME_SEC=$_up
        printf '%s' "$_up"
    else
        GLINT_UPTIME_SEC=0
        printf '0'
    fi
}

get_load_averages() {
    _one=""
    _five=""
    _fifteen=""
    if [ -r /proc/loadavg ]; then
        read -r _one _five _fifteen _rest < /proc/loadavg 2>/dev/null || true
    fi
    if [ -n "$_one" ]; then
        printf '%s %s %s' "$_one" "$_five" "$_fifteen"
    else
        printf '— — —'
    fi
}

get_architecture() {
    if [ -n "${GLINT_ARCH:-}" ]; then
        printf '%s' "$GLINT_ARCH"
        return
    fi
    GLINT_ARCH=$(uname -m 2>/dev/null)
    glint_cmd_inc
    [ -n "$GLINT_ARCH" ] || GLINT_ARCH=unknown
    printf '%s' "$GLINT_ARCH"
}

get_system_info() {
    if [ -n "${GLINT_SYSTEM:-}" ]; then
        printf '%s' "$GLINT_SYSTEM"
        return
    fi

    if _cached=$(system_cache_read_info 2>/dev/null); then
        GLINT_SYSTEM=$_cached
        printf '%s' "$GLINT_SYSTEM"
        return
    fi

    _hostname=$(get_hostname)
    _os=$(get_os_pretty_name)
    _kernel=$(get_kernel_version)
    _arch=$(get_architecture)
    _uptime=$(get_uptime_seconds)
    _load=$(get_load_averages)
    GLINT_SYSTEM="${_hostname}|${_os}|${_kernel}|${_arch}|${_uptime}|${_load}"
    system_cache_write_info "$GLINT_SYSTEM"
    printf '%s' "$GLINT_SYSTEM"
}

collect_system() {
    if [ -n "${GLINT_SYSTEM:-}" ]; then
        system_validate "${GLINT_SYSTEM}"
        return 0
    fi
    GLINT_SYSTEM=$(get_system_info)
    system_validate "${GLINT_SYSTEM}"
}

get_shell_info() {
    if [ -n "${SHELL:-}" ]; then
        printf '%s' "$SHELL"
        return
    fi
    if [ -x /bin/sh ]; then
        printf '/bin/sh'
        return
    fi
    printf 'unknown'
}

get_web_server_info() {
    printf '%s' "${SERVER_SOFTWARE:-unknown}"
}
