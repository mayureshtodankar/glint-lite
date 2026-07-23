# Glint Lite installer — path registry (capability/layout discovery).
# Shared workflow must use these helpers instead of hardcoding /etc/httpd,
# /etc/apache2, /usr/lib/cgi-bin, etc. Backend constants remain the source of
# truth when already defined; this module aggregates candidates for shared use.

# Populate layout-sensitive globals after backends are loaded.
path_registry_init() {
    # Ensure nginx layout vars when nginx backend is present.
    if type nginx_detect_layout >/dev/null 2>&1; then
        nginx_detect_layout 2>/dev/null || true
    fi
    if type detect_lighttpd_cgi_root >/dev/null 2>&1; then
        detect_lighttpd_cgi_root 2>/dev/null || true
    fi
    return 0
}

# Glint web-server integration config files (any layout).
paths_glint_config_candidates() {
    printf '%s\n' \
        /etc/lighttpd/conf-available/95-glint-lite.conf \
        /etc/lighttpd/conf.d/95-glint-lite.conf \
        /etc/nginx/snippets/glint-lite.conf \
        /etc/nginx/default.d/glint-lite.conf \
        /etc/nginx/conf.d/glint-lite.conf \
        /etc/apache2/conf-available/glint-lite.conf \
        /etc/apache2/conf.d/glint-lite.conf \
        /etc/httpd/conf.d/glint-lite.conf
}

# CGI symlink locations used across families.
paths_cgi_symlink_candidates() {
    printf '%s\n' \
        /usr/lib/cgi-bin/glint \
        /var/www/cgi-bin/glint \
        /var/www/localhost/cgi-bin/glint \
        /srv/www/cgi-bin/glint
}

# AuthUserFile candidates (all backends).
paths_htpasswd_candidates() {
    printf '%s\n' \
        /etc/apache2/glint-lite.htpasswd \
        /etc/httpd/glint-lite.htpasswd \
        /etc/lighttpd/glint-lite.htpasswd \
        /etc/nginx/glint-lite.htpasswd \
        "${INSTALL_DIR:-/opt/glint-lite}/config/htpasswd"
}

# Preferred CGI symlink for the selected (or existing) web server.
paths_selected_cgi_symlink() {
    case "${SELECTED_WS:-${INST_EXISTING_WS:-}}" in
        apache)
            if type apache_is_suse >/dev/null 2>&1 && apache_is_suse; then
                printf '%s' "${APACHE_CGI_SYMLINK:-/srv/www/cgi-bin/glint}"
                return 0
            fi
            printf '%s' /usr/lib/cgi-bin/glint
            ;;
        lighttpd)
            printf '%s' "${LIGHTTPD_CGI_SYMLINK:-/usr/lib/cgi-bin/glint}"
            ;;
        nginx)
            # Nginx uses fcgiwrap; symlink may still exist from prior Lighttpd.
            printf '%s' /usr/lib/cgi-bin/glint
            ;;
        *)
            printf '%s' /usr/lib/cgi-bin/glint
            ;;
    esac
}

# Nginx site include search globs (one path per line; may contain wildcards).
paths_nginx_site_globs() {
    printf '%s\n' \
        /etc/nginx/sites-enabled/\* \
        /etc/nginx/sites-available/\* \
        /etc/nginx/conf.d/\*.conf \
        /etc/nginx/http.d/\*.conf
}

# Lighttpd main config files that may contain Glint-managed includes.
paths_lighttpd_main_conf() {
    printf '%s\n' \
        /etc/lighttpd/modules.conf \
        /etc/lighttpd/lighttpd.conf
}

# Managed web integration artifacts for uninstall (configs, modules, drop-ins).
paths_managed_web_artifacts() {
    _cgi="${LIGHTTPD_CGI_CONF_NAME:-15-glint-cgi.conf}"
    _app="${LIGHTTPD_CONF_NAME:-95-glint-lite.conf}"

    printf '%s\n' \
        "/etc/lighttpd/conf-enabled/${_cgi}" \
        "/etc/lighttpd/conf-available/${_cgi}" \
        "/etc/lighttpd/conf-enabled/${_app}" \
        "/etc/lighttpd/conf-available/${_app}" \
        "/etc/lighttpd/conf.d/${_cgi}" \
        "/etc/lighttpd/conf.d/${_app}" \
        /etc/lighttpd/conf.d/10-glint-lite-modules.conf \
        /etc/nginx/snippets/glint-lite.conf \
        /etc/nginx/default.d/glint-lite.conf \
        /etc/nginx/conf.d/glint-lite.conf \
        /etc/apache2/conf-enabled/glint-lite.conf \
        /etc/apache2/conf-available/glint-lite.conf \
        /etc/apache2/conf.d/glint-lite.conf \
        /etc/httpd/conf.d/glint-lite.conf \
        /etc/httpd/conf.modules.d/15-glint-auth.conf \
        /etc/systemd/system/lighttpd.service.d/glint-lite-pid.conf \
        /etc/sudoers.d/glint-lite
    paths_htpasswd_candidates
    paths_cgi_symlink_candidates
}

# True if any Glint web integration artifact exists.
paths_any_integration_present() {
    _p=""

    while IFS= read -r _p; do
        [ -n "$_p" ] || continue
        if [ -e "$_p" ] || [ -L "$_p" ]; then
            return 0
        fi
    done <<EOF
$(paths_glint_config_candidates)
$(paths_htpasswd_candidates)
$(paths_cgi_symlink_candidates)
EOF
    return 1
}

# Apache Group directive probe files (layout discovery).
paths_apache_group_conf_candidates() {
    printf '%s\n' \
        /etc/apache2/uid.conf \
        /etc/httpd/conf/httpd.conf \
        /etc/httpd/conf.d/userdir.conf \
        /etc/apache2/apache2.conf
}
