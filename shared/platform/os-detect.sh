# Operating system detection (read-only).

PLATFORM_OS_NAME=""
PLATFORM_OS_ID=""
PLATFORM_OS_VERSION=""
PLATFORM_COMPAT_TIER="unknown"

platform_detect_os() {
    PLATFORM_OS_NAME="${PLATFORM_OS_NAME:-Unknown}"
    PLATFORM_OS_ID="${PLATFORM_OS_ID:-unknown}"
    PLATFORM_OS_VERSION=""
    PLATFORM_COMPAT_TIER="unknown"

    if [ -r /etc/os-release ]; then
        # shellcheck disable=SC1091
        . /etc/os-release
        PLATFORM_OS_ID="${ID:-unknown}"
        PLATFORM_OS_VERSION="${VERSION_ID:-unknown}"
        if [ -n "${PRETTY_NAME:-}" ]; then
            PLATFORM_OS_NAME="$PRETTY_NAME"
        elif [ -n "${NAME:-}" ] && [ -n "${VERSION_ID:-}" ]; then
            PLATFORM_OS_NAME="${NAME} ${VERSION_ID}"
        elif [ -n "${NAME:-}" ]; then
            PLATFORM_OS_NAME="$NAME"
        fi
    elif [ -r /etc/alpine-release ]; then
        PLATFORM_OS_ID="alpine"
        PLATFORM_OS_VERSION=$(cat /etc/alpine-release 2>/dev/null)
        PLATFORM_OS_NAME="Alpine ${PLATFORM_OS_VERSION}"
    fi

    case "$PLATFORM_OS_ID" in
        debian|ubuntu|raspbian|dietpi|armbian)
            PLATFORM_COMPAT_TIER="official"
            ;;
        alpine|rocky|almalinux|centos|rhel|fedora|opensuse*|sles|suse)
            PLATFORM_COMPAT_TIER="community"
            ;;
        arch|manjaro|endeavouros)
            PLATFORM_COMPAT_TIER="experimental"
            ;;
        gentoo|void|nixos)
            PLATFORM_COMPAT_TIER="best_effort"
            ;;
        *)
            PLATFORM_COMPAT_TIER="unknown"
            ;;
    esac

    # Legacy aliases.
    OS_NAME="$PLATFORM_OS_NAME"
    OS_ID="$PLATFORM_OS_ID"
    INST_OS_VERSION="$PLATFORM_OS_VERSION"
    INST_COMPAT_TIER="$PLATFORM_COMPAT_TIER"
}

platform_compat_label() {
    case "${PLATFORM_COMPAT_TIER:-unknown}" in
        official) printf 'Officially Supported' ;;
        community) printf 'Community Supported' ;;
        experimental) printf 'Experimental' ;;
        best_effort) printf 'Best Effort' ;;
        *) printf 'Not Officially Supported' ;;
    esac
}

platform_is_officially_supported() {
    [ "${PLATFORM_COMPAT_TIER:-}" = "official" ] \
        && [ "${PLATFORM_PKG_MANAGER_STATUS:-}" = "SUPPORTED" ]
}
