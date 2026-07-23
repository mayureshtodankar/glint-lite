# Cached runtime capability detection for Glint Lite

platform_capability_cache() {
    _name=$1
    _result=$2
    eval "GLINT_HAS_${_name}=${_result}"
}

platform_capability_cached() {
    _name=$1
    eval "_val=\${GLINT_HAS_${_name}:-}"
    [ -n "$_val" ]
}

platform_capability_value() {
    _name=$1
    eval "printf '%s' \"\${GLINT_HAS_${_name}:-}\""
}

platform_has_cmd() {
    _cmd=$1
    _var=$2
    _path=""

    eval "_cached=\${${_var}:-}"
    case "$_cached" in
        1) return 0 ;;
        0) return 1 ;;
    esac

    if _path=$(command -v "$_cmd" 2>/dev/null); then
        eval "${_var}_BIN=\$_path"
        eval "${_var}=1"
        return 0
    fi
    eval "${_var}=0"
    return 1
}

platform_capabilities_init() {
    if [ -n "${GLINT_CAPABILITIES_READY:-}" ]; then
        return 0
    fi

    platform_has_cmd ip GLINT_HAS_IP
    platform_has_cmd df GLINT_HAS_DF
    platform_has_cmd ethtool GLINT_HAS_ETHTOOL
    platform_has_cmd iw GLINT_HAS_IW
    platform_has_cmd ifconfig GLINT_HAS_IFCONFIG
    platform_has_cmd hostname GLINT_HAS_HOSTNAME
    platform_has_cmd uname GLINT_HAS_UNAME
    platform_has_cmd journalctl GLINT_HAS_JOURNALCTL
    platform_has_cmd getenforce GLINT_HAS_GETENFORCE
    platform_has_cmd selinuxenabled GLINT_HAS_SELINUXENABLED
    platform_has_cmd ausearch GLINT_HAS_AUSEARCH

    platform_has_cmd systemctl GLINT_HAS_SYSTEMD
    if [ "${GLINT_HAS_SYSTEMD:-0}" -eq 0 ] && type systemd_bin >/dev/null 2>&1; then
        if systemd_bin >/dev/null 2>&1; then
            GLINT_HAS_SYSTEMD=1
        fi
    fi

    if [ "${GLINT_HAS_GETENFORCE:-0}" -eq 1 ] \
        || [ "${GLINT_HAS_SELINUXENABLED:-0}" -eq 1 ]; then
        GLINT_HAS_SELINUX=1
    else
        GLINT_HAS_SELINUX=0
    fi

    GLINT_CAPABILITIES_READY=1
    return 0
}

platform_has_ip() {
    platform_capabilities_init
    [ "${GLINT_HAS_IP:-0}" -eq 1 ]
}

platform_has_df() {
    platform_capabilities_init
    [ "${GLINT_HAS_DF:-0}" -eq 1 ]
}

platform_has_ethtool() {
    platform_capabilities_init
    [ "${GLINT_HAS_ETHTOOL:-0}" -eq 1 ]
}

platform_has_iw() {
    platform_capabilities_init
    [ "${GLINT_HAS_IW:-0}" -eq 1 ]
}

platform_has_ifconfig() {
    platform_capabilities_init
    [ "${GLINT_HAS_IFCONFIG:-0}" -eq 1 ]
}

platform_has_systemd() {
    platform_capabilities_init
    [ "${GLINT_HAS_SYSTEMD:-0}" -eq 1 ]
}

platform_has_selinux() {
    platform_capabilities_init
    [ "${GLINT_HAS_SELINUX:-0}" -eq 1 ]
}

platform_has_journalctl() {
    platform_capabilities_init
    [ "${GLINT_HAS_JOURNALCTL:-0}" -eq 1 ]
}

platform_has_hostname_cmd() {
    platform_capabilities_init
    [ "${GLINT_HAS_HOSTNAME:-0}" -eq 1 ]
}

platform_has_uname() {
    platform_capabilities_init
    [ "${GLINT_HAS_UNAME:-0}" -eq 1 ]
}

# Whether collectors may execute ip(8). On SELinux Enforcing (RHEL httpd CGI),
# /usr/sbin/ip often carries file capabilities that trigger { setcap } denials.
# On Debian/non-SELinux CGI, ip may be present but unusable (AppArmor, PATH, or
# netlink); probe like df and fall back to proc/sysfs when the probe fails.
# GLINT_FORCE_NETWORK_IP=1 overrides for testing only.
platform_network_use_ip() {
    platform_capabilities_init

    if [ "${GLINT_FORCE_NETWORK_IP:-0}" = "1" ]; then
        platform_has_ip
        return $?
    fi

    case "${GLINT_NETWORK_IP_USABLE:-}" in
        1) return 0 ;;
        0) return 1 ;;
    esac

    if ! platform_has_ip; then
        GLINT_NETWORK_IP_USABLE=0
        glint_debug network "ip unavailable (binary missing)"
        return 1
    fi

    if platform_has_selinux; then
        _ctx=$(id -Z 2>/dev/null) || _ctx=""
        case "$_ctx" in
            *:httpd_sys_script_t:*)
                GLINT_NETWORK_IP_USABLE=0
                glint_debug network "ip unavailable (SELinux CGI context; using proc/sysfs fallback)"
                return 1
                ;;
        esac

        _mode=$(getenforce 2>/dev/null) || _mode=""
        case "$_mode" in
            Permissive|Disabled) ;;
            Enforcing|"")
                GLINT_NETWORK_IP_USABLE=0
                glint_debug network "ip unavailable (SELinux enforcing/unknown; using proc/sysfs fallback)"
                return 1
                ;;
        esac
    fi

    # Probe without platform_ip() to avoid recursion with platform_network_use_ip.
    if "${GLINT_HAS_IP_BIN:-ip}" -o link show 2>/dev/null \
        | awk 'NR == 1 { ok = 1 } END { exit !ok }'; then
        GLINT_NETWORK_IP_USABLE=1
        return 0
    fi

    GLINT_NETWORK_IP_USABLE=0
    glint_debug network "ip probe failed; using proc/sysfs fallback"
    return 1
}

platform_sysfs_fallback_ok() {
    ! platform_network_use_ip
}
