# Apache httpd backend helpers

apache_control_bin() {
    for _bin in apache2ctl apachectl httpd; do
        if command -v "$_bin" >/dev/null 2>&1; then
            command -v "$_bin"
            return 0
        fi
    done
    return 1
}

apache_configtest() {
    _bin=$(apache_control_bin) || return 1
    "$_bin" configtest 2>/dev/null || "$_bin" -t 2>/dev/null
}

apache_reload() {
    _svc=$(apache_service_name)
    service_reload "$_svc"
}

apache_service_name() {
    for _svc in apache2 httpd; do
        if systemd_available && systemd_cmd is-enabled "$_svc" >/dev/null 2>&1; then
            printf '%s' "$_svc"
            return 0
        fi
        if service_running "$_svc" 2>/dev/null; then
            printf '%s' "$_svc"
            return 0
        fi
    done
    if command -v apache2 >/dev/null 2>&1; then
        printf 'apache2'
    else
        printf 'httpd'
    fi
}

apache_config_dirs() {
    for _dir in /etc/apache2 /etc/httpd /etc/apache2/conf.d; do
        [ -d "$_dir" ] && printf '%s\n' "$_dir"
    done
}

apache_document_root() {
    for _dir in /var/www/html /srv/www/htdocs /usr/local/apache2/htdocs; do
        [ -d "$_dir" ] && printf '%s' "$_dir" && return 0
    done
    printf ''
}
