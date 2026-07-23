# Glint Lite installer — central platform API.
# Detection implementations live in runtime lib/platform.sh.
# This module exposes the installer-facing detect_* entry points.

# detect_os / detect_init / detect_pkg_manager print status for the installer UI.
# Underlying detection is platform_detect_* / inst_detect_*_full.

# Installer-facing detect_* wrappers (UI + logging).
# Canonical implementations: platform_detect_* in lib/platform.sh.
# Note: runtime lib/common.sh already defines detect_init_system(); do not redefine it.

detect_architecture() {
    platform_detect_architecture
}

detect_distribution() {
    platform_detect_distribution
}

detect_distribution_family() {
    platform_detect_distribution_family
}

detect_package_manager() {
    platform_detect_package_manager
}

detect_webserver() {
    platform_detect_webserver
}

detect_os() {
    platform_detect_os
    success_kv "Operating System" "$OS_NAME"
    inst_log_pass "Operating system: $OS_NAME"
}

detect_init() {
    platform_detect_init_system
    success_kv "Init System" "$INIT_SYSTEM"
    inst_log_pass "Init system: $INIT_SYSTEM"
}

detect_pkg_manager() {
    platform_detect_package_manager
    if [ -n "$PKG_MANAGER" ]; then
        _pm_label=$(printf '%s' "$PKG_MANAGER" | tr '[:lower:]' '[:upper:]')
        success_kv "Package Manager" "${_pm_label} ($(inst_pkg_status_label))"
        inst_log_pass "Package manager: $PKG_MANAGER ($INST_PKG_MANAGER_STATUS)"
    else
        warn "No package manager detected; package installation skipped"
        inst_log_warn "No package manager detected"
    fi
}

get_server_address() {
    _addr=""

    if command -v hostname >/dev/null 2>&1; then
        _addr=$(hostname -I 2>/dev/null | awk '{ print $1 }')
        if [ -n "$_addr" ]; then
            printf '%s' "$_addr"
            return
        fi
    fi
    if command -v ip >/dev/null 2>&1; then
        _addr=$(ip -4 route get 1.1.1.1 2>/dev/null \
            | awk '{for (i = 1; i <= NF; i++) if ($i == "src") { print $(i + 1); exit }}')
        if [ -n "$_addr" ]; then
            printf '%s' "$_addr"
            return
        fi
        _addr=$(ip -4 addr show scope global 2>/dev/null \
            | awk '/inet / { split($2, a, "/"); print a[1]; exit }')
        if [ -n "$_addr" ]; then
            printf '%s' "$_addr"
            return
        fi
    fi
    if command -v ifconfig >/dev/null 2>&1; then
        _addr=$(ifconfig 2>/dev/null \
            | awk '/inet / && $2 != "127.0.0.1" { gsub(/addr:/, "", $2); print $2; exit }')
        if [ -n "$_addr" ]; then
            printf '%s' "$_addr"
            return
        fi
    fi
    hostname 2>/dev/null || printf 'localhost'
}

is_alpine() {
    [ "$OS_ID" = "alpine" ] || [ -r /etc/alpine-release ]
}
