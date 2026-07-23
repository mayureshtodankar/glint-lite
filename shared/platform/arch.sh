# Architecture detection and normalization.

PLATFORM_ARCH=""
PLATFORM_ARCH_FAMILY=""
PLATFORM_ARCH_BITS=""

platform_detect_architecture() {
    _raw=$(uname -m 2>/dev/null || printf 'unknown')

    case "$_raw" in
        x86_64|amd64)
            PLATFORM_ARCH="x86_64"
            PLATFORM_ARCH_FAMILY="x86"
            PLATFORM_ARCH_BITS="64"
            ;;
        i686|i386|i486|i586)
            PLATFORM_ARCH="x86"
            PLATFORM_ARCH_FAMILY="x86"
            PLATFORM_ARCH_BITS="32"
            ;;
        aarch64|arm64)
            PLATFORM_ARCH="arm64"
            PLATFORM_ARCH_FAMILY="arm"
            PLATFORM_ARCH_BITS="64"
            ;;
        armv7l|armv7|armv6l|armv6)
            PLATFORM_ARCH="armv7"
            PLATFORM_ARCH_FAMILY="arm"
            PLATFORM_ARCH_BITS="32"
            ;;
        riscv64)
            PLATFORM_ARCH="riscv64"
            PLATFORM_ARCH_FAMILY="riscv"
            PLATFORM_ARCH_BITS="64"
            ;;
        riscv32)
            PLATFORM_ARCH="riscv32"
            PLATFORM_ARCH_FAMILY="riscv"
            PLATFORM_ARCH_BITS="32"
            ;;
        *)
            PLATFORM_ARCH="$_raw"
            PLATFORM_ARCH_FAMILY="unknown"
            PLATFORM_ARCH_BITS=""
            ;;
    esac

    # Legacy aliases used by installer and glintctl during transition.
    INST_ARCH="$PLATFORM_ARCH"
}

platform_arch_family() {
    printf '%s' "${PLATFORM_ARCH_FAMILY:-unknown}"
}

platform_arch_bits() {
    if [ -n "${PLATFORM_ARCH_BITS:-}" ]; then
        printf '%s' "$PLATFORM_ARCH_BITS"
        return
    fi
    case "${PLATFORM_ARCH:-}" in
        x86_64|arm64|riscv64) printf '64' ;;
        x86|armv7|riscv32) printf '32' ;;
        *) printf '' ;;
    esac
}

platform_os_family() {
    _id=${PLATFORM_OS_ID:-${OS_ID:-unknown}}
    case "$_id" in
        debian|ubuntu|raspbian|dietpi|armbian|linuxmint|pop) printf 'debian' ;;
        rhel|centos|rocky|almalinux|fedora|ol|amzn) printf 'redhat' ;;
        opensuse*|sles|suse) printf 'suse' ;;
        arch|manjaro|endeavouros) printf 'arch' ;;
        alpine) printf 'alpine' ;;
        gentoo) printf 'gentoo' ;;
        void) printf 'void' ;;
        nixos) printf 'nixos' ;;
        *) printf 'unknown' ;;
    esac
}
