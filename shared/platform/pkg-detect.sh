# Package manager detection (read-only).

PLATFORM_PKG_MANAGER=""
PLATFORM_PKG_MANAGER_STATUS="UNKNOWN"
PLATFORM_PKG_CAP_INSTALL=0
PLATFORM_PKG_CAP_REMOVE=0
PLATFORM_PKG_CAP_UPDATE=0
PLATFORM_PKG_CAP_QUERY=0
PLATFORM_PKG_CAP_SEARCH=0

platform_pkg_probe_capabilities() {
    _pm=$1
    PLATFORM_PKG_CAP_INSTALL=0
    PLATFORM_PKG_CAP_REMOVE=0
    PLATFORM_PKG_CAP_UPDATE=0
    PLATFORM_PKG_CAP_QUERY=0
    PLATFORM_PKG_CAP_SEARCH=0
    PLATFORM_PKG_MANAGER_STATUS="UNKNOWN"

    case "$_pm" in
        apt)
            shared_command_exists apt-get && PLATFORM_PKG_CAP_INSTALL=1
            shared_command_exists apt-get && PLATFORM_PKG_CAP_REMOVE=1
            shared_command_exists apt-get && PLATFORM_PKG_CAP_UPDATE=1
            shared_command_exists dpkg && PLATFORM_PKG_CAP_QUERY=1
            shared_command_exists apt-cache && PLATFORM_PKG_CAP_SEARCH=1
            if [ "$PLATFORM_PKG_CAP_INSTALL" -eq 1 ] \
                && [ "$PLATFORM_PKG_CAP_QUERY" -eq 1 ]; then
                PLATFORM_PKG_MANAGER_STATUS="SUPPORTED"
            elif [ "$PLATFORM_PKG_CAP_INSTALL" -eq 1 ]; then
                PLATFORM_PKG_MANAGER_STATUS="PARTIALLY_SUPPORTED"
            fi
            ;;
        apk)
            shared_command_exists apk && PLATFORM_PKG_CAP_INSTALL=1
            shared_command_exists apk && PLATFORM_PKG_CAP_REMOVE=1
            shared_command_exists apk && PLATFORM_PKG_CAP_UPDATE=1
            shared_command_exists apk && PLATFORM_PKG_CAP_QUERY=1
            shared_command_exists apk && PLATFORM_PKG_CAP_SEARCH=1
            if [ "$PLATFORM_PKG_CAP_INSTALL" -eq 1 ]; then
                PLATFORM_PKG_MANAGER_STATUS="SUPPORTED"
            fi
            ;;
        dnf|yum)
            shared_command_exists "$_pm" && PLATFORM_PKG_CAP_INSTALL=1
            shared_command_exists "$_pm" && PLATFORM_PKG_CAP_REMOVE=1
            shared_command_exists "$_pm" && PLATFORM_PKG_CAP_UPDATE=1
            shared_command_exists rpm && PLATFORM_PKG_CAP_QUERY=1
            shared_command_exists "$_pm" && PLATFORM_PKG_CAP_SEARCH=1
            if [ "$PLATFORM_PKG_CAP_INSTALL" -eq 1 ] \
                && [ "$PLATFORM_PKG_CAP_QUERY" -eq 1 ]; then
                PLATFORM_PKG_MANAGER_STATUS="SUPPORTED"
            elif [ "$PLATFORM_PKG_CAP_INSTALL" -eq 1 ]; then
                PLATFORM_PKG_MANAGER_STATUS="PARTIALLY_SUPPORTED"
            fi
            ;;
        pacman)
            shared_command_exists pacman && PLATFORM_PKG_CAP_INSTALL=1
            shared_command_exists pacman && PLATFORM_PKG_CAP_REMOVE=1
            shared_command_exists pacman && PLATFORM_PKG_CAP_UPDATE=1
            shared_command_exists pacman && PLATFORM_PKG_CAP_QUERY=1
            shared_command_exists pacman && PLATFORM_PKG_CAP_SEARCH=1
            if [ "$PLATFORM_PKG_CAP_INSTALL" -eq 1 ]; then
                PLATFORM_PKG_MANAGER_STATUS="SUPPORTED"
            fi
            ;;
        zypper)
            shared_command_exists zypper && PLATFORM_PKG_CAP_INSTALL=1
            shared_command_exists zypper && PLATFORM_PKG_CAP_REMOVE=1
            shared_command_exists zypper && PLATFORM_PKG_CAP_UPDATE=1
            shared_command_exists rpm && PLATFORM_PKG_CAP_QUERY=1
            if [ "$PLATFORM_PKG_CAP_INSTALL" -eq 1 ] \
                && [ "$PLATFORM_PKG_CAP_QUERY" -eq 1 ]; then
                PLATFORM_PKG_MANAGER_STATUS="SUPPORTED"
            elif [ "$PLATFORM_PKG_CAP_INSTALL" -eq 1 ]; then
                PLATFORM_PKG_MANAGER_STATUS="PARTIALLY_SUPPORTED"
            fi
            ;;
        *)
            PLATFORM_PKG_MANAGER_STATUS="UNKNOWN"
            ;;
    esac

    # Legacy aliases.
    INST_PKG_CAP_INSTALL=$PLATFORM_PKG_CAP_INSTALL
    INST_PKG_CAP_REMOVE=$PLATFORM_PKG_CAP_REMOVE
    INST_PKG_CAP_UPDATE=$PLATFORM_PKG_CAP_UPDATE
    INST_PKG_CAP_QUERY=$PLATFORM_PKG_CAP_QUERY
    INST_PKG_CAP_SEARCH=$PLATFORM_PKG_CAP_SEARCH
    INST_PKG_MANAGER_STATUS="$PLATFORM_PKG_MANAGER_STATUS"
}

platform_detect_package_manager() {
    PLATFORM_PKG_MANAGER=""

    if shared_command_exists apt-get; then
        PLATFORM_PKG_MANAGER="apt"
    elif shared_command_exists apk; then
        PLATFORM_PKG_MANAGER="apk"
    elif shared_command_exists dnf; then
        PLATFORM_PKG_MANAGER="dnf"
    elif shared_command_exists yum; then
        PLATFORM_PKG_MANAGER="yum"
    elif shared_command_exists pacman; then
        PLATFORM_PKG_MANAGER="pacman"
    elif shared_command_exists zypper; then
        PLATFORM_PKG_MANAGER="zypper"
    fi

    if [ -n "$PLATFORM_PKG_MANAGER" ]; then
        platform_pkg_probe_capabilities "$PLATFORM_PKG_MANAGER"
    else
        PLATFORM_PKG_MANAGER_STATUS="UNKNOWN"
        INST_PKG_MANAGER_STATUS="UNKNOWN"
    fi

    PKG_MANAGER="$PLATFORM_PKG_MANAGER"
}

platform_pkg_status_label() {
    case "${PLATFORM_PKG_MANAGER_STATUS:-UNKNOWN}" in
        SUPPORTED) printf 'Supported' ;;
        PARTIALLY_SUPPORTED) printf 'Partially Supported' ;;
        *) printf 'Unknown / Manual' ;;
    esac
}

platform_can_auto_install_deps() {
    case "${PLATFORM_PKG_MANAGER:-}" in
        apt|apk|dnf|yum|pacman|zypper)
            [ "${PLATFORM_PKG_CAP_INSTALL:-0}" -eq 1 ] && return 0
            ;;
    esac
    return 1
}
