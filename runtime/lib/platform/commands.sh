# Platform command wrappers for Glint Lite collectors

platform_cmd_run() {
    _bin=$1
    shift
    glint_cmd_inc
    "$_bin" "$@"
}

platform_df() {
    _mount_arg=""

    platform_has_df || return 127
    for _arg; do
        case "$_arg" in
            -*) ;;
            /*)
                _mount_arg=$_arg
                ;;
        esac
    done
    if [ -z "$_mount_arg" ]; then
        glint_debug storage "blocked global df invocation"
        return 127
    fi
    platform_cmd_run "${GLINT_HAS_DF_BIN:-df}" "$@"
}

# Whether collectors may execute df(1). Under SELinux Enforcing (httpd CGI),
# df needs getattr/search on mountpoint directories; without glint-lite policy
# the probe fails and collectors fall back to stat/statfs.
platform_storage_df_ok() {
    platform_capabilities_init

    if [ "${GLINT_FORCE_STORAGE_DF:-0}" = "1" ]; then
        platform_has_df
        return $?
    fi

    case "${GLINT_STORAGE_DF_USABLE:-}" in
        1) return 0 ;;
        0) return 1 ;;
    esac

    if ! platform_has_df; then
        GLINT_STORAGE_DF_USABLE=0
        return 1
    fi

    if platform_df -kP / 2>/dev/null \
        | awk 'NR > 1 && NF >= 6 { ok = 1 } END { exit !ok }'; then
        GLINT_STORAGE_DF_USABLE=1
        return 0
    fi

    GLINT_STORAGE_DF_USABLE=0
    if platform_has_selinux 2>/dev/null \
        && [ "$(getenforce 2>/dev/null)" = "Enforcing" ]; then
        glint_debug storage "df probe failed under SELinux Enforcing; using stat fallback"
    else
        glint_debug storage "df probe failed; using stat fallback"
    fi
    return 1
}

platform_storage_use_df() {
    platform_storage_df_ok
}

platform_statfs_ok() {
    platform_capabilities_init
    case "${GLINT_STORAGE_STAT_USABLE:-}" in
        1) return 0 ;;
        0) return 1 ;;
    esac
    if ! glint_cap_has STAT 2>/dev/null; then
        GLINT_STORAGE_STAT_USABLE=0
        return 1
    fi
    if stat -f -c '%b %a %s' / 2>/dev/null | awk 'NF == 3 && $1 + 0 > 0 { ok = 1 } END { exit !ok }'; then
        GLINT_STORAGE_STAT_USABLE=1
        return 0
    fi
    if stat -c '%b %a %s' --file-system / 2>/dev/null \
        | awk 'NF == 3 && $1 + 0 > 0 { ok = 1 } END { exit !ok }'; then
        GLINT_STORAGE_STAT_USABLE=1
        return 0
    fi
    GLINT_STORAGE_STAT_USABLE=0
    return 1
}

platform_storage_use_stat() {
    platform_statfs_ok
}

platform_ip() {
    platform_network_use_ip || return 127
    platform_cmd_run "${GLINT_HAS_IP_BIN:-ip}" "$@"
}

platform_ethtool() {
    platform_has_ethtool || return 127
    platform_cmd_run "${GLINT_HAS_ETHTOOL_BIN:-ethtool}" "$@"
}

platform_iw() {
    platform_has_iw || return 127
    platform_cmd_run "${GLINT_HAS_IW_BIN:-iw}" "$@"
}

platform_ifconfig() {
    platform_has_ifconfig || return 127
    platform_cmd_run "${GLINT_HAS_IFCONFIG_BIN:-ifconfig}" "$@"
}

platform_systemctl() {
    systemd_cmd "$@"
}

platform_hostname() {
    if platform_has_hostname_cmd; then
        platform_cmd_run "${GLINT_HAS_HOSTNAME_BIN:-hostname}" "$@"
        return $?
    fi
    return 127
}

platform_uname() {
    if platform_has_uname; then
        platform_cmd_run "${GLINT_HAS_UNAME_BIN:-uname}" "$@"
        return $?
    fi
    return 127
}
