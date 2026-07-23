# systemd backend

systemd_bin() {
    if [ -n "${GLINT_SYSTEMCTL_BIN:-}" ] && [ -x "$GLINT_SYSTEMCTL_BIN" ]; then
        printf '%s' "$GLINT_SYSTEMCTL_BIN"
        return 0
    fi
    if command -v systemctl >/dev/null 2>&1; then
        GLINT_SYSTEMCTL_BIN=$(command -v systemctl)
        printf '%s' "$GLINT_SYSTEMCTL_BIN"
        return 0
    fi
    for _bin in /usr/bin/systemctl /bin/systemctl; do
        if [ -x "$_bin" ]; then
            GLINT_SYSTEMCTL_BIN=$_bin
            printf '%s' "$GLINT_SYSTEMCTL_BIN"
            return 0
        fi
    done
    return 1
}

systemd_available() {
    systemd_bin >/dev/null 2>&1
}

systemd_cmd() {
    _bin=$(systemd_bin) || return 127
    SYSTEMD_COLORS=0 \
    DBUS_SYSTEM_BUS_ADDRESS="${DBUS_SYSTEM_BUS_ADDRESS:-unix:path=/run/dbus/system_bus_socket}" \
    PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:${PATH:-}" \
    "$_bin" "$@"
}

systemd_parse_list_units() {
    awk '
        NF {
            unit = $1
            sub(/^●/, "", unit)
            sub(/\.service$/, "", unit)
            if (unit != "" && unit !~ /\.\.\.$/) {
                print unit
            }
        }
    '
}

systemd_list_running_units() {
    if ! systemd_available; then
        return 1
    fi
    _err_file="${GLINT_CACHE:-${TMPDIR:-/tmp}}/systemd_list.err"
    glint_cmd_inc
    _raw=$(systemd_cmd list-units --type=service --state=running \
        --no-pager --no-legend 2>"$_err_file")
    _rc=$?
    _stderr=$(cat "$_err_file" 2>/dev/null)
    rm -f "$_err_file" 2>/dev/null

    if [ -n "$_raw" ]; then
        printf '%s\n' "$_raw" | systemd_parse_list_units
        return 0
    fi

    glint_cmd_inc
    _raw_fb=$(systemd_cmd show --type=service --state=running \
        -p Id --value --no-pager 2>/dev/null)
    if [ -n "$_raw_fb" ]; then
        printf '%s\n' "$_raw_fb" | sed 's/\.service$//'
        return 0
    fi

    if type log_runtime >/dev/null 2>&1; then
        log_runtime "systemd_list_running_units: empty (rc=${_rc}) stderr=${_stderr:-none}"
    fi
    return 1
}

systemd_service_active() {
    _svc=$1
    systemd_cmd is-active --quiet "${_svc}.service" 2>/dev/null \
        || systemd_cmd is-active --quiet "$_svc" 2>/dev/null
}

systemd_service_restart() {
    _svc=$1
    systemd_cmd restart "${_svc}.service" 2>/dev/null \
        || systemd_cmd restart "$_svc" 2>/dev/null
}

systemd_service_reload() {
    _svc=$1
    systemd_cmd reload "${_svc}.service" 2>/dev/null \
        || systemd_cmd reload "$_svc" 2>/dev/null
}

systemd_service_enable() {
    _svc=$1
    systemd_cmd enable "$_svc" 2>/dev/null
}

systemd_service_start() {
    _svc=$1
    systemd_cmd start "${_svc}.service" 2>/dev/null \
        || systemd_cmd start "$_svc" 2>/dev/null
}
