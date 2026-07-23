# Init system detection (read-only).

PLATFORM_INIT_SYSTEM=""
PLATFORM_INIT_BACKEND=""

platform_detect_init_system() {
    PLATFORM_INIT_SYSTEM="unknown"
    PLATFORM_INIT_BACKEND=""

    if [ -d /run/systemd/system ] && shared_command_exists systemctl; then
        PLATFORM_INIT_SYSTEM="systemd"
        PLATFORM_INIT_BACKEND="systemd"
    elif shared_command_exists rc-service || [ -d /etc/runlevels ]; then
        PLATFORM_INIT_SYSTEM="openrc"
        PLATFORM_INIT_BACKEND="openrc"
    elif [ -d /etc/sv ] || [ -d /service ]; then
        PLATFORM_INIT_SYSTEM="runit"
        PLATFORM_INIT_BACKEND="runit"
    elif [ -d /etc/s6 ] || shared_command_exists s6-svstat; then
        PLATFORM_INIT_SYSTEM="s6"
        PLATFORM_INIT_BACKEND="s6"
    elif [ -d /etc/init.d ]; then
        PLATFORM_INIT_SYSTEM="sysv"
        PLATFORM_INIT_BACKEND="sysv"
    else
        PLATFORM_INIT_SYSTEM="unknown"
        PLATFORM_INIT_BACKEND="unknown"
    fi

    # Legacy alias (OpenRC capitalisation preserved for installer UI).
    case "$PLATFORM_INIT_BACKEND" in
        openrc) INIT_SYSTEM="OpenRC" ;;
        *) INIT_SYSTEM="${PLATFORM_INIT_SYSTEM:-unknown}" ;;
    esac
}

platform_init_backend() {
    printf '%s' "${PLATFORM_INIT_BACKEND:-unknown}"
}
