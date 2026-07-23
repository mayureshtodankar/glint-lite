# Nginx backend helpers

nginx_bin() {
    command -v nginx >/dev/null 2>&1 && command -v nginx
}

nginx_configtest() {
    _bin=$(nginx_bin) || return 1
    "$_bin" -t 2>/dev/null
}

nginx_reload() {
    service_reload nginx
}

nginx_service_name() {
    printf 'nginx'
}

nginx_config_dirs() {
    for _dir in /etc/nginx /etc/nginx/conf.d /etc/nginx/sites-enabled; do
        [ -d "$_dir" ] && printf '%s\n' "$_dir"
    done
}

nginx_document_root() {
    if [ -r /etc/nginx/nginx.conf ]; then
        _root=$(grep -E '^\s*root\s+' /etc/nginx/nginx.conf 2>/dev/null \
            | head -n 1 | awk '{ print $2 }' | tr -d ';')
        if [ -n "$_root" ] && [ -d "$_root" ]; then
            printf '%s' "$_root"
            return 0
        fi
    fi
    for _dir in /usr/share/nginx/html /var/www/html /srv/www/htdocs; do
        [ -d "$_dir" ] && printf '%s' "$_dir" && return 0
    done
    printf ''
}
