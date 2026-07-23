# Web server presence detection (read-only).

PLATFORM_WEBSERVER_LIST=""

platform_detect_webservers() {
    _list=""

    if shared_command_exists lighttpd; then
        _list="${_list}${_list:+, }Lighttpd"
    fi
    if shared_command_exists nginx; then
        _list="${_list}${_list:+, }Nginx"
    fi
    if shared_command_exists apache2 || shared_command_exists httpd; then
        _list="${_list}${_list:+, }Apache"
    fi
    if shared_command_exists caddy; then
        _list="${_list}${_list:+, }Caddy"
    fi

    [ -n "$_list" ] || _list="None detected"
    PLATFORM_WEBSERVER_LIST="$_list"
    INST_WS_LIST="$_list"
}

platform_has_webserver() {
    shared_command_exists lighttpd \
        || shared_command_exists nginx \
        || shared_command_exists apache2 \
        || shared_command_exists httpd \
        || shared_command_exists caddy
}
