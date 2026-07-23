# Capability engine — single probe pass; GLINT_CAP_* flags (P1.3)

_glint_cap_set() {
    _name=$1
    _val=$2
    eval "GLINT_CAP_${_name}=${_val}"
}

_glint_cap_probe_filesystem() {
    if [ -r /proc/stat ] 2>/dev/null; then
        _glint_cap_set PROC 1
    else
        _glint_cap_set PROC 0
    fi
    if [ -d /sys/class ] 2>/dev/null; then
        _glint_cap_set SYS 1
    else
        _glint_cap_set SYS 0
    fi
}

_glint_cap_probe_stat() {
    if command -v stat >/dev/null 2>&1; then
        _glint_cap_set STAT 1
        GLINT_CAP_STAT_BIN=$(command -v stat)
    else
        _glint_cap_set STAT 0
    fi
}

_glint_cap_probe_findmnt() {
    if command -v findmnt >/dev/null 2>&1; then
        _glint_cap_set FINDMNT 1
        GLINT_CAP_FINDMNT_BIN=$(command -v findmnt)
    else
        _glint_cap_set FINDMNT 0
    fi
}

_glint_cap_sync_from_has() {
    _map="DF:DF IP:IP ETHTOOL:ETHTOOL IW:IW IFCONFIG:IFCONFIG HOSTNAME:HOSTNAME \
UNAME:UNAME JOURNALCTL:JOURNALCTL SYSTEMCTL:SYSTEMD GETENFORCE:GETENFORCE \
SELINUXENABLED:SELINUXENABLED SELINUX:SELINUX AUSEARCH:AUSEARCH"

    for _pair in $_map; do
        _cap=${_pair%%:*}
        _has=${_pair#*:}
        eval "_v=\${GLINT_HAS_${_has}:-0}"
        _glint_cap_set "$_cap" "$_v"
        eval "_bin=\${GLINT_HAS_${_has}_BIN:-}"
        if [ -n "$_bin" ]; then
            eval "GLINT_CAP_${_cap}_BIN=\$_bin"
        fi
    done
}

_glint_cap_probe_init_backends() {
    _init=$(init_detect 2>/dev/null) || _init=unknown
    case "$_init" in
        systemd)
            _glint_cap_set SYSTEMCTL "${GLINT_HAS_SYSTEMD:-0}"
            _glint_cap_set OPENRC 0
            _glint_cap_set SYSV 0
            _glint_cap_set RUNIT 0
            _glint_cap_set S6 0
            ;;
        openrc)
            _glint_cap_set OPENRC 1
            _glint_cap_set SYSTEMCTL 0
            _glint_cap_set SYSV 0
            _glint_cap_set RUNIT 0
            _glint_cap_set S6 0
            ;;
        runit)
            _glint_cap_set RUNIT 1
            _glint_cap_set SYSTEMCTL 0
            _glint_cap_set OPENRC 0
            _glint_cap_set SYSV 0
            _glint_cap_set S6 0
            ;;
        s6)
            _glint_cap_set S6 1
            _glint_cap_set SYSTEMCTL 0
            _glint_cap_set OPENRC 0
            _glint_cap_set SYSV 0
            _glint_cap_set RUNIT 0
            ;;
        sysv|busybox)
            _glint_cap_set SYSV 1
            _glint_cap_set SYSTEMCTL 0
            _glint_cap_set OPENRC 0
            _glint_cap_set RUNIT 0
            _glint_cap_set S6 0
            ;;
        *)
            _glint_cap_set SYSV 0
            _glint_cap_set SYSTEMCTL 0
            _glint_cap_set OPENRC 0
            _glint_cap_set RUNIT 0
            _glint_cap_set S6 0
            ;;
    esac
}

_glint_cap_probe_apparmor() {
    if [ -d /sys/kernel/security/apparmor ] 2>/dev/null; then
        _glint_cap_set APPARMOR 1
    else
        _glint_cap_set APPARMOR 0
    fi
}

glint_capability_init() {
    if [ -n "${GLINT_CAP_ENGINE_READY:-}" ]; then
        return 0
    fi
    platform_capabilities_init || return 1
    _glint_cap_probe_filesystem
    _glint_cap_probe_stat
    _glint_cap_probe_findmnt
    _glint_cap_sync_from_has
    _glint_cap_probe_init_backends
    _glint_cap_probe_apparmor
    GLINT_CAP_ENGINE_READY=1
    return 0
}

glint_cap_has() {
    _name=$1
    eval "_v=\${GLINT_CAP_${_name}:-}"
    [ "$_v" = 1 ]
}

glint_cap_bin() {
    _name=$1
    eval "_bin=\${GLINT_CAP_${_name}_BIN:-}"
    if [ -n "$_bin" ]; then
        printf '%s' "$_bin"
        return 0
    fi
    eval "_bin=\${GLINT_HAS_${_name}_BIN:-}"
    printf '%s' "$_bin"
}

glint_cap_network_ip_ok() {
    platform_network_use_ip
}
