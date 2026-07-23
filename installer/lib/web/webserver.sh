# Glint Lite installer — common web server helpers.

SELECTED_WS="${SELECTED_WS:-}"
WEB_USER="${WEB_USER:-www-data}"
WS_LIGHTTPD=0
WS_NGINX=0
WS_APACHE=0
WS_CADDY=0
CLI_WEBSERVER="${CLI_WEBSERVER:-}"

CONFIG_PATH=""
CONFIG_BACKUP=""
CONFIG_WAS_NEW=0
CGI_CONFIG_BACKUP=""
CGI_CONFIG_WAS_NEW=0
GLINT_TEMPLATE_RENDERED=0
GLINT_CONFIG_AUDIT_SECTION=0
GLINT_RELOAD_OK=0
GLINT_DEFER_AUDIT_OUTPUT=0
GLINT_CFG_RENDERED=-1
GLINT_CFG_INSTALLED=-1
GLINT_CFG_SYNTAX=-1
GLINT_CFG_RELOAD=-1
GLINT_CFG_EFFECTIVE=-1
GLINT_VALIDATE_COMMAND=""
GLINT_VALIDATE_OUTPUT=""
GLINT_VALIDATE_WARNINGS=""
GLINT_VALIDATE_FIRST_ERROR=""

display_webserver_name() {
    case "$1" in
        lighttpd) printf 'Lighttpd' ;;
        nginx) printf 'Nginx' ;;
        apache) printf 'Apache' ;;
        *) printf '%s' "$1" ;;
    esac
}

detect_web_user() {
    if [ -n "${GLINT_WEB_USER:-}" ]; then
        WEB_USER="$GLINT_WEB_USER"
        return 0
    fi
    case "$SELECTED_WS" in
        lighttpd)
            if id lighttpd >/dev/null 2>&1; then
                WEB_USER="lighttpd"
            elif id www-data >/dev/null 2>&1; then
                WEB_USER="www-data"
            fi
            ;;
        nginx)
            if id nginx >/dev/null 2>&1; then
                WEB_USER="nginx"
            elif id www-data >/dev/null 2>&1; then
                WEB_USER="www-data"
            fi
            ;;
        apache)
            if type apache_detect_web_user >/dev/null 2>&1; then
                _apache_user=$(apache_detect_web_user 2>/dev/null || true)
                if [ -n "$_apache_user" ]; then
                    WEB_USER="$_apache_user"
                fi
            elif id www-data >/dev/null 2>&1; then
                WEB_USER="www-data"
            elif id apache >/dev/null 2>&1; then
                WEB_USER="apache"
            fi
            ;;
    esac
    log_msg "Web server user: $WEB_USER"
}

detect_webservers() {
    WS_LIGHTTPD=0
    WS_NGINX=0
    WS_APACHE=0
    WS_CADDY=0

    command -v lighttpd >/dev/null 2>&1 && WS_LIGHTTPD=1
    command -v nginx >/dev/null 2>&1 && WS_NGINX=1
    if command -v apache2 >/dev/null 2>&1 || command -v httpd >/dev/null 2>&1; then
        WS_APACHE=1
    fi
    command -v caddy >/dev/null 2>&1 && WS_CADDY=1

    if [ "$WS_LIGHTTPD" -eq 1 ]; then success_kv "Lighttpd" "detected"; fi
    if [ "$WS_NGINX" -eq 1 ]; then success_kv "Nginx" "detected"; fi
    if [ "$WS_APACHE" -eq 1 ]; then success_kv "Apache" "detected"; fi
    if [ "$WS_CADDY" -eq 1 ]; then warn "Caddy detected but not configured by this installer"; fi
    if [ "$WS_LIGHTTPD" -eq 0 ] && [ "$WS_NGINX" -eq 0 ] \
        && [ "$WS_APACHE" -eq 0 ]; then
        warn "No supported web server detected"
    fi
}

count_detected_supported() {
    _count=0
    [ "$WS_LIGHTTPD" -eq 1 ] && _count=$((_count + 1))
    [ "$WS_NGINX" -eq 1 ] && _count=$((_count + 1))
    [ "$WS_APACHE" -eq 1 ] && _count=$((_count + 1))
    printf '%s' "$_count"
}

detect_previous_webserver() {
    if [ -f "$LIGHTTPD_CONF_AVAILABLE" ] \
        || [ -f "/etc/lighttpd/conf.d/${LIGHTTPD_CONF_NAME:-95-glint-lite.conf}" ]; then
        printf 'lighttpd'
        return
    fi
    if [ -f "$NGINX_SNIPPET" ] || nginx_find_site_with_include >/dev/null 2>&1; then
        printf 'nginx'
        return
    fi
    if [ -f "$NGINX_LEGACY_CONF" ]; then
        printf 'nginx'
        return
    fi
    if [ -f "$APACHE_CONF_AVAILABLE" ] || [ -f "$APACHE_CONF_D" ] \
        || [ -f "$HTTPD_CONF" ]; then
        printf 'apache'
        return
    fi
    printf ''
}

first_detected_webserver() {
    if [ "$WS_LIGHTTPD" -eq 1 ]; then printf 'lighttpd'; return; fi
    if [ "$WS_NGINX" -eq 1 ]; then printf 'nginx'; return; fi
    if [ "$WS_APACHE" -eq 1 ]; then printf 'apache'; return; fi
    printf 'lighttpd'
}

choose_webserver() {
    _count=$(count_detected_supported)
    _prev=$(detect_previous_webserver)

    if [ -n "$CLI_WEBSERVER" ]; then
        SELECTED_WS=$CLI_WEBSERVER
        success_kv "Selected" "$(display_webserver_name "$SELECTED_WS")"
        return
    fi

    if [ "$_count" -eq 1 ]; then
        if [ "$WS_LIGHTTPD" -eq 1 ]; then SELECTED_WS="lighttpd"; fi
        if [ "$WS_NGINX" -eq 1 ]; then SELECTED_WS="nginx"; fi
        if [ "$WS_APACHE" -eq 1 ]; then SELECTED_WS="apache"; fi
        _name=$(display_webserver_name "$SELECTED_WS")
        success_kv "Selected" "$_name"
        return
    fi

    if [ "$_count" -gt 1 ]; then
        _default="lighttpd"
        if [ -n "$_prev" ]; then
            _default="$_prev"
        else
            _default=$(first_detected_webserver)
        fi
        if [ "$ASSUME_YES" -eq 1 ]; then
            SELECTED_WS=$_default
            success_kv "Selected" "$(display_webserver_name "$SELECTED_WS")"
            return
        fi
        info "Multiple supported web servers found"
        _n=1
        _opt_lighttpd=0
        _opt_nginx=0
        _opt_apache=0
        if [ "$WS_LIGHTTPD" -eq 1 ]; then
            printf '  %s. Lighttpd\n' "$_n"
            _opt_lighttpd=$_n
            _n=$((_n + 1))
        fi
        if [ "$WS_NGINX" -eq 1 ]; then
            printf '  %s. Nginx\n' "$_n"
            _opt_nginx=$_n
            _n=$((_n + 1))
        fi
        if [ "$WS_APACHE" -eq 1 ]; then
            printf '  %s. Apache\n' "$_n"
            _opt_apache=$_n
        fi
        printf 'Choose web server (default: %s): ' "$_default"
        read -r _choice || _choice=""
        _choice=$(printf '%s' "$_choice" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
        if [ -z "$_choice" ]; then
            SELECTED_WS="$_default"
            success_kv "Selected" "$(display_webserver_name "$SELECTED_WS")"
            return
        fi
        case "$_choice" in
            lighttpd|Lighttpd|LIGHTTPD)
                [ "$WS_LIGHTTPD" -eq 1 ] && SELECTED_WS="lighttpd"
                ;;
            nginx|Nginx|NGINX)
                [ "$WS_NGINX" -eq 1 ] && SELECTED_WS="nginx"
                ;;
            apache|Apache|APACHE|httpd)
                [ "$WS_APACHE" -eq 1 ] && SELECTED_WS="apache"
                ;;
            *)
                if [ "$_opt_lighttpd" -eq "$_choice" ] 2>/dev/null; then
                    SELECTED_WS="lighttpd"
                elif [ "$_opt_nginx" -eq "$_choice" ] 2>/dev/null; then
                    SELECTED_WS="nginx"
                elif [ "$_opt_apache" -eq "$_choice" ] 2>/dev/null; then
                    SELECTED_WS="apache"
                fi
                ;;
        esac
        if [ -z "$SELECTED_WS" ]; then
            SELECTED_WS="$_default"
        fi
        success_kv "Selected" "$(display_webserver_name "$SELECTED_WS")"
        return
    fi
    if [ "$_count" -eq 0 ]; then
        if [ "$ASSUME_YES" -eq 1 ]; then
            SELECTED_WS="lighttpd"
            success_kv "Selected" "$(display_webserver_name "$SELECTED_WS")"
            return
        fi
        section "Web Server Installation"
        info "No supported web server detected."
        info "1) Install Lighttpd (Recommended)"
        info "2) Install Nginx"
        info "3) Install Apache"
        info "4) Cancel"
        if [ "${PKG_MANAGER:-}" = "zypper" ] && pkg_is_suse 2>/dev/null \
            && [ "$(pkg_suse_major_version 2>/dev/null || printf '')" = "16" ]; then
            info "Note: Nginx needs fcgiwrap, which is not published for SUSE 16 yet."
            info "Prefer Lighttpd or Apache on this platform."
        fi
        printf 'Choice [1]: '
        read -r _choice || _choice=""
        _choice=$(printf '%s' "$_choice" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
        case "$_choice" in
            2|nginx) SELECTED_WS="nginx" ;;
            3|apache|httpd) SELECTED_WS="apache" ;;
            4|cancel)
                error "Installation cancelled."
                exit 0
                ;;
            ""|1|lighttpd) SELECTED_WS="lighttpd" ;;
            *) SELECTED_WS="lighttpd" ;;
        esac
        success_kv "Selected" "$(display_webserver_name "$SELECTED_WS")"
        return
    fi
}

backup_config_file() {
    _path=$1
    _backup=""

    if [ ! -f "$_path" ]; then
        return 0
    fi

    case "$_path" in
        /etc/nginx/sites-enabled/*|/etc/nginx/conf.d/*|/etc/nginx/snippets/*)
            _backup=$(nginx_backup_file_external "$_path") || _backup=""
            CONFIG_BACKUP="$_backup"
            ;;
        *)
            CONFIG_BACKUP="${_path}.glint-backup.$$"
            cp "$_path" "$CONFIG_BACKUP" 2>/dev/null || CONFIG_BACKUP=""
            ;;
    esac
}

rollback_config_file() {
    if [ -n "$CONFIG_BACKUP" ] && [ -f "$CONFIG_BACKUP" ] && [ -n "$CONFIG_PATH" ]; then
        cp "$CONFIG_BACKUP" "$CONFIG_PATH" 2>/dev/null || true
        log_msg "Configuration rolled back: $CONFIG_PATH (backup kept: $CONFIG_BACKUP)"
    fi
}

build_http_auth_block() {
    _htpasswd=""

    [ "${INSTALL_HTTP_AUTH:-0}" = "1" ] || return 0
    _htpasswd=$(auth_htpasswd_path)

    case "$SELECTED_WS" in
        lighttpd)
            cat <<EOF
    auth.backend = "htpasswd"
    auth.backend.htpasswd.userfile = "${_htpasswd}"
    auth.require = (
        "" => (
            "method"  => "basic",
            "realm"   => "Glint Lite",
            "require" => "valid-user"
        )
    )
EOF
            ;;
        nginx)
            # Leading newline: template places @@HTTP_AUTH_BLOCK@@ after a
            # semicolon on the same line (e.g. SCRIPT_FILENAME ...;@@HTTP_AUTH...).
            cat <<EOF

    auth_basic "Glint Lite";
    auth_basic_user_file ${_htpasswd};
EOF
            ;;
        apache)
            # Prefer @@APACHE_ACCESS_BLOCK@@ — do not append beside Require all granted.
            cat <<EOF

    AuthType Basic
    AuthName "Glint Lite"
    AuthBasicProvider file
    AuthUserFile ${_htpasswd}
    Require valid-user
EOF
            ;;
    esac
}

build_lan_only_block() {
    [ "${INSTALL_LAN_ONLY:-0}" = "1" ] || return 0

    case "$SELECTED_WS" in
        lighttpd)
            cat <<'EOF'
    $HTTP["remoteip"] !~ "(127\.|10\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[01])\.|::1|fe80:)" {
        url.access-deny = ( "" )
    }
EOF
            ;;
        nginx)
            cat <<'EOF'

    allow 127.0.0.1;
    allow ::1;
    allow 10.0.0.0/8;
    allow 192.168.0.0/16;
    allow 172.16.0.0/12;
    deny all;
EOF
            ;;
        apache)
            # Prefer @@APACHE_ACCESS_BLOCK@@ — do not append beside Require all granted.
            cat <<'EOF'
    Require ip 127.0.0.1 ::1 10.0.0.0/8 192.168.0.0/16 172.16.0.0/12
EOF
            ;;
    esac
}

# Apache 2.4 ORs bare Require directives. Emitting both
# "Require all granted" and "Require valid-user" makes auth optional.
# Emit exactly one coherent access block for protected Directory sections.
build_apache_access_block() {
    _auth="${INSTALL_HTTP_AUTH:-0}"
    _lan="${INSTALL_LAN_ONLY:-0}"
    _htpasswd=""

    if [ "$_auth" = "1" ]; then
        _htpasswd=$(auth_htpasswd_path)
    fi

    if [ "$_auth" = "1" ] && [ "$_lan" = "1" ]; then
        cat <<EOF
    AuthType Basic
    AuthName "Glint Lite"
    AuthBasicProvider file
    AuthUserFile ${_htpasswd}
    <RequireAll>
        Require valid-user
        Require ip 127.0.0.1 ::1 10.0.0.0/8 192.168.0.0/16 172.16.0.0/12
    </RequireAll>
EOF
        return 0
    fi
    if [ "$_auth" = "1" ]; then
        cat <<EOF
    AuthType Basic
    AuthName "Glint Lite"
    AuthBasicProvider file
    AuthUserFile ${_htpasswd}
    Require valid-user
EOF
        return 0
    fi
    if [ "$_lan" = "1" ]; then
        cat <<'EOF'
    Require ip 127.0.0.1 ::1 10.0.0.0/8 192.168.0.0/16 172.16.0.0/12
EOF
        return 0
    fi
    cat <<'EOF'
    Require all granted
EOF
}

render_template() {
    _template=$1
    _output=$2
    _auth_block=""
    _lan_block=""

    if [ ! -f "$_template" ]; then
        error "Configuration template not found: $_template"
        log_msg "Template missing: $_template"
        return 1
    fi

    _auth_block=$(build_http_auth_block 2>/dev/null || true)
    _lan_block=$(build_lan_only_block 2>/dev/null || true)
    _apache_access=$(build_apache_access_block 2>/dev/null || true)
    _apache_api=$(build_apache_api_rewrite_rules 2>/dev/null || true)
    _lighttpd_api=$(build_lighttpd_api_rewrite_rules 2>/dev/null || true)
    _nginx_api=$(build_nginx_api_locations 2>/dev/null || true)

    # Nested placeholders inside composed blocks (nginx API locations, etc.)
    # must be expanded before embedding — awk only substitutes once per line.
    # Use ENVIRON (not -v): auth/lan blocks are multi-line.
    _nginx_api=$(
        printf '%s\n' "$_nginx_api" | \
        RENDER_AUTH_BLOCK="$_auth_block" \
        RENDER_LAN_BLOCK="$_lan_block" \
        awk '
        {
            line = $0
            gsub("@@" "HTTP_AUTH_BLOCK" "@@", ENVIRON["RENDER_AUTH_BLOCK"], line)
            gsub("@@" "LAN_ONLY_BLOCK" "@@", ENVIRON["RENDER_LAN_BLOCK"], line)
            print line
        }'
    )

    RENDER_INSTALL_DIR="$INSTALL_DIR" \
    RENDER_WEB_USER="$WEB_USER" \
    RENDER_AUTH_BLOCK="$_auth_block" \
    RENDER_LAN_BLOCK="$_lan_block" \
    RENDER_APACHE_ACCESS="$_apache_access" \
    RENDER_APACHE_CGI_ROOT="${APACHE_CGI_ROOT:-}" \
    RENDER_APACHE_API_RULES="$_apache_api" \
    RENDER_LIGHTTPD_API_RULES="$_lighttpd_api" \
    RENDER_NGINX_API_LOCATIONS="$_nginx_api" \
    awk '
    {
        line = $0
        gsub("@@" "INSTALL_DIR" "@@", ENVIRON["RENDER_INSTALL_DIR"], line)
        gsub("@@" "WEB_USER" "@@", ENVIRON["RENDER_WEB_USER"], line)
        gsub("@@" "HTTP_AUTH_BLOCK" "@@", ENVIRON["RENDER_AUTH_BLOCK"], line)
        gsub("@@" "LAN_ONLY_BLOCK" "@@", ENVIRON["RENDER_LAN_BLOCK"], line)
        gsub("@@" "APACHE_ACCESS_BLOCK" "@@", ENVIRON["RENDER_APACHE_ACCESS"], line)
        gsub("@@" "APACHE_CGI_ROOT" "@@", ENVIRON["RENDER_APACHE_CGI_ROOT"], line)
        gsub("@@" "GLINT_APACHE_API_REWRITE_RULES" "@@", ENVIRON["RENDER_APACHE_API_RULES"], line)
        gsub("@@" "GLINT_LIGHTTPD_API_REWRITE_RULES" "@@", ENVIRON["RENDER_LIGHTTPD_API_RULES"], line)
        gsub("@@" "GLINT_NGINX_API_LOCATIONS" "@@", ENVIRON["RENDER_NGINX_API_LOCATIONS"], line)
        print line
    }
    ' "$_template" > "$_output" || return 1

    return 0
}

ws_conf_enable_symlink() {
    _available=$1
    _enabled_dir=$2
    _base=""
    _enabled=""

    if [ ! -f "$_available" ]; then
        error "Configuration file missing: $_available"
        return 1
    fi

    _base=$(basename "$_available")
    _enabled="${_enabled_dir}/${_base}"

    if ! mkdir -p "$_enabled_dir" 2>/dev/null; then
        error "Unable to create $_enabled_dir"
        return 1
    fi

    if [ -e "$_enabled" ] && [ ! -L "$_enabled" ]; then
        error "${_enabled} exists and is not a symlink"
        return 1
    fi

    if ! ln -sf "../conf-available/${_base}" "$_enabled" 2>/dev/null; then
        error "Unable to create symlink: $_enabled"
        return 1
    fi

    return 0
}

ws_conf_verify_symlink() {
    _available=$1
    _enabled_dir=$2
    _available_dir=$3
    _base=""
    _enabled=""
    _target=""

    _base=$(basename "$_available")
    _enabled="${_enabled_dir}/${_base}"

    if [ ! -f "$_available" ]; then
        error "Configuration destination missing: $_available"
        return 1
    fi
    if [ ! -L "$_enabled" ]; then
        error "Configuration symlink missing: $_enabled"
        return 1
    fi

    _target=$(readlink "$_enabled" 2>/dev/null)
    case "$_target" in
        "../conf-available/${_base}"|"${_available_dir}/${_base}")
            ;;
        *)
            error "Unexpected symlink target for ${_enabled}: ${_target:-<empty>}"
            return 1
            ;;
    esac

    if [ ! -f "$_enabled" ]; then
        error "Symlink does not resolve to a file: $_enabled"
        return 1
    fi

    return 0
}

rollback_install_config() {
    _dest=$1
    _primary=${2:-1}
    _base=""

    _base=$(basename "$_dest")

    if [ "$_primary" -eq 1 ]; then
        rollback_config_file
        if [ "${CONFIG_WAS_NEW:-0}" -eq 1 ]; then
            rm -f "$_dest" 2>/dev/null || true
        fi
        case "$SELECTED_WS" in
            lighttpd)
                if [ "${CONFIG_WAS_NEW:-0}" -eq 1 ]; then
                    rm -f "/etc/lighttpd/conf-enabled/${_base}" 2>/dev/null || true
                fi
                ;;
            apache)
                if apache_uses_debian_layout && [ "${CONFIG_WAS_NEW:-0}" -eq 1 ]; then
                    rm -f "/etc/apache2/conf-enabled/${_base}" 2>/dev/null || true
                fi
                ;;
        esac
        return 0
    fi

    if [ -n "$CGI_CONFIG_BACKUP" ] && [ -f "$CGI_CONFIG_BACKUP" ]; then
        cp "$CGI_CONFIG_BACKUP" "$_dest" 2>/dev/null || true
        log_msg "CGI configuration rolled back: $_dest (backup kept: $CGI_CONFIG_BACKUP)"
    elif [ "${CGI_CONFIG_WAS_NEW:-0}" -eq 1 ]; then
        rm -f "$_dest" 2>/dev/null || true
    fi
    if [ "${CGI_CONFIG_WAS_NEW:-0}" -eq 1 ]; then
        rm -f "/etc/lighttpd/conf-enabled/${_base}" 2>/dev/null || true
    fi
}

# Prefer copy into place over mv so SELinux gets the destination directory
# default context (mv preserves the temp-file label and breaks confined nginx).
install_config() {
    _dest=$1
    _tmp=$2
    _primary=${3:-1}

    mkdir -p "$(dirname "$_dest")"

    if [ -f "$_dest" ] && cmp -s "$_tmp" "$_dest" 2>/dev/null; then
        rm -f "$_tmp" 2>/dev/null || true
        log_msg "Configuration up to date: $_dest"
    else
        if [ -f "$_dest" ]; then
            if [ "$_primary" -eq 1 ]; then
                backup_config_file "$_dest"
                CONFIG_WAS_NEW=0
            else
                CGI_CONFIG_BACKUP="${_dest}.glint-backup.$$"
                cp "$_dest" "$CGI_CONFIG_BACKUP" 2>/dev/null || CGI_CONFIG_BACKUP=""
                CGI_CONFIG_WAS_NEW=0
            fi
        else
            if [ "$_primary" -eq 1 ]; then
                CONFIG_BACKUP=""
                CONFIG_WAS_NEW=1
            else
                CGI_CONFIG_BACKUP=""
                CGI_CONFIG_WAS_NEW=1
            fi
        fi
        case "$_dest" in
            /etc/nginx/*|/etc/lighttpd/*|/etc/httpd/*|/etc/apache2/*)
                # install(1) creates a new inode under the dest dir (correct label).
                if command -v install >/dev/null 2>&1; then
                    install -m 644 "$_tmp" "$_dest" || {
                        rm -f "$_tmp" 2>/dev/null || true
                        error "Unable to install configuration: $_dest"
                        return 1
                    }
                    rm -f "$_tmp" 2>/dev/null || true
                else
                    cp "$_tmp" "$_dest" || {
                        rm -f "$_tmp" 2>/dev/null || true
                        error "Unable to install configuration: $_dest"
                        return 1
                    }
                    rm -f "$_tmp" 2>/dev/null || true
                    chmod 644 "$_dest" 2>/dev/null || true
                fi
                ;;
            *)
                mv "$_tmp" "$_dest"
                ;;
        esac
        log_msg "Configuration updated: $_dest"
    fi

    if [ ! -f "$_dest" ]; then
        error "Configuration file not written: $_dest"
        return 1
    fi
    if [ ! -r "$_dest" ]; then
        error "Configuration file not readable: $_dest"
        return 1
    fi

    if [ "$_primary" -eq 1 ]; then
        CONFIG_PATH="$_dest"
    fi

    return 0
}

_audit_print() {
    _label=$1
    _ok=$2

    case "$_label" in
        "Template rendered") GLINT_CFG_RENDERED="$_ok" ;;
        "Configuration copied") GLINT_CFG_INSTALLED="$_ok" ;;
        "Syntax validation") GLINT_CFG_SYNTAX="$_ok" ;;
        "Reload successful") GLINT_CFG_RELOAD="$_ok" ;;
        "Effective configuration contains Glint routes") GLINT_CFG_EFFECTIVE="$_ok" ;;
    esac

    if [ "$_ok" -eq 0 ]; then
        [ "${GLINT_DEFER_AUDIT_OUTPUT:-0}" -eq 0 ] && print_verify "$_label" 0
    else
        [ "${GLINT_DEFER_AUDIT_OUTPUT:-0}" -eq 0 ] && print_verify "$_label" 1
        GLINT_AUDIT_FAIL=1
    fi
}

_audit_lighttpd_enabled() {
    _dest=$1
    _base=""
    _enabled=""
    _conf_d=""

    lighttpd_ensure_conf_layout || true

    _base=$(basename "$_dest")
    _enabled="/etc/lighttpd/conf-enabled/${_base}"
    _conf_d="/etc/lighttpd/conf.d/${_base}"

    if ! lighttpd_enable_conf_symlink "$_dest"; then
        if [ -f "$_dest" ] && grep -Fq "$(basename "$_dest")" /etc/lighttpd/lighttpd.conf 2>/dev/null; then
            _audit_print "Configuration enabled" 0
            _audit_print "Symlink verified" 0
            return 0
        fi
        _audit_print "Configuration enabled" 1
        _audit_print "Symlink verified" 1
        return 1
    fi

    # SUSE/RPM: conf-enabled/*.conf is disabled; activation is conf.d + modules.conf.
    if lighttpd_needs_suse_module_setup 2>/dev/null; then
        if [ -e "$_conf_d" ] || [ -L "$_conf_d" ]; then
            _audit_print "Configuration enabled" 0
            _audit_print "Symlink verified" 0
            return 0
        fi
        if [ -f "$_dest" ] && grep -Eq "include[[:space:]].*${_base}" \
            /etc/lighttpd/modules.conf 2>/dev/null; then
            _audit_print "Configuration enabled" 0
            _audit_print "Symlink verified" 0
            return 0
        fi
        _audit_print "Configuration enabled" 1
        _audit_print "Symlink verified" 1
        return 1
    fi

    if [ ! -e "$_enabled" ]; then
        _audit_print "Configuration enabled" 1
        _audit_print "Symlink verified" 1
        return 1
    fi
    _audit_print "Configuration enabled" 0

    if lighttpd_verify_conf_symlink "$_dest"; then
        _audit_print "Symlink verified" 0
        return 0
    fi
    _audit_print "Symlink verified" 1
    return 1
}

_audit_apache_enabled() {
    _dest=$1

    if ! apache_uses_debian_layout; then
        if [ -f "$_dest" ]; then
            _audit_print "Configuration enabled" 0
            _audit_print "Symlink verified" 0
            return 0
        fi
        _audit_print "Configuration enabled" 1
        _audit_print "Symlink verified" 1
        return 1
    fi

    if ! apache_enable_conf_symlink "$_dest"; then
        _audit_print "Configuration enabled" 1
        _audit_print "Symlink verified" 1
        return 1
    fi
    _audit_print "Configuration enabled" 0
    if apache_verify_conf_symlink "$_dest"; then
        _audit_print "Symlink verified" 0
        return 0
    fi
    _audit_print "Symlink verified" 1
    return 1
}

_audit_effective_config() {
    _profile=$1
    _label="Effective configuration contains Glint routes"

    case "$SELECTED_WS" in
        lighttpd)
            case "$_profile" in
                glint-cgi)
                    if lighttpd_validate_cgi_loaded; then
                        _audit_print "$_label" 0
                        return 0
                    fi
                    ;;
                *)
                    if lighttpd_validate_app_loaded; then
                        _audit_print "$_label" 0
                        return 0
                    fi
                    ;;
            esac
            _audit_print "$_label" 1
            return 1
            ;;
        nginx)
            if nginx_validate_app_loaded; then
                _audit_print "$_label" 0
                return 0
            fi
            _audit_print "$_label" 1
            return 1
            ;;
        apache)
            if apache_validate_app_loaded; then
                _audit_print "$_label" 0
                return 0
            fi
            _audit_print "$_label" 1
            return 1
            ;;
        *)
            _audit_print "$_label" 1
            return 1
            ;;
    esac
}

audit_config() {
    _dest=$1
    _profile=${2:-glint-app}
    _readable=0

    if [ "${GLINT_CONFIG_AUDIT_SECTION:-0}" -eq 0 ]; then
        GLINT_AUDIT_FAIL=0
        section "Configuration Audit"
        GLINT_CONFIG_AUDIT_SECTION=1
    fi

    if [ "${GLINT_TEMPLATE_RENDERED:-0}" -eq 1 ]; then
        _audit_print "Template rendered" 0
    else
        _audit_print "Template rendered" 1
    fi

    if [ -f "$_dest" ] && [ -r "$_dest" ]; then
        _audit_print "Configuration copied" 0
        _readable=1
    elif [ -f "$_dest" ]; then
        _audit_print "Configuration copied" 1
        error "Configuration file not readable: $_dest"
        GLINT_AUDIT_FAIL=1
    else
        _audit_print "Configuration copied" 1
    fi

    if [ "$_readable" -eq 1 ]; then
        case "$SELECTED_WS" in
            lighttpd) _audit_lighttpd_enabled "$_dest" ;;
            nginx) _audit_nginx_enabled ;;
            apache) _audit_apache_enabled "$_dest" ;;
            *)
                _audit_print "Configuration enabled" 1
                _audit_print "Symlink verified" 1
                ;;
        esac
    else
        _audit_print "Configuration enabled" 1
        _audit_print "Symlink verified" 1
    fi

    if [ "${GLINT_AUDIT_FAIL:-0}" -ne 0 ]; then
        return 1
    fi
    return 0
}

audit_config_post_reload() {
    _profile=${1:-glint-app}

    if [ "${GLINT_CONFIG_AUDIT_SECTION:-0}" -eq 0 ]; then
        GLINT_AUDIT_FAIL=0
        section "Configuration Audit"
        GLINT_CONFIG_AUDIT_SECTION=1
    fi

    if [ "${GLINT_RELOAD_OK:-0}" -eq 1 ]; then
        _audit_print "Reload successful" 0
    else
        _audit_print "Reload successful" 1
        return 1
    fi

    if _audit_effective_config "$_profile"; then
        return 0
    fi
    return 1
}

ws_validator_command() {
    case "$SELECTED_WS" in
        lighttpd)
            printf 'lighttpd -tt -f /etc/lighttpd/lighttpd.conf'
            ;;
        nginx)
            printf 'nginx -t'
            ;;
        apache)
            if command -v apache_ctl_command_name >/dev/null 2>&1; then
                printf '%s configtest' "$(apache_ctl_command_name)"
            elif command -v apache2ctl >/dev/null 2>&1; then
                printf 'apache2ctl configtest'
            else
                printf 'apachectl configtest'
            fi
            ;;
        *)
            printf 'unknown'
            ;;
    esac
}

ws_extract_validate_diagnostics() {
    _output=$1

    GLINT_VALIDATE_WARNINGS=$(printf '%s\n' "$_output" \
        | grep -Ei 'WARNING|\(ignored\)|\[warn\]' || true)
    GLINT_VALIDATE_FIRST_ERROR=$(printf '%s\n' "$_output" | awk '
        /syntax error|parse error|fatal|configuration failed|test failed/i {
            print
            exit
        }
        /ERROR/ && !/WARNING|\(ignored\)/i {
            print
            exit
        }
        /\[emerg\]|\[alert\]/i {
            print
            exit
        }
        /\[error\]/ && !/\[warn\]/i {
            print
            exit
        }
        /^AH[0-9]+:/i {
            print
            exit
        }
    ')
}

print_config_validation_output() {
    _output="${GLINT_VALIDATE_OUTPUT:-}"
    _first="${GLINT_VALIDATE_FIRST_ERROR:-}"

    [ -n "$_output" ] || return
    info "Output:"
    if [ -n "$_first" ]; then
        printf '%s\n' "$_output" | awk -v first="$_first" '
            BEGIN { done = 0 }
            {
                if (!done && first != "" && $0 == first) {
                    printf "    >> %s\n", $0
                    done = 1
                    next
                }
                printf "    %s\n", $0
            }
        '
    else
        printf '%s\n' "$_output" | sed 's/^/    /'
    fi
}

print_config_validation_failure() {
    _ws_name=""
    _warnings="${GLINT_VALIDATE_WARNINGS:-}"

    _ws_name=$(display_webserver_name "$SELECTED_WS")
    error "${_ws_name} configuration validation failed"
    info "Command:"
    if [ -n "${GLINT_VALIDATE_COMMAND:-}" ]; then
        printf '    %s\n' "$GLINT_VALIDATE_COMMAND"
    else
        printf '    %s\n' "$(ws_validator_command)"
    fi
    if [ -n "$_warnings" ]; then
        warn "Warnings:"
        printf '%s\n' "$_warnings" | sed 's/^/    /'
    fi
    print_config_validation_output
    log_msg "${_ws_name} configuration validation failed"
    log_msg "Command: ${GLINT_VALIDATE_COMMAND:-$(ws_validator_command)}"
    if [ -n "${GLINT_VALIDATE_FIRST_ERROR:-}" ]; then
        log_msg "First error: ${GLINT_VALIDATE_FIRST_ERROR}"
    fi
    if [ -n "${GLINT_VALIDATE_OUTPUT:-}" ]; then
        log_msg "Validator output:"
        printf '%s\n' "$GLINT_VALIDATE_OUTPUT" | sed 's/^/  /' >> "$LOG_FILE" 2>/dev/null || true
    fi
}

print_config_rollback_notice() {
    error "Configuration has NOT been installed."
    log_msg "Configuration has NOT been installed"
    if [ "${CONFIG_WAS_NEW:-0}" -eq 0 ]; then
        info "Original configuration restored."
        log_msg "Original configuration restored"
    fi
}

validate_config() {
    _profile=${1:-glint-app}

    if validate_config_syntax "$_profile"; then
        _audit_print "Syntax validation" 0
        GLINT_LIGHTTPD_WARN_PENDING=0
        if [ "$SELECTED_WS" = "lighttpd" ] \
            && [ -n "$GLINT_LIGHTTPD_VALIDATE_WARNINGS" ] \
            && [ "${INSTALL_HTTP_AUTH:-0}" = "1" ]; then
            GLINT_LIGHTTPD_WARN_PENDING=1
        fi
        return 0
    fi

    _audit_print "Syntax validation" 1
    if [ "$SELECTED_WS" = "lighttpd" ] \
        && lighttpd_should_suppress_authn_file_warning; then
        lighttpd_strip_authn_file_warnings
        GLINT_VALIDATE_WARNINGS=""
    fi
    print_config_validation_failure
    return 1
}

validate_config_syntax() {
    _profile=${1:-glint-app}
    _rc=0

    GLINT_VALIDATE_COMMAND=$(ws_validator_command)
    GLINT_VALIDATE_OUTPUT=""
    GLINT_VALIDATE_WARNINGS=""
    GLINT_VALIDATE_FIRST_ERROR=""

    case "$SELECTED_WS" in
        lighttpd)
            if ! lighttpd_validate_config_syntax; then
                return 1
            fi
            return 0
            ;;
        nginx)
            if ! nginx_run_config_test; then
                _rc=1
            fi
            ws_extract_validate_diagnostics "$GLINT_VALIDATE_OUTPUT"
            [ "$_rc" -eq 0 ] && return 0
            return 1
            ;;
        apache)
            if command -v apache_ctl >/dev/null 2>&1; then
                GLINT_VALIDATE_OUTPUT=$(apache_ctl configtest 2>&1) || _rc=$?
            else
                return 1
            fi
            ws_extract_validate_diagnostics "$GLINT_VALIDATE_OUTPUT"
            [ "${_rc:-0}" -eq 0 ] && return 0
            return 1
            ;;
        *)
            return 1
            ;;
    esac
}

finalize_webserver_config_install() {
    _dest=$1
    _profile=$2
    _primary=$3

    if ! audit_config "$_dest" "$_profile"; then
        rollback_install_config "$_dest" "$_primary"
        return 1
    fi
    if ! validate_config "$_profile"; then
        rollback_install_config "$_dest" "$_primary"
        print_config_rollback_notice
        return 1
    fi
    return 0
}

install_webserver_config() {
    _dest=$1
    _template=$2
    _profile=${3:-glint-app}
    _primary=1
    _tmp=""

    if [ "$_profile" != "glint-app" ]; then
        _primary=0
    fi

    _tmp="${_dest}.render.$$"
    GLINT_TEMPLATE_RENDERED=0

    if ! mkdir -p "$(dirname "$_dest")" 2>/dev/null; then
        error "Unable to create configuration directory: $(dirname "$_dest")"
        return 1
    fi

    if ! render_template "$_template" "$_tmp"; then
        rm -f "$_tmp" 2>/dev/null || true
        return 1
    fi
    GLINT_TEMPLATE_RENDERED=1

    if ! sanitize_rendered_web_config "$_tmp"; then
        error "Rendered web configuration failed auth/access sanitization"
        rm -f "$_tmp" 2>/dev/null || true
        return 1
    fi

    if ! install_config "$_dest" "$_tmp" "$_primary"; then
        rm -f "$_tmp" 2>/dev/null || true
        return 1
    fi

    finalize_webserver_config_install "$_dest" "$_profile" "$_primary"
}

# Apache 2.4 ORs bare Require lines. Old templates appended Auth* beside
# "Require all granted", which silently disables authentication.
# Within each <Directory> that has AuthType / Require valid-user / LAN Require ip,
# drop "Require all granted". Leave open parent Directory blocks (SUSE) alone.
sanitize_rendered_web_config() {
    _file=$1
    _fixed=""
    _changed=0

    [ -f "$_file" ] || return 1
    [ "$SELECTED_WS" = "apache" ] || return 0

    if [ "${INSTALL_HTTP_AUTH:-0}" != "1" ] && [ "${INSTALL_LAN_ONLY:-0}" != "1" ]; then
        return 0
    fi

    if ! grep -q 'Require all granted' "$_file" 2>/dev/null; then
        return 0
    fi

    _fixed="${_file}.sanitize.$$"
    # Two-pass friendly POSIX awk: mark protected Directory blocks, then strip.
    awk '
        BEGIN { block = 0; n = 0 }
        function emit_block(    i, prot, line) {
            prot = 0
            for (i = 1; i <= n; i++) {
                if (lines[i] ~ /AuthType[ \t]+Basic/ \
                    || lines[i] ~ /Require[ \t]+valid-user/ \
                    || lines[i] ~ /Require[ \t]+ip[ \t]/) {
                    prot = 1
                    break
                }
            }
            for (i = 1; i <= n; i++) {
                line = lines[i]
                if (prot && line ~ /^[ \t]*Require all granted[ \t]*$/) {
                    continue
                }
                print line
            }
            n = 0
        }
        /^[ \t]*<Directory[ \t]/ {
            if (block) emit_block()
            block = 1
            n = 0
            lines[++n] = $0
            next
        }
        block {
            lines[++n] = $0
            if ($0 ~ /^[ \t]*<\/Directory>/) {
                emit_block()
                block = 0
            }
            next
        }
        { print }
        END { if (block) emit_block() }
    ' "$_file" > "$_fixed" || {
        rm -f "$_fixed" 2>/dev/null || true
        return 1
    }

    if ! cmp -s "$_file" "$_fixed" 2>/dev/null; then
        _changed=1
    fi
    mv "$_fixed" "$_file" || return 1

    # Fail if any Directory still pairs all-granted with auth (bypass).
    if awk '
        BEGIN { in_dir = 0; grant = 0; auth = 0; bad = 0 }
        /^[ \t]*<Directory[ \t]/ { in_dir = 1; grant = 0; auth = 0; next }
        in_dir && /^[ \t]*Require all granted[ \t]*$/ { grant = 1 }
        in_dir && (/AuthType[ \t]+Basic/ || /Require[ \t]+valid-user/) { auth = 1 }
        in_dir && /^[ \t]*<\/Directory>/ {
            if (grant && auth) bad = 1
            in_dir = 0
        }
        END { exit (bad ? 0 : 1) }
    ' "$_file"; then
        error "Apache auth bypass: Require all granted still present with AuthType/Require valid-user"
        error "Update installer/templates/apache/*.conf.in to use @@APACHE_ACCESS_BLOCK@@"
        return 1
    fi

    if [ "${INSTALL_HTTP_AUTH:-0}" = "1" ] \
        && ! grep -q 'Require valid-user' "$_file" 2>/dev/null; then
        error "Apache auth enabled but Require valid-user missing from rendered config"
        return 1
    fi

    if [ "$_changed" -eq 1 ]; then
        if type log_msg >/dev/null 2>&1; then
            log_msg "Sanitized Apache access: removed Require all granted from auth/LAN Directory blocks"
        fi
    fi
    return 0
}

configure_selected_server() {
    load_install_config
    if ! setup_http_auth; then
        return 1
    fi
    if [ "${INSTALL_HTTP_AUTH:-0}" = "1" ] \
        && [ ! -f "$(auth_htpasswd_path)" ]; then
        error "HTTP auth enabled but AuthUserFile missing: $(auth_htpasswd_path)"
        return 1
    fi
    case "$SELECTED_WS" in
        lighttpd) configure_lighttpd ;;
        nginx) configure_nginx ;;
        apache) configure_apache ;;
        *)
            error "Unsupported web server: $SELECTED_WS"
            return 1
            ;;
    esac
}

restart_service() {
    platform_service_restart "$1"
}

reload_service() {
    platform_service_reload "$1"
}

stop_service() {
    platform_service_stop "$1"
}

service_is_active() {
    platform_service_is_active "$1"
}

start_service() {
    platform_service_start "$1"
}

report_webserver_start_failure() {
    _svc=$1
    _ws_name=""
    _lines=""
    _status_out=""

    _ws_name=$(display_webserver_name "$SELECTED_WS")
    info "${_ws_name} start diagnostics:"
    info "$(platform_service_status_hint "$_svc"):"
    _status_out=$(platform_service_status "$_svc" 2>&1 || true)
    if [ -n "$_status_out" ]; then
        printf '%s\n' "$_status_out" | sed 's/^/    /'
        if [ -n "${LOG_FILE:-}" ]; then
            {
                printf '\n--- service status %s ---\n' "$_svc"
                printf '%s\n' "$_status_out"
            } >> "$LOG_FILE" 2>/dev/null || true
        fi
    fi
    if [ "$(platform_service_init)" = "systemd" ] \
        && command -v journalctl >/dev/null 2>&1; then
        info "journalctl -u ${_svc} (recent):"
        journalctl -u "$_svc" -n 40 --no-pager 2>&1 \
            | sed 's/^/    /' || true
        if [ -n "${LOG_FILE:-}" ]; then
            {
                printf '\n--- journalctl -u %s -n 40 ---\n' "$_svc"
                journalctl -u "$_svc" -n 40 --no-pager 2>&1 || true
            } >> "$LOG_FILE" 2>/dev/null || true
        fi
    fi
    if [ "$SELECTED_WS" = "lighttpd" ] && command -v lighttpd >/dev/null 2>&1; then
        info "lighttpd -tt:"
        lighttpd -tt -f /etc/lighttpd/lighttpd.conf 2>&1 \
            | sed 's/^/    /' || true
    fi
    if command -v ss >/dev/null 2>&1; then
        _lines=$(ss -lntp 2>/dev/null | grep -E ':80[[:space:]]' || true)
        if [ -n "$_lines" ]; then
            info "Listeners on port 80:"
            printf '%s\n' "$_lines" | sed 's/^/    /'
        fi
    fi
}

reload_webserver() {
    _svc=""
    _ws_name=""

    GLINT_RELOAD_OK=0
    _svc=$(webserver_service_name)
    _ws_name=$(display_webserver_name "$SELECTED_WS")
    [ -n "$_svc" ] || return 1

    case "$SELECTED_WS" in
        nginx)
            # Start/refresh fcgiwrap first. platform_service_* must not clobber
            # caller _svc (uses _ps_unit); still re-resolve after for safety.
            enable_fcgiwrap || true
            _svc=$(webserver_service_name)
            # Fresh package installs inherit sockets; reload alone can leave workers
            # on pre-Glint config (HTTP 404 for /glint/). Force full restart.
            info "Restarting $_ws_name (applying configuration)"
            log_msg "Nginx: forcing restart instead of reload"
            platform_service_reset_failed nginx
            if restart_webserver; then
                success "$_ws_name restarted"
                log_msg "nginx restart succeeded"
                GLINT_RELOAD_OK=1
                return 0
            fi
            error "$_ws_name restart failed"
            log_msg "nginx restart failed"
            report_webserver_start_failure "$_svc"
            return 1
            ;;
        lighttpd)
            # EPEL USR1 reload is unreliable after module/pid/auth changes.
            # Prefer a full restart so the daemon re-binds :80 cleanly.
            info "Restarting $_ws_name (applying configuration)"
            log_msg "Lighttpd: forcing restart instead of reload"
            platform_service_reset_failed lighttpd
            if restart_webserver; then
                success "$_ws_name restarted"
                log_msg "$_svc restart succeeded (lighttpd)"
                GLINT_RELOAD_OK=1
                return 0
            fi
            error "$_ws_name restart failed"
            log_msg "$_svc restart failed (lighttpd)"
            report_webserver_start_failure "$_svc"
            return 1
            ;;
        apache)
            _apache_reload_strategy=reload
            if type apache_backend_reload_strategy >/dev/null 2>&1; then
                _apache_reload_strategy=$(apache_backend_reload_strategy)
            fi
            if [ "$_apache_reload_strategy" = "restart" ]; then
                info "Restarting $_ws_name (backend requires restart)"
                log_msg "Apache: forcing restart (strategy=restart)"
                if restart_webserver; then
                    success "$_ws_name restarted"
                    log_msg "$_svc restart succeeded"
                    APACHE_MODULES_CHANGED=0
                    GLINT_RELOAD_OK=1
                    return 0
                fi
                error "$_ws_name restart failed"
                log_msg "$_svc restart failed"
                report_webserver_start_failure "$_svc"
                return 1
            fi
            ;;
    esac

    if service_is_active "$_svc"; then
        info "Reloading $_ws_name configuration"
        log_msg "Attempting reload: $_svc"
        if reload_service "$_svc"; then
            success "$_ws_name reloaded"
            log_msg "$_svc reload succeeded"
            wait_for_service_active "$_svc"
            GLINT_RELOAD_OK=1
            return 0
        fi
        warn "Reload failed; restarting $_ws_name"
        log_msg "$_svc reload failed; attempting restart"
        if restart_webserver; then
            success "$_ws_name restarted"
            log_msg "$_svc restart succeeded after reload failure"
            GLINT_RELOAD_OK=1
            return 0
        fi
        error "$_ws_name restart failed"
        log_msg "$_svc restart failed"
        report_webserver_start_failure "$_svc"
        return 1
    fi

    info "Starting $_ws_name"
    log_msg "Starting $_svc"
    if start_webserver; then
        success "$_ws_name started"
        log_msg "$_svc start succeeded"
        GLINT_RELOAD_OK=1
        return 0
    fi
    error "$_ws_name start failed"
    log_msg "$_svc start failed"
    report_webserver_start_failure "$_svc"
    return 1
}

enable_fcgiwrap() {
    _user="${WEB_USER:-nginx}"
    _unit=""
    _sock=""
    _i=0

    command -v fcgiwrap >/dev/null 2>&1 || return 0

    # SELinux: label socket dir + allow nginx→fcgiwrap connectto before start.
    if type nginx_prepare_fcgiwrap_selinux >/dev/null 2>&1; then
        nginx_prepare_fcgiwrap_selinux || true
    fi

    case "$(platform_service_init)" in
        systemd)
            # EPEL: template units fcgiwrap@<user>.socket (not fcgiwrap.socket).
            if [ -f /usr/lib/systemd/system/fcgiwrap@.socket ] \
                || [ -f /lib/systemd/system/fcgiwrap@.socket ]; then
                _unit="fcgiwrap@${_user}.socket"
                platform_service_enable "$_unit" || true
                # restart recreates the socket with current fcontext labels
                if platform_service_restart "$_unit" \
                    || platform_service_start "$_unit"; then
                    log_msg "Enabled ${_unit}"
                else
                    log_msg "Failed to start ${_unit}"
                    warn "fcgiwrap socket unit failed to start: ${_unit}"
                    return 1
                fi
            else
                platform_service_enable fcgiwrap || true
                platform_service_start fcgiwrap || true
                platform_service_enable fcgiwrap.socket || true
                platform_service_start fcgiwrap.socket || true
                _unit="fcgiwrap.socket"
            fi
            ;;
        openrc)
            platform_service_enable fcgiwrap || true
            platform_service_start fcgiwrap || true
            ;;
    esac

    # Wait for the unix socket nginx will fastcgi_pass to.
    if type detect_fcgiwrap_socket >/dev/null 2>&1; then
        _sock=$(detect_fcgiwrap_socket)
    else
        _sock="/run/fcgiwrap/fcgiwrap-${_user}.sock"
    fi
    _i=0
    while [ "$_i" -lt 20 ]; do
        if [ -S "$_sock" ]; then
            break
        fi
        if type detect_fcgiwrap_socket >/dev/null 2>&1; then
            _sock=$(detect_fcgiwrap_socket)
        fi
        if [ -S "$_sock" ]; then
            break
        fi
        poll_sleep
        _i=$((_i + 1))
    done

    if [ ! -S "$_sock" ]; then
        error "fcgiwrap socket not available (expected ${_sock})"
        info "Check: $(platform_service_status_hint "${_unit:-fcgiwrap}")"
        info "Nginx CGI will return HTTP 502 until fcgiwrap is listening"
        return 1
    fi

    if type security_restore_context >/dev/null 2>&1; then
        security_restore_context "$_sock" "$(dirname "$_sock")"
    fi

    log_msg "fcgiwrap socket ready: ${_sock}"
    return 0
}

webserver_service_name() {
    case "$SELECTED_WS" in
        lighttpd) printf 'lighttpd' ;;
        nginx) printf 'nginx' ;;
        apache)
            if [ -d /etc/apache2 ]; then
                printf 'apache2'
            else
                printf 'httpd'
            fi
            ;;
        *) printf '' ;;
    esac
}

stop_webserver() {
    _svc=$(webserver_service_name)
    [ -n "$_svc" ] || return 1
    if ! service_is_active "$_svc"; then
        return 0
    fi
    stop_service "$_svc" || return 1
    _deadline=$(( $(date +%s 2>/dev/null || printf '0') + 2 ))
    while service_is_active "$_svc"; do
        _now=$(date +%s 2>/dev/null || printf '0')
        if [ "$_now" -ge "$_deadline" ] 2>/dev/null; then
            return 1
        fi
        poll_sleep
    done
    return 0
}

start_webserver() {
    _svc=$(webserver_service_name)
    [ -n "$_svc" ] || return 1
    case "$SELECTED_WS" in
        nginx)
            enable_fcgiwrap || true
            _svc=$(webserver_service_name)
            ;;
    esac
    if ! start_service "$_svc"; then
        return 1
    fi
    info "Waiting for $(display_webserver_name "$SELECTED_WS")"
    log_msg "Waiting for $_svc"
    wait_for_service_active "$_svc"
}

restart_webserver() {
    _svc=$(webserver_service_name)
    [ -n "$_svc" ] || return 1
    case "$SELECTED_WS" in
        nginx)
            enable_fcgiwrap || true
            _svc=$(webserver_service_name)
            ;;
    esac
    if ! restart_service "$_svc"; then
        return 1
    fi
    info "Waiting for $(display_webserver_name "$SELECTED_WS")"
    log_msg "Waiting for $_svc"
    wait_for_service_active "$_svc"
}

poll_sleep() {
    sleep 0.5 2>/dev/null || sleep 1
}

wait_for_service_active() {
    _svc=$1
    _deadline=$(( $(date +%s 2>/dev/null || printf '0') + SERVICE_START_TIMEOUT ))
    while :; do
        if service_is_active "$_svc"; then
            return 0
        fi
        _now=$(date +%s 2>/dev/null || printf '0')
        if [ "$_deadline" -gt 0 ] 2>/dev/null \
            && [ "$_now" -ge "$_deadline" ] 2>/dev/null; then
            return 1
        fi
        poll_sleep
    done
}

webserver_http_ready() {
    _code=""

    if ! command -v curl >/dev/null 2>&1; then
        return 1
    fi
    _code=$(curl -sS -o /dev/null -w '%{http_code}' --max-time 2 \
        -I "http://127.0.0.1/" 2>/dev/null) || _code=""
    if [ -z "$_code" ] || [ "$_code" = "000" ]; then
        _code=$(curl -sS -o /dev/null -w '%{http_code}' --max-time 2 \
            "http://127.0.0.1/" 2>/dev/null) || _code=""
    fi
    case "$_code" in
        200|301|302|401|403|404) return 0 ;;
    esac
    return 1
}

wait_for_webserver_ready() {
    _svc=""
    _ws_name=""
    _attempt=1
    _max=10

    _svc=$(webserver_service_name)
    _ws_name=$(display_webserver_name "$SELECTED_WS")
    [ -n "$_svc" ] || return 1

    section "Waiting for Web Server"
    info "Waiting for ${_ws_name}..."
    log_msg "Waiting for ${_ws_name}..."

    while [ "$_attempt" -le "$_max" ]; do
        log_msg "Attempt ${_attempt}..."
        if service_is_active "$_svc" && webserver_http_ready; then
            success "Web server ready"
            log_msg "Server ready after ${_attempt} seconds."
            return 0
        fi
        if [ "$_attempt" -lt "$_max" ]; then
            sleep 1
        fi
        _attempt=$((_attempt + 1))
    done

    warn "Timeout waiting for web server"
    warn "Web server did not become ready within timeout."
    warn "Verification results may contain false failures."
    log_msg "Timed out waiting for ${_ws_name}."
    log_msg "Continuing with verification."
    return 1
}

# =============================================================================
# Backend API — install.sh never branches on web server type
# =============================================================================

backend_prepare() {
    detect_web_user
    case "$SELECTED_WS" in
        lighttpd) detect_lighttpd_cgi_root ;;
    esac
    if type paths_selected_cgi_symlink >/dev/null 2>&1; then
        INST_CGI_SYMLINK=$(paths_selected_cgi_symlink)
    else
        INST_CGI_SYMLINK="${LIGHTTPD_CGI_SYMLINK:-/usr/lib/cgi-bin/glint}"
    fi
}

backend_install() {
    ensure_webserver_installed
}

backend_enable_modules() {
    case "$SELECTED_WS" in
        lighttpd)
            info "Enabling required Lighttpd modules"
            log_msg "Enabling Lighttpd modules"
            enable_lighttpd_modules
            ;;
        apache)
            apache_backend_enable_modules || return 1
            ;;
        *)
            return 0
            ;;
    esac
}

# Ensure auth modules after credentials exist (second pass for RHEL/SUSE layouts).
backend_ensure_auth() {
    [ "${INSTALL_HTTP_AUTH:-0}" = "1" ] || [ "${CLI_HTTP_AUTH:-0}" -eq 1 ] || return 0
    case "$SELECTED_WS" in
        apache)
            if type apache_ensure_auth_modules >/dev/null 2>&1; then
                apache_ensure_auth_modules || return 1
            fi
            ;;
        *)
            return 0
            ;;
    esac
}

backend_configure() {
    configure_selected_server
}

backend_configure_firewall() {
    case "$SELECTED_WS" in
        apache) apache_backend_configure_firewall ;;
        *) return 0 ;;
    esac
}

backend_enable_service() {
    case "$SELECTED_WS" in
        apache) apache_backend_enable_service ;;
        *) return 0 ;;
    esac
}

backend_verify_infrastructure() {
    case "$SELECTED_WS" in
        lighttpd) report_lighttpd_cgi_status ;;
        apache) apache_backend_verify_pre_reload ;;
        *) return 0 ;;
    esac
}

backend_pre_reload() {
    if [ "$SELECTED_WS" = "lighttpd" ]; then
        lighttpd_align_systemd_pidfile || true
        lighttpd_ensure_runtime_dirs || true
        lighttpd_disable_duplicate_auth_conf_include || true
        lighttpd_stop_port_competitors || true
        if [ "${INSTALL_HTTP_AUTH:-0}" = "1" ]; then
            if lighttpd_ensure_auth_server_modules; then
                log_msg "Updated lighttpd.conf server.modules before reload"
            fi
        fi
    fi
    if [ "$SELECTED_WS" = "nginx" ]; then
        # Free :80 if a prior Lighttpd/Apache install left a daemon running.
        for _other in lighttpd httpd apache2; do
            if service_is_active "$_other" 2>/dev/null; then
                info "Stopping ${_other} so Nginx can use port 80"
                stop_service "$_other" 2>/dev/null || true
            fi
        done
        # Repair SELinux/DAC on Glint snippets before systemd nginx -t.
        if [ -f /etc/nginx/default.d/glint-lite.conf ]; then
            nginx_finalize_config_file /etc/nginx/default.d/glint-lite.conf || true
        fi
        if [ -f /etc/nginx/snippets/glint-lite.conf ]; then
            nginx_finalize_config_file /etc/nginx/snippets/glint-lite.conf || true
        fi
        if [ -f /etc/nginx/glint-lite.htpasswd ]; then
            if type security_restore_context >/dev/null 2>&1; then
                security_restore_context /etc/nginx/glint-lite.htpasswd
            fi
        fi
        if ! enable_fcgiwrap; then
            warn "fcgiwrap is not ready; Nginx CGI may return HTTP 502"
            GLINT_INSTALL_WARN=$((${GLINT_INSTALL_WARN:-0} + 1))
        fi
    fi
    return 0
}

backend_reload() {
    reload_webserver
}

# Unified diagnostics entry — backends decide content; shared verify never
# branches on apache_is_suse / debian_layout.
backend_collect_diagnostics() {
    case "${SELECTED_WS:-}" in
        apache)
            if type apache_collect_diagnostics >/dev/null 2>&1; then
                apache_collect_diagnostics
            fi
            ;;
        lighttpd)
            if type lighttpd_collect_diagnostics >/dev/null 2>&1; then
                lighttpd_collect_diagnostics
            fi
            ;;
        nginx)
            if type nginx_collect_diagnostics >/dev/null 2>&1; then
                nginx_collect_diagnostics
            fi
            ;;
    esac
    return 0
}

backend_cgi_diagnostics() {
    case "${SELECTED_WS:-}" in
        apache)
            if type apache_cgi_diagnostics >/dev/null 2>&1; then
                apache_cgi_diagnostics
            elif type apache_collect_diagnostics >/dev/null 2>&1; then
                apache_collect_diagnostics
            fi
            ;;
        lighttpd)
            if type lighttpd_cgi_diagnostics >/dev/null 2>&1; then
                lighttpd_cgi_diagnostics
            fi
            ;;
        nginx)
            if type nginx_cgi_diagnostics >/dev/null 2>&1; then
                nginx_cgi_diagnostics
            fi
            ;;
    esac
    return 0
}

backend_verify_required_modules() {
    case "${SELECTED_WS:-}" in
        lighttpd)
            lighttpd_require_modules_loaded
            return $?
            ;;
        apache)
            if type apache_verify_required_modules >/dev/null 2>&1; then
                apache_verify_required_modules
                return $?
            fi
            return 0
            ;;
        *)
            return 0
            ;;
    esac
}

backend_post_reload() {
    wait_for_webserver_ready || true
    if ! audit_config_post_reload glint-app; then
        return 1
    fi
    case "$SELECTED_WS" in
        apache)
            if ! apache_backend_verify_post_reload; then
                return 1
            fi
            ;;
    esac
    if [ "$SELECTED_WS" = "lighttpd" ] && verification_http_auth_enabled; then
        lighttpd_should_suppress_authn_file_warning || true
    fi
    return 0
}

backend_validator_hint() {
    case "$SELECTED_WS" in
        lighttpd) info "Run: lighttpd -tt -f /etc/lighttpd/lighttpd.conf" ;;
        nginx) info "Run: nginx -t" ;;
        apache)
            if command -v apache_ctl_command_name >/dev/null 2>&1; then
                info "Run: $(apache_ctl_command_name) configtest"
            elif command -v apache2ctl >/dev/null 2>&1; then
                info "Run: apache2ctl configtest"
            else
                info "Run: apachectl configtest"
            fi
            ;;
    esac
}

backend_dry_run_configs() {
    case "$SELECTED_WS" in
        lighttpd)
            info "Would write: $LIGHTTPD_CONF_AVAILABLE"
            info "Would enable: $LIGHTTPD_CONF_ENABLED"
            info "Would manage CGI conf: $LIGHTTPD_CGI_CONF_AVAILABLE"
            info "Would ensure CGI symlink: $LIGHTTPD_CGI_SYMLINK"
            ;;
        nginx)
            info "Would write: $NGINX_SNIPPET"
            info "Would inject include into site configuration"
            ;;
        apache)
            if type apache_backend_dry_run_configs >/dev/null 2>&1; then
                apache_backend_dry_run_configs
            else
                info "Would write Apache Glint Lite configuration"
            fi
            ;;
    esac
}

# Firewall verify via backend (strict vs advisory is a layout concern).
backend_verify_firewall() {
    case "${SELECTED_WS:-}" in
        apache)
            if type apache_backend_verify_firewall >/dev/null 2>&1; then
                apache_backend_verify_firewall
                return $?
            fi
            ;;
        *)
            if ! command -v firewall-cmd >/dev/null 2>&1; then
                return 0
            fi
            if ! firewall-cmd --state >/dev/null 2>&1; then
                return 0
            fi
            if type _verify_subsection >/dev/null 2>&1; then
                _verify_subsection "Firewall" "---------"
            fi
            _bfw_services=$(firewall-cmd --list-services 2>/dev/null || true)
            info "firewall-cmd --list-services: ${_bfw_services:-<none>}"
            case "$_bfw_services" in
                *http*) success "HTTP service is open in firewalld" ;;
                *)
                    warn "HTTP service is not open in firewalld"
                    info "Remediation: sudo firewall-cmd --permanent --add-service=http && sudo firewall-cmd --reload"
                    ;;
            esac
            case "$_bfw_services" in
                *https*) success "HTTPS service is open in firewalld" ;;
                *)
                    warn "HTTPS service is not open in firewalld"
                    info "Remediation: sudo firewall-cmd --permanent --add-service=https && sudo firewall-cmd --reload"
                    ;;
            esac
            ;;
    esac
    return 0
}

# Layout-specific HTTP status remediation (optional).
backend_http_status_hints() {
    _bhs_code=$1
    case "${SELECTED_WS:-}" in
        apache)
            if type apache_http_status_hints >/dev/null 2>&1; then
                apache_http_status_hints "$_bhs_code"
            fi
            ;;
    esac
    return 0
}
