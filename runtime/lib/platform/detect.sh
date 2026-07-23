# Capability-based platform detection (no distribution names)

platform_os_id() {
    if [ -n "${GLINT_PLATFORM_OS_ID:-}" ]; then
        printf '%s' "$GLINT_PLATFORM_OS_ID"
        return 0
    fi
    if [ -r /etc/os-release ]; then
        GLINT_PLATFORM_OS_ID=$(sed -n 's/^ID=//p' /etc/os-release 2>/dev/null \
            | tr -d '"' | head -n 1)
    fi
    GLINT_PLATFORM_OS_ID=${GLINT_PLATFORM_OS_ID:-unknown}
    printf '%s' "$GLINT_PLATFORM_OS_ID"
}

platform_os_pretty() {
    if [ -n "${GLINT_PLATFORM_OS_PRETTY:-}" ]; then
        printf '%s' "$GLINT_PLATFORM_OS_PRETTY"
        return 0
    fi
    if [ -r /etc/os-release ]; then
        GLINT_PLATFORM_OS_PRETTY=$(sed -n 's/^PRETTY_NAME=//p' /etc/os-release 2>/dev/null \
            | tr -d '"' | head -n 1)
    fi
    if [ -z "${GLINT_PLATFORM_OS_PRETTY:-}" ]; then
        GLINT_PLATFORM_OS_PRETTY=$(uname -s 2>/dev/null || printf 'unknown')
    fi
    printf '%s' "$GLINT_PLATFORM_OS_PRETTY"
}

platform_pkg_manager() {
    if [ -n "${GLINT_PLATFORM_PKG_MGR:-}" ]; then
        printf '%s' "$GLINT_PLATFORM_PKG_MGR"
        return 0
    fi
    if command -v apt-get >/dev/null 2>&1; then
        GLINT_PLATFORM_PKG_MGR=apt
    elif command -v dnf >/dev/null 2>&1; then
        GLINT_PLATFORM_PKG_MGR=dnf
    elif command -v yum >/dev/null 2>&1; then
        GLINT_PLATFORM_PKG_MGR=yum
    elif command -v zypper >/dev/null 2>&1; then
        GLINT_PLATFORM_PKG_MGR=zypper
    elif command -v pacman >/dev/null 2>&1; then
        GLINT_PLATFORM_PKG_MGR=pacman
    elif command -v apk >/dev/null 2>&1; then
        GLINT_PLATFORM_PKG_MGR=apk
    else
        GLINT_PLATFORM_PKG_MGR=unknown
    fi
    printf '%s' "$GLINT_PLATFORM_PKG_MGR"
}

platform_detect_webserver() {
    detect_web_server
}

platform_support_level() {
    _init=$(init_detect)
    _pkg=$(platform_pkg_manager)
    case "$_init" in
        systemd|openrc)
            case "$_pkg" in
                apt|dnf|yum|zypper|pacman|apk) printf 'supported' ;;
                *) printf 'partial' ;;
            esac
            ;;
        sysv|busybox) printf 'partial' ;;
        *) printf 'unknown' ;;
    esac
}
