# Glint Lite runtime platform layer loader

platform_load() {
    if [ -n "${GLINT_PLATFORM_LOADED:-}" ]; then
        return 0
    fi
    _proot="${GLINT_ROOT}/lib/platform"
    # shellcheck disable=SC1091
    . "${GLINT_ROOT}/lib/capabilities/probe.sh"
    # shellcheck disable=SC1091
    . "${_proot}/safe.sh"
    # shellcheck disable=SC1091
    . "${_proot}/filesystem.sh"
    # shellcheck disable=SC1091
    . "${_proot}/commands.sh"
    # shellcheck disable=SC1091
    . "${_proot}/detect.sh"
    # shellcheck disable=SC1091
    . "${_proot}/systemd.sh"
    # shellcheck disable=SC1091
    . "${_proot}/openrc.sh"
    # shellcheck disable=SC1091
    . "${_proot}/sysv.sh"
    # shellcheck disable=SC1091
    . "${_proot}/runit.sh"
    # shellcheck disable=SC1091
    . "${_proot}/s6.sh"
    # shellcheck disable=SC1091
    . "${_proot}/init.sh"
    # shellcheck disable=SC1091
    . "${_proot}/apache.sh"
    # shellcheck disable=SC1091
    . "${_proot}/lighttpd.sh"
    # shellcheck disable=SC1091
    . "${_proot}/nginx.sh"
    # shellcheck disable=SC1091
    . "${_proot}/webserver.sh"
    # shellcheck disable=SC1091
    . "${GLINT_ROOT}/lib/web/detect.sh"
    GLINT_PLATFORM_LOADED=1
}
