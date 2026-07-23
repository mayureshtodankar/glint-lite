# Runtime web server presence detection (read-only)

web_detect_server() {
    if [ -n "${GLINT_WEB_SERVER:-}" ]; then
        printf '%s' "$GLINT_WEB_SERVER"
        return
    fi
    if [ -n "${SERVER_SOFTWARE:-}" ]; then
        case "$SERVER_SOFTWARE" in
            *lighttpd*) GLINT_WEB_SERVER=lighttpd ;;
            *nginx*) GLINT_WEB_SERVER=nginx ;;
            *Apache*) GLINT_WEB_SERVER=apache ;;
            *Caddy*) GLINT_WEB_SERVER=caddy ;;
            *) GLINT_WEB_SERVER="$SERVER_SOFTWARE" ;;
        esac
    elif command -v lighttpd >/dev/null 2>&1 && [ -d /etc/lighttpd ]; then
        GLINT_WEB_SERVER=lighttpd
    elif command -v nginx >/dev/null 2>&1; then
        GLINT_WEB_SERVER=nginx
    elif command -v caddy >/dev/null 2>&1; then
        GLINT_WEB_SERVER=caddy
    elif command -v apache2 >/dev/null 2>&1 || command -v httpd >/dev/null 2>&1; then
        GLINT_WEB_SERVER=apache
    else
        GLINT_WEB_SERVER=unknown
    fi
    printf '%s' "$GLINT_WEB_SERVER"
}

detect_web_server() {
    web_detect_server
}

web_server_running() {
    _ws=$(web_detect_server)
    case "$_ws" in
        lighttpd) command -v lighttpd >/dev/null 2>&1 && pgrep lighttpd >/dev/null 2>&1 ;;
        nginx) command -v nginx >/dev/null 2>&1 && pgrep nginx >/dev/null 2>&1 ;;
        apache|apache2|httpd) pgrep -x httpd >/dev/null 2>&1 || pgrep -x apache2 >/dev/null 2>&1 ;;
        caddy) command -v caddy >/dev/null 2>&1 && pgrep caddy >/dev/null 2>&1 ;;
        *) return 1 ;;
    esac
}
