# Lighttpd backend helpers

lighttpd_bin() {
    command -v lighttpd >/dev/null 2>&1 && command -v lighttpd
}

lighttpd_configtest() {
    _bin=$(lighttpd_bin) || return 1
    if [ -f /etc/lighttpd/lighttpd.conf ]; then
        "$_bin" -tt -f /etc/lighttpd/lighttpd.conf 2>/dev/null \
            || "$_bin" -t -f /etc/lighttpd/lighttpd.conf 2>/dev/null
        return $?
    fi
    return 1
}

lighttpd_reload() {
    service_reload lighttpd
}

lighttpd_service_name() {
    printf 'lighttpd'
}

lighttpd_config_dirs() {
    for _dir in /etc/lighttpd /etc/lighttpd/conf.d /etc/lighttpd/conf-enabled; do
        [ -d "$_dir" ] && printf '%s\n' "$_dir"
    done
}

lighttpd_document_root() {
    for _dir in /var/www/localhost/htdocs /srv/www/htdocs /var/www/html; do
        [ -d "$_dir" ] && printf '%s' "$_dir" && return 0
    done
    printf ''
}
