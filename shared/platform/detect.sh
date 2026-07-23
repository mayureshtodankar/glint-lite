# Platform detection orchestrator and public API.

platform_detect_all() {
    platform_detect_architecture
    platform_detect_kernel
    platform_detect_shell
    platform_detect_busybox
    platform_detect_os
    platform_detect_init_system
    platform_detect_package_manager
    platform_detect_webservers
    platform_detect_cgi_directory
    platform_collect_detected_commands
    platform_detect_selinux
}

platform_detect_distribution() {
    platform_detect_os
}

platform_detect_distribution_family() {
    platform_detect_os
    printf '%s' "${PLATFORM_COMPAT_TIER:-unknown}"
}

platform_detect_webserver() {
    platform_detect_webservers
}

# Alias for installer README compatibility.
platform_detect_webservers_list() {
    platform_detect_webservers
}

platform_init() {
    _ver=${1:-unknown}
    _root=${2:-.}
    INST_GLIB_VERSION="$_ver"
    INST_REPO_ROOT="$_root"
    INST_VERSION="${INST_VERSION:-$_ver}"
    INST_LOG_FILE="${INST_LOG_FILE:-/tmp/glint-platform.log}"
    : >> "$INST_LOG_FILE" 2>/dev/null || INST_LOG_FILE="/tmp/glint-platform.log"
}
