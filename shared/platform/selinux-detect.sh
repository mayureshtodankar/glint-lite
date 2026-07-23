# SELinux presence detection (read-only).

PLATFORM_SELINUX_PRESENT=0
PLATFORM_SELINUX_MODE="Not Present"

platform_selinux_present() {
    [ "${PLATFORM_SELINUX_PRESENT:-0}" -eq 1 ]
}

platform_selinux_mode() {
    printf '%s' "${PLATFORM_SELINUX_MODE:-Not Present}"
}

platform_detect_selinux() {
    PLATFORM_SELINUX_PRESENT=0
    PLATFORM_SELINUX_MODE="Not Present"

    if shared_command_exists getenforce; then
        PLATFORM_SELINUX_PRESENT=1
        PLATFORM_SELINUX_MODE=$(getenforce 2>/dev/null || printf 'Unknown')
        return 0
    fi
    if shared_command_exists selinuxenabled; then
        if selinuxenabled 2>/dev/null; then
            PLATFORM_SELINUX_PRESENT=1
            PLATFORM_SELINUX_MODE="Unknown"
        fi
    fi
}

platform_apparmor_present() {
    [ -d /sys/kernel/security/apparmor ] 2>/dev/null
}
