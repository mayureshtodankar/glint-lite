# Glint Lite installer — platform service control API.
# All init-system specifics (systemd, OpenRC, SysV, service(8)) live here.
# Workflow and backends must call these helpers — never systemctl/rc-service directly.

# Resolve init system (uses INIT_SYSTEM when already detected).
# Normalizes installer/runtime spellings (OpenRC vs openrc, SysV vs sysv).
platform_service_init() {
    _raw=""

    if [ -n "${INIT_SYSTEM:-}" ]; then
        _raw=$INIT_SYSTEM
    elif command -v systemctl >/dev/null 2>&1 \
        && [ -d /run/systemd/system ]; then
        _raw=systemd
    elif command -v rc-service >/dev/null 2>&1; then
        _raw=openrc
    elif command -v service >/dev/null 2>&1; then
        _raw=sysv
    else
        _raw=unknown
    fi

    case "$(printf '%s' "$_raw" | tr '[:upper:]' '[:lower:]')" in
        systemd) printf 'systemd' ;;
        openrc) printf 'openrc' ;;
        sysv|sysvinit) printf 'sysv' ;;
        runit) printf 'runit' ;;
        s6) printf 's6' ;;
        busybox) printf 'busybox' ;;
        *) printf 'unknown' ;;
    esac
    return 0
}

platform_service_restart() {
    _ps_unit=$1
    _init=""

    [ -n "$_ps_unit" ] || return 1
    _init=$(platform_service_init)
    case "$_init" in
        systemd)
            systemctl restart "$_ps_unit"
            return $?
            ;;
        openrc)
            rc-service "$_ps_unit" restart
            return $?
            ;;
        *)
            if command -v service >/dev/null 2>&1; then
                service "$_ps_unit" restart
                return $?
            fi
            if [ -x "/etc/init.d/${_ps_unit}" ]; then
                "/etc/init.d/${_ps_unit}" restart
                return $?
            fi
            return 1
            ;;
    esac
}

platform_service_reload() {
    _ps_unit=$1
    _init=""

    [ -n "$_ps_unit" ] || return 1
    _init=$(platform_service_init)
    case "$_init" in
        systemd)
            systemctl reload "$_ps_unit" 2>/dev/null
            return $?
            ;;
        openrc)
            rc-service "$_ps_unit" reload 2>/dev/null
            return $?
            ;;
        *)
            if command -v service >/dev/null 2>&1; then
                service "$_ps_unit" reload 2>/dev/null
                return $?
            fi
            if [ -x "/etc/init.d/${_ps_unit}" ]; then
                "/etc/init.d/${_ps_unit}" reload 2>/dev/null
                return $?
            fi
            return 1
            ;;
    esac
}

# Reload if supported; otherwise restart. Prefer for config apply / uninstall.
platform_service_reload_or_restart() {
    _ps_unit=$1

    [ -n "$_ps_unit" ] || return 1
    if platform_service_reload "$_ps_unit"; then
        return 0
    fi
    platform_service_restart "$_ps_unit"
}

platform_service_start() {
    _ps_unit=$1
    _init=""

    [ -n "$_ps_unit" ] || return 1
    _init=$(platform_service_init)
    case "$_init" in
        systemd)
            systemctl start "$_ps_unit" 2>/dev/null
            return $?
            ;;
        openrc)
            rc-service "$_ps_unit" start 2>/dev/null
            return $?
            ;;
        *)
            if command -v service >/dev/null 2>&1; then
                service "$_ps_unit" start 2>/dev/null
                return $?
            fi
            if [ -x "/etc/init.d/${_ps_unit}" ]; then
                "/etc/init.d/${_ps_unit}" start 2>/dev/null
                return $?
            fi
            return 1
            ;;
    esac
}

platform_service_stop() {
    _ps_unit=$1
    _init=""

    [ -n "$_ps_unit" ] || return 1
    _init=$(platform_service_init)
    case "$_init" in
        systemd)
            systemctl stop "$_ps_unit" 2>/dev/null
            return $?
            ;;
        openrc)
            rc-service "$_ps_unit" stop 2>/dev/null
            return $?
            ;;
        *)
            if command -v service >/dev/null 2>&1; then
                service "$_ps_unit" stop 2>/dev/null
                return $?
            fi
            if [ -x "/etc/init.d/${_ps_unit}" ]; then
                "/etc/init.d/${_ps_unit}" stop 2>/dev/null
                return $?
            fi
            return 1
            ;;
    esac
}

platform_service_enable() {
    _ps_unit=$1
    _init=""

    [ -n "$_ps_unit" ] || return 1
    _init=$(platform_service_init)
    case "$_init" in
        systemd)
            if systemctl is-enabled "$_ps_unit" >/dev/null 2>&1; then
                return 0
            fi
            systemctl enable "$_ps_unit" 2>/dev/null
            return $?
            ;;
        openrc)
            if rc-update show default 2>/dev/null | grep -Fq "${_ps_unit}"; then
                return 0
            fi
            rc-update add "$_ps_unit" default 2>/dev/null
            return $?
            ;;
        sysv|*)
            if command -v update-rc.d >/dev/null 2>&1; then
                update-rc.d "$_ps_unit" defaults 2>/dev/null
                return $?
            fi
            if command -v chkconfig >/dev/null 2>&1; then
                chkconfig "$_ps_unit" on 2>/dev/null
                return $?
            fi
            return 1
            ;;
    esac
}

platform_service_disable() {
    _ps_unit=$1
    _init=""

    [ -n "$_ps_unit" ] || return 1
    _init=$(platform_service_init)
    case "$_init" in
        systemd)
            systemctl disable "$_ps_unit" 2>/dev/null
            return $?
            ;;
        openrc)
            rc-update del "$_ps_unit" default 2>/dev/null
            return $?
            ;;
        sysv|*)
            if command -v update-rc.d >/dev/null 2>&1; then
                update-rc.d "$_ps_unit" disable 2>/dev/null
                return $?
            fi
            if command -v chkconfig >/dev/null 2>&1; then
                chkconfig "$_ps_unit" off 2>/dev/null
                return $?
            fi
            return 1
            ;;
    esac
}

platform_service_is_active() {
    _ps_unit=$1
    _init=""

    [ -n "$_ps_unit" ] || return 1
    _init=$(platform_service_init)
    case "$_init" in
        systemd)
            systemctl is-active --quiet "$_ps_unit" 2>/dev/null
            return $?
            ;;
        openrc)
            rc-service "$_ps_unit" status 2>/dev/null | grep -Eiq 'started|running'
            return $?
            ;;
        *)
            if command -v service >/dev/null 2>&1; then
                service "$_ps_unit" status >/dev/null 2>&1
                return $?
            fi
            return 1
            ;;
    esac
}

platform_service_is_enabled() {
    _ps_unit=$1
    _init=""

    [ -n "$_ps_unit" ] || return 1
    _init=$(platform_service_init)
    case "$_init" in
        systemd)
            systemctl is-enabled "$_ps_unit" >/dev/null 2>&1
            return $?
            ;;
        openrc)
            rc-update show default 2>/dev/null | grep -Fq "${_ps_unit}"
            return $?
            ;;
        *)
            return 1
            ;;
    esac
}

# Print human-readable status (for diagnostics). Never fails the caller.
platform_service_status() {
    _ps_unit=$1
    _init=""

    [ -n "$_ps_unit" ] || return 0
    _init=$(platform_service_init)
    case "$_init" in
        systemd)
            if command -v systemctl >/dev/null 2>&1; then
                systemctl status "$_ps_unit" --no-pager -l 2>&1 || true
            fi
            ;;
        openrc)
            if command -v rc-service >/dev/null 2>&1; then
                rc-service "$_ps_unit" status 2>&1 || true
            fi
            ;;
        *)
            if command -v service >/dev/null 2>&1; then
                service "$_ps_unit" status 2>&1 || true
            fi
            ;;
    esac
    return 0
}

# systemd-only helpers (no-op on other init systems).
platform_service_daemon_reload() {
    _init=$(platform_service_init)
    [ "$_init" = "systemd" ] || return 0
    systemctl daemon-reload 2>/dev/null || true
    return 0
}

platform_service_reset_failed() {
    _ps_unit=$1
    _init=$(platform_service_init)

    [ "$_init" = "systemd" ] || return 0
    [ -n "$_ps_unit" ] || return 0
    systemctl reset-failed "$_ps_unit" 2>/dev/null || true
    return 0
}

# User-facing remediation command for manuals / verify hints.
platform_service_restart_hint() {
    _ps_unit=$1
    _init=$(platform_service_init)

    case "$_init" in
        systemd) printf 'systemctl restart %s' "$_ps_unit" ;;
        openrc) printf 'rc-service %s restart' "$_ps_unit" ;;
        *) printf 'service %s restart' "$_ps_unit" ;;
    esac
}

platform_service_status_hint() {
    _ps_unit=$1
    _init=$(platform_service_init)

    case "$_init" in
        systemd) printf 'systemctl status %s' "$_ps_unit" ;;
        openrc) printf 'rc-service %s status' "$_ps_unit" ;;
        *) printf 'service %s status' "$_ps_unit" ;;
    esac
}
