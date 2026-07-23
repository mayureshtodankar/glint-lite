# Init system abstraction and service control dispatch

init_detect() {
    if [ -n "${GLINT_INIT_SYSTEM:-}" ] && [ "$GLINT_INIT_SYSTEM" != unknown ]; then
        printf '%s' "$GLINT_INIT_SYSTEM"
        return
    fi
    if init_has_systemd; then
        GLINT_INIT_SYSTEM=systemd
    elif command -v rc-service >/dev/null 2>&1 || command -v rc-status >/dev/null 2>&1; then
        GLINT_INIT_SYSTEM=openrc
    elif [ -d /etc/runit/sv ]; then
        GLINT_INIT_SYSTEM=runit
    elif command -v s6-svstat >/dev/null 2>&1; then
        GLINT_INIT_SYSTEM=s6
    elif command -v busybox >/dev/null 2>&1 && [ -d /etc/init.d ]; then
        GLINT_INIT_SYSTEM=busybox
    elif [ -d /etc/init.d ]; then
        GLINT_INIT_SYSTEM=sysv
    else
        GLINT_INIT_SYSTEM=unknown
    fi
    printf '%s' "$GLINT_INIT_SYSTEM"
}

init_has_systemd() {
    # Never read /proc/1 under CGI — httpd_sys_script_t is denied init_t and
    # produces "Init system not detected" even on systemd hosts.
    # systemctl on PATH is enough to classify the backend; live listing may
    # still fail under SELinux and then rely on the seeded service cache.
    if systemd_bin >/dev/null 2>&1; then
        return 0
    fi
    if [ -d /run/systemd/system ] 2>/dev/null; then
        return 0
    fi
    if [ -d /etc/systemd/system ] 2>/dev/null; then
        return 0
    fi
    if [ -x /usr/lib/systemd/systemd ] 2>/dev/null \
        || [ -x /lib/systemd/systemd ] 2>/dev/null; then
        return 0
    fi
    return 1
}

init_list_running_units() {
    case "$(init_detect)" in
        systemd)
            if systemd_available; then
                systemd_list_running_units
                return $?
            fi
            sysv_list_services
            ;;
        openrc)
            openrc_list_running_services
            ;;
        runit)
            runit_list_services
            ;;
        s6)
            s6_list_services
            ;;
        *)
            sysv_list_services
            ;;
    esac
}

service_running() {
    _svc=$1
    case "$(init_detect)" in
        systemd)
            systemd_service_active "$_svc"
            ;;
        openrc)
            openrc_service_active "$_svc"
            ;;
        runit)
            runit_service_active "$_svc"
            ;;
        s6)
            s6_service_active "$_svc"
            ;;
        *)
            sysv_service_active "$_svc"
            ;;
    esac
}

service_restart() {
    _svc=$1
    case "$(init_detect)" in
        systemd) systemd_service_restart "$_svc" ;;
        openrc) openrc_service_restart "$_svc" ;;
        runit) runit_service_restart "$_svc" ;;
        s6) s6_service_restart "$_svc" ;;
        *) sysv_service_restart "$_svc" ;;
    esac
}

service_reload() {
    _svc=$1
    case "$(init_detect)" in
        systemd)
            systemd_service_reload "$_svc" || systemd_service_restart "$_svc"
            ;;
        openrc) openrc_service_reload "$_svc" ;;
        runit) runit_service_reload "$_svc" ;;
        s6) s6_service_reload "$_svc" ;;
        *) sysv_service_reload "$_svc" ;;
    esac
}

service_enable() {
    _svc=$1
    case "$(init_detect)" in
        systemd) systemd_service_enable "$_svc" ;;
        openrc) openrc_service_enable "$_svc" ;;
        *) return 1 ;;
    esac
}

service_start() {
    _svc=$1
    case "$(init_detect)" in
        systemd) systemd_service_start "$_svc" ;;
        openrc)
            command -v rc-service >/dev/null 2>&1 \
                && rc-service "$_svc" start 2>/dev/null
            ;;
        *)
            [ -x "/etc/init.d/$_svc" ] && "/etc/init.d/$_svc" start 2>/dev/null
            ;;
    esac
}
