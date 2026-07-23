# Glint Lite installer — HTTP authentication helpers.

INSTALL_HTTP_AUTH="${INSTALL_HTTP_AUTH:-0}"
INSTALL_LAN_ONLY="${INSTALL_LAN_ONLY:-0}"
AUTH_USERNAME="${AUTH_USERNAME:-}"
AUTH_GENERATED_PASSWORD="${AUTH_GENERATED_PASSWORD:-}"
AUTH_VERIFY_PASSWORD="${AUTH_VERIFY_PASSWORD:-}"
AUTH_HTPASSWD_EXISTED="${AUTH_HTPASSWD_EXISTED:-0}"
CLI_HTTP_AUTH="${CLI_HTTP_AUTH:-0}"
CLI_LAN_ONLY="${CLI_LAN_ONLY:-0}"

apply_cli_config_flags() {
    _conf="${INSTALL_DIR}/config/glint-lite.conf"
    [ -r "$_conf" ] || return 0
    if [ "$CLI_HTTP_AUTH" -eq 1 ]; then
        if grep -q '^HTTP_AUTH=' "$_conf" 2>/dev/null; then
            sed 's/^HTTP_AUTH=.*/HTTP_AUTH=1/' "$_conf" > "${_conf}.tmp" \
                && mv "${_conf}.tmp" "$_conf"
        else
            printf '\nHTTP_AUTH=1\n' >> "$_conf"
        fi
    fi
    if [ "$CLI_LAN_ONLY" -eq 1 ]; then
        if grep -q '^LAN_ONLY=' "$_conf" 2>/dev/null; then
            sed 's/^LAN_ONLY=.*/LAN_ONLY=1/' "$_conf" > "${_conf}.tmp" \
                && mv "${_conf}.tmp" "$_conf"
        else
            printf '\nLAN_ONLY=1\n' >> "$_conf"
        fi
    fi
}

load_install_config() {
    INSTALL_HTTP_AUTH=0
    INSTALL_LAN_ONLY=0
    if [ -r "${INSTALL_DIR}/config/glint-lite.conf" ]; then
        # shellcheck disable=SC1090,SC1091
        . "${INSTALL_DIR}/config/glint-lite.conf"
        INSTALL_HTTP_AUTH="${HTTP_AUTH:-0}"
        INSTALL_LAN_ONLY="${LAN_ONLY:-0}"
    fi
    if [ "$CLI_HTTP_AUTH" -eq 1 ]; then
        INSTALL_HTTP_AUTH=1
    fi
    if [ "$CLI_LAN_ONLY" -eq 1 ]; then
        INSTALL_LAN_ONLY=1
    fi
}

generate_auth_password() {
    _body=""
    if command -v openssl >/dev/null 2>&1; then
        _body=$(openssl rand -base64 48 2>/dev/null | tr -dc 'A-Za-z0-9' | cut -c1-19)
    elif [ -r /dev/urandom ] && command -v od >/dev/null 2>&1; then
        _body=$(od -An -N24 -tx1 /dev/urandom 2>/dev/null | tr -d ' \n' | tr -dc 'A-Za-z0-9' | cut -c1-19)
    fi
    if [ -z "$_body" ]; then
        _seed="$(date +%s 2>/dev/null || printf '0')$$${RANDOM:-0}"
        _body=$(printf 'AaBbCcDdEeFfGgHhJjKkMmNnPpQqRrSsTtUuVvWwXxYyZz23456789%s' "$_seed" | tr -dc 'A-Za-z0-9' | cut -c1-19)
    fi
    [ -n "$_body" ] || _body="MonitoringDashboard"
    # Aa7 prefix guarantees uppercase, lowercase, and digit; total length 22.
    printf 'Aa7%s' "$_body" | cut -c1-22
    return 0
}

# Path for AuthUserFile / auth backends.
# Apache and Lighttpd read this as the web-server domain before CGI; keep it
# under /etc so SELinux path traversal of /opt does not deny the password file
# (Apache: AH01620 / HTTP 500; Lighttpd: HTTP 401 with valid credentials).
auth_htpasswd_path() {
    case "${SELECTED_WS:-}" in
        apache)
            if type apache_uses_rhel_httpd >/dev/null 2>&1 && apache_uses_rhel_httpd; then
                printf '%s' '/etc/httpd/glint-lite.htpasswd'
                return 0
            fi
            if type apache_uses_debian_layout >/dev/null 2>&1 && apache_uses_debian_layout; then
                printf '%s' '/etc/apache2/glint-lite.htpasswd'
                return 0
            fi
            if [ -d /etc/httpd ]; then
                printf '%s' '/etc/httpd/glint-lite.htpasswd'
                return 0
            fi
            if [ -d /etc/apache2 ]; then
                printf '%s' '/etc/apache2/glint-lite.htpasswd'
                return 0
            fi
            ;;
        lighttpd)
            if [ -d /etc/lighttpd ]; then
                printf '%s' '/etc/lighttpd/glint-lite.htpasswd'
                return 0
            fi
            ;;
        nginx)
            if [ -d /etc/nginx ]; then
                printf '%s' '/etc/nginx/glint-lite.htpasswd'
                return 0
            fi
            ;;
    esac
    printf '%s' "${INSTALL_DIR}/config/htpasswd"
}

# Group that can read AuthUserFile (mode 640).
# SUSE Apache: User wwwrun / Group www in /etc/apache2/uid.conf — the worker
# process only has group "www". chown root:wwwrun (or id -gn wwwrun) leaves
# AH01620 Permission denied even when runuser -u wwwrun can read the file.
auth_apache_group_from_conf() {
    _conf=""
    _line=""
    _group=""
    _list=""

    if type paths_apache_group_conf_candidates >/dev/null 2>&1; then
        _list=$(paths_apache_group_conf_candidates)
    else
        _list="/etc/apache2/uid.conf
/etc/httpd/conf/httpd.conf
/etc/httpd/conf.d/userdir.conf
/etc/apache2/apache2.conf"
    fi

    while IFS= read -r _conf; do
        [ -n "$_conf" ] || continue
        [ -r "$_conf" ] || continue
        _line=$(grep -E '^[[:space:]]*Group[[:space:]]+' "$_conf" 2>/dev/null | head -1) || true
        [ -n "$_line" ] || continue
        _group=$(printf '%s\n' "$_line" | awk '{
            g = $2
            gsub(/["'\'']/, "", g)
            sub(/#.*/, "", g)
            gsub(/[[:space:]]+$/, "", g)
            print g
        }')
        if [ -n "$_group" ] && getent group "$_group" >/dev/null 2>&1; then
            printf '%s' "$_group"
            return 0
        fi
    done <<EOF
$_list
EOF
    return 1
}

auth_web_group() {
    _user=""
    _group=""
    _ws="${SELECTED_WS:-}"

    # Non-Apache backends must use their own process group. On SUSE, Apache's
    # Group "www" often exists alongside Lighttpd/Nginx; using it leaves
    # AuthUserFile unreadable by lighttpd/nginx and yields HTTP 401 with valid
    # credentials.
    case "$_ws" in
        lighttpd|nginx)
            if [ -n "${WEB_USER:-}" ] && id "${WEB_USER}" >/dev/null 2>&1; then
                _user=$WEB_USER
            elif [ "$_ws" = "lighttpd" ] && id lighttpd >/dev/null 2>&1; then
                _user=lighttpd
            elif [ "$_ws" = "nginx" ] && id nginx >/dev/null 2>&1; then
                _user=nginx
            fi
            if [ -n "$_user" ]; then
                _group=$(id -gn "$_user" 2>/dev/null || true)
            fi
            if [ -z "$_group" ]; then
                _group=$_user
            fi
            printf '%s' "$_group"
            return 0
            ;;
    esac

    # Apache (or unknown with Apache present): Group directive is authoritative
    # for AuthUserFile DAC on SUSE (workers drop to Group www).
    if [ "$_ws" = "apache" ] || [ -z "$_ws" ]; then
        if [ "$_ws" = "apache" ] || [ -d /etc/apache2 ] || [ -d /etc/httpd ]; then
            if _group=$(auth_apache_group_from_conf); then
                printf '%s' "$_group"
                return 0
            fi
        fi

        # SUSE convention: wwwrun + group www (even if id -gn wwwrun differs).
        if id wwwrun >/dev/null 2>&1 && getent group www >/dev/null 2>&1; then
            printf 'www'
            return 0
        fi
    fi

    if [ -n "${WEB_USER:-}" ] && id "${WEB_USER}" >/dev/null 2>&1; then
        _user=$WEB_USER
    elif id wwwrun >/dev/null 2>&1; then
        _user=wwwrun
    elif id apache >/dev/null 2>&1; then
        _user=apache
    elif id www-data >/dev/null 2>&1; then
        _user=www-data
    elif id nginx >/dev/null 2>&1; then
        _user=nginx
    elif id lighttpd >/dev/null 2>&1; then
        _user=lighttpd
    fi

    if [ -n "$_user" ]; then
        _group=$(id -gn "$_user" 2>/dev/null || true)
    fi
    if [ -z "$_group" ]; then
        if getent group www >/dev/null 2>&1; then
            _group=www
        elif getent group apache >/dev/null 2>&1; then
            _group=apache
        elif getent group www-data >/dev/null 2>&1; then
            _group=www-data
        else
            _group=$_user
        fi
    fi
    printf '%s' "$_group"
}

# True if the web server can read AuthUserFile (DAC check).
# For Apache, require file group == Apache Group (not only runuser readability):
# SUSE workers drop to Group www and may not retain group wwwrun.
auth_htpasswd_readable_by_web() {
    _file=$1
    _user=""
    _group=""
    _fgroup=""
    _fmode=""

    [ -f "$_file" ] || return 1

    if [ "$(id -u 2>/dev/null || printf 1)" -ne 0 ]; then
        [ -r "$_file" ]
        return $?
    fi

    _group=$(auth_web_group)
    _fgroup=$(stat -c '%G' "$_file" 2>/dev/null \
        || stat -f '%Sg' "$_file" 2>/dev/null \
        || true)
    _fmode=$(stat -c '%a' "$_file" 2>/dev/null \
        || stat -f '%OLp' "$_file" 2>/dev/null \
        || true)

    # Group ownership must match the Apache/web group used at runtime.
    if [ -z "$_fgroup" ] || [ "$_fgroup" != "$_group" ]; then
        return 1
    fi
    # Mode must be group-readable (640 → middle digit 4–7).
    _digits=$(printf '%s' "$_fmode" | tr -cd '0-7')
    case "$_digits" in
        ???*)
            _mid=$(printf '%s' "$_digits" | sed 's/.*\(.\)\(.\)\(.\)/\2/')
            ;;
        *)
            _mid=""
            ;;
    esac
    case "$_mid" in
        4|5|6|7) return 0 ;;
        *) return 1 ;;
    esac
}

htpasswd_package_name() {
    case "$PKG_MANAGER" in
        apk|apt) printf 'apache2-utils' ;;
        dnf|yum|rpm) printf 'httpd-tools' ;;
        zypper) printf 'apache2-utils' ;;
        *) printf 'httpd-tools' ;;
    esac
}

openssl_htpasswd_supported() {
    command -v openssl >/dev/null 2>&1 || return 1
    _hash=$(openssl passwd -apr1 glint 2>/dev/null)
    [ -n "$_hash" ] && printf '%s' "$_hash" | grep -q '^\$apr1\$'
}

create_htpasswd_file() {
    _file=$1
    _user=$2
    _pass=$3
    _dir=""

    _dir=$(dirname "$_file")
    if ! mkdir -p "$_dir" 2>/dev/null; then
        error "Unable to create directory for AuthUserFile: $_dir"
        return 1
    fi

    if command -v htpasswd >/dev/null 2>&1; then
        if ! printf '%s\n' "$_pass" | htpasswd -ci "$_file" "$_user" >/dev/null 2>&1; then
            return 1
        fi
    elif openssl_htpasswd_supported; then
        _hash=$(openssl passwd -apr1 "$_pass" 2>/dev/null)
        if [ -z "$_hash" ]; then
            return 1
        fi
        if ! printf '%s:%s\n' "$_user" "$_hash" > "$_file"; then
            return 1
        fi
    else
        return 1
    fi

    if [ ! -s "$_file" ]; then
        error "AuthUserFile was not created: $_file"
        return 1
    fi
    return 0
}

# Make AuthUserFile readable by the web server (DAC + SELinux label).
finalize_htpasswd_file() {
    _file=$1
    _group=""

    [ -f "$_file" ] || return 1
    chmod 640 "$_file" 2>/dev/null || true
    _group=$(auth_web_group)
    if [ -n "$_group" ]; then
        if chown "root:${_group}" "$_file" 2>/dev/null; then
            info "AuthUserFile ownership: root:${_group}"
        elif [ "$(id -u 2>/dev/null || printf 1)" -eq 0 ]; then
            error "Unable to chown AuthUserFile to root:${_group}: $_file"
            return 1
        else
            # Non-root unit tests / dry paths: keep going; DAC check is soft.
            warn "Could not chown AuthUserFile to root:${_group} (not root)"
        fi
    fi

    # Prefer etc_t / httpd_config_t under /etc (readable by httpd_t).
    # For install-tree paths, force httpd_sys_content_t.
    case "$_file" in
        /etc/*)
            if type security_restore_context >/dev/null 2>&1; then
                security_restore_context "$_file"
            fi
            ;;
        *)
            if type security_restore_context >/dev/null 2>&1; then
                security_restore_context "$_file" "$(dirname "$_file")"
            fi
            if command -v chcon >/dev/null 2>&1; then
                chcon -t httpd_sys_content_t "$_file" 2>/dev/null || true
            fi
            ;;
    esac

    if ! auth_htpasswd_readable_by_web "$_file"; then
        error "AuthUserFile is not readable by web group ${_group:-unknown}: $_file"
        info "Expected ownership: root:${_group} mode 640"
        info "Fix: chown root:${_group} $_file && chmod 640 $_file"
        info "Check: ls -la $_file; id -gn ${WEB_USER:-lighttpd}"
        return 1
    fi
    return 0
}

ensure_htpasswd() {
    [ "${INSTALL_HTTP_AUTH:-0}" = "1" ] || return 0
    if command -v htpasswd >/dev/null 2>&1; then
        return 0
    fi
    if openssl_htpasswd_supported; then
        info "Using openssl for htpasswd generation"
        log_msg "Using openssl for htpasswd generation"
        return 0
    fi
    info "Installing authentication support"
    log_msg "Installing authentication support"
    if [ -z "$PKG_MANAGER" ]; then
        error "Cannot create htpasswd files: install htpasswd (apache2-utils) or openssl"
        return 1
    fi
    _pkg=$(htpasswd_package_name)
    info "Installing $_pkg"
    log_msg "Installing $_pkg"
    if ! install_packages "$_pkg"; then
        warn "Unable to install $_pkg"
        if [ "$PKG_MANAGER" = "apk" ]; then
            info "On Alpine, enable the community repository or rely on openssl"
        else
            info "Check network connectivity and package mirrors, then retry"
        fi
        if openssl_htpasswd_supported; then
            info "Using openssl for htpasswd generation"
            log_msg "Using openssl for htpasswd generation (package install failed)"
            return 0
        fi
        error "Cannot enable HTTP authentication without htpasswd or openssl"
        return 1
    fi
    if command -v htpasswd >/dev/null 2>&1; then
        success "Authentication tools installed"
        log_msg "Authentication tools installed ($_pkg)"
        return 0
    fi
    if openssl_htpasswd_supported; then
        info "Using openssl for htpasswd generation"
        log_msg "Using openssl for htpasswd generation"
        return 0
    fi
    error "Cannot enable HTTP authentication: htpasswd file generation unavailable"
    return 1
}

read_secret() {
    _prompt=$1
    _var=$2
    _old_stty=""
    printf '  %s' "$_prompt"
    if test -t 0; then
        _old_stty=$(stty -g 2>/dev/null || printf '')
        stty -echo 2>/dev/null || true
        IFS= read -r _secret || _secret=""
        [ -n "$_old_stty" ] && stty "$_old_stty" 2>/dev/null || true
        printf '\n'
    else
        IFS= read -r _secret || _secret=""
    fi
    eval "$_var=\$_secret"
}

setup_http_auth() {
    _htpasswd_path=""
    _legacy_path=""
    _user=""
    _pass=""
    _confirm=""
    _generated=""
    _existing_user=""

    [ "${INSTALL_HTTP_AUTH:-0}" = "1" ] || return 0
    if ! ensure_htpasswd; then
        return 1
    fi
    # Dedicated name — never reuse $_file (shared_log_write used to clobber it).
    _htpasswd_path=$(auth_htpasswd_path)
    _legacy_path="${INSTALL_DIR}/config/htpasswd"

    # Migrate legacy install-tree AuthUserFile to /etc (Apache / Lighttpd).
    if [ ! -f "$_htpasswd_path" ] && [ -f "$_legacy_path" ] \
        && [ "$_htpasswd_path" != "$_legacy_path" ]; then
        info "Migrating AuthUserFile to ${_htpasswd_path}"
        if mkdir -p "$(dirname "$_htpasswd_path")" 2>/dev/null \
            && cp -a "$_legacy_path" "$_htpasswd_path" 2>/dev/null; then
            log_msg "Migrated htpasswd from ${_legacy_path} to ${_htpasswd_path}"
        fi
    fi

    if [ -f "$_htpasswd_path" ]; then
        AUTH_HTPASSWD_EXISTED=1
        _existing_user=$(awk -F: 'NF >= 2 && $1 != "" { print $1; exit }' "$_htpasswd_path" 2>/dev/null)
        if [ -n "$_existing_user" ]; then
            AUTH_USERNAME="$_existing_user"
        else
            AUTH_USERNAME="admin"
        fi
        success "HTTP authentication file already exists"
        if ! finalize_htpasswd_file "$_htpasswd_path"; then
            return 1
        fi
        log_msg "Existing htpasswd detected at ${_htpasswd_path}"
        log_msg "Authentication enabled"
        return 0
    fi
    if [ "$ASSUME_YES" -eq 0 ]; then
        printf '  Administrator username [admin]: '
        IFS= read -r _user || _user=""
        _user=$(printf '%s' "$_user" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    fi
    [ -n "$_user" ] || _user="admin"
    if [ "$ASSUME_YES" -eq 0 ]; then
        read_secret "Password: " _pass
    fi
    if [ -z "$_pass" ]; then
        if _generated=$(generate_auth_password); then
            _pass=$_generated
            AUTH_GENERATED_PASSWORD=$_generated
        else
            error "Unable to generate secure password"
            info "Enter a password manually and rerun install.sh"
            return 1
        fi
    elif [ "$ASSUME_YES" -eq 0 ]; then
        read_secret "Confirm Password: " _confirm
        if [ "$_pass" != "$_confirm" ]; then
            error "Passwords do not match"
            info "Rerun install.sh and enter matching credentials"
            return 1
        fi
    fi
    AUTH_USERNAME=$_user
    AUTH_VERIFY_PASSWORD=$_pass
    info "Generating htpasswd"
    log_msg "Generating htpasswd"
    if ! create_htpasswd_file "$_htpasswd_path" "$_user" "$_pass"; then
        error "Unable to create HTTP authentication credentials"
        info "Expected AuthUserFile: $_htpasswd_path"
        return 1
    fi
    if ! finalize_htpasswd_file "$_htpasswd_path"; then
        return 1
    fi
    if [ ! -f "$_htpasswd_path" ]; then
        error "AuthUserFile missing after creation: $_htpasswd_path"
        return 1
    fi
    success "HTTP authentication credentials created"
    info "AuthUserFile: $_htpasswd_path"
    log_msg "HTTP auth htpasswd created at ${_htpasswd_path}"
    log_msg "Authentication enabled"
    return 0
}

