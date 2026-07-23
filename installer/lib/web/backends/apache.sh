# Glint Lite installer — Apache-specific configuration.
# SUSE (openSUSE Leap / SLES) uses different module and layout rules than Debian/RHEL.

APACHE_CONF_AVAILABLE="/etc/apache2/conf-available/glint-lite.conf"
APACHE_CONF_ENABLED="/etc/apache2/conf-enabled/glint-lite.conf"
APACHE_CONF_D="/etc/apache2/conf.d/glint-lite.conf"
HTTPD_CONF="/etc/httpd/conf.d/glint-lite.conf"
HTTPD_MODULES_D="${HTTPD_MODULES_D:-/etc/httpd/conf.modules.d}"
HTTPD_AUTH_MODULES_CONF="${HTTPD_AUTH_MODULES_CONF:-${HTTPD_MODULES_D}/15-glint-auth.conf}"
APACHE_SUSE_SYSCONFIG="/etc/sysconfig/apache2"
APACHE_SUSE_MAJOR=""
# Include auth modules on SUSE 16+ sysconfig when --auth is used.
APACHE_SUSE_REQUIRED_MODULES="alias rewrite cgi"
APACHE_AUTH_MODULES="auth_basic authn_file authz_user"
APACHE_MODULES_CHANGED=0
APACHE_CGI_SYMLINK="/srv/www/cgi-bin/glint"
APACHE_CGI_ROOT=""

apache_is_suse() {
    _id="${OS_ID:-}"

    if [ -z "$_id" ] && [ -r /etc/os-release ]; then
        # shellcheck disable=SC1091
        . /etc/os-release
        _id="${ID:-}"
    fi

    case "$_id" in
        opensuse*|sles*) return 0 ;;
        *) return 1 ;;
    esac
}

# RHEL / Rocky / Alma / Fedora httpd layout (not Debian apache2, not SUSE).
apache_uses_rhel_httpd() {
    if apache_is_suse; then
        return 1
    fi
    if apache_uses_debian_layout; then
        return 1
    fi
    [ -d /etc/httpd/conf.modules.d ] && [ -d /etc/httpd ]
}

apache_ctl() {
    if command -v apache2ctl >/dev/null 2>&1; then
        apache2ctl "$@"
        return $?
    fi
    if command -v apachectl >/dev/null 2>&1; then
        apachectl "$@"
        return $?
    fi
    return 1
}

apache_uses_debian_layout() {
    [ -d /etc/apache2/conf-available ] && [ -d /etc/apache2/conf-enabled ]
}

# Unit name for the local Apache layout (capability/layout based).
apache_service_unit() {
    if apache_uses_rhel_httpd; then
        printf 'httpd'
        return 0
    fi
    printf 'apache2'
}

apache_config_dest() {
    if apache_is_suse; then
        printf '%s' "$APACHE_CONF_D"
        return
    fi
    if apache_uses_debian_layout; then
        printf '%s' "$APACHE_CONF_AVAILABLE"
        return
    fi
    if [ -d /etc/apache2 ]; then
        printf '%s' "$APACHE_CONF_D"
        return
    fi
    printf '%s' "$HTTPD_CONF"
}

apache_ensure_conf_layout() {
    _dest=""

    _dest=$(apache_config_dest)
    mkdir -p "$(dirname "$_dest")" 2>/dev/null || {
        error "Unable to create Apache configuration directory: $(dirname "$_dest")"
        return 1
    }
    return 0
}

# --- SUSE version detection ---------------------------------------------------

apache_detect_suse_version() {
    _ver=""
    _id=""

    if ! apache_is_suse; then
        return 1
    fi

    if [ -r /etc/os-release ]; then
        # shellcheck disable=SC1091
        . /etc/os-release
        _id="${ID:-}"
        _ver="${VERSION_ID:-}"
    fi
    [ -n "$_id" ] || _id="${OS_ID:-}"
    if [ -z "$_ver" ]; then
        _ver="${INST_OS_VERSION:-}"
    fi
    _ver="${_ver%%.*}"

    case "$_ver" in
        ''|*[!0-9]*)
            error "Unable to detect SUSE major version (VERSION_ID=${INST_OS_VERSION:-unknown})"
            info "Supported: openSUSE Leap 15.x/16.x, SLES 15, SLES 16"
            return 1
            ;;
    esac

    case "$_ver" in
        15|16)
            ;;
        *)
            error "Unsupported SUSE major version: $_ver"
            info "Supported: openSUSE Leap 15.x/16.x, SLES 15, SLES 16"
            return 1
            ;;
    esac

    APACHE_SUSE_MAJOR="$_ver"
    log_msg "SUSE Apache backend: OS_ID=${_id:-unknown} major=${APACHE_SUSE_MAJOR}"
    return 0
}

apache_suse_uses_a2enmod() {
    [ "${APACHE_SUSE_MAJOR:-0}" -lt 16 ] 2>/dev/null
}

apache_suse_uses_sysconfig() {
    [ "${APACHE_SUSE_MAJOR:-0}" -ge 16 ] 2>/dev/null
}

apache_module_loaded() {
    _mod=$1
    _out=""

    # Prefer httpd -M on RHEL-family (apachectl may wrap systemd and be quieter).
    if apache_uses_rhel_httpd 2>/dev/null && command -v httpd >/dev/null 2>&1; then
        _out=$(httpd -M 2>&1) || true
    fi
    if [ -z "$_out" ]; then
        # SUSE apache2ctl -M often prints the module list on stderr.
        _out=$(apache_ctl -M 2>&1) || true
    fi
    if [ -z "$_out" ] && command -v httpd >/dev/null 2>&1; then
        _out=$(httpd -M 2>&1) || true
    fi
    # Match "auth_basic_module" with or without leading space.
    printf '%s\n' "$_out" | grep -Eq "(^|[[:space:]])${_mod}_module([[:space:]]|$)"
}

# --- Module enablement (non-SUSE / Debian-style) ------------------------------

# Prefer cgid with threaded MPMs (event/worker); cgi with prefork.
# a2enmod cgi already redirects to cgid on threaded MPMs — call this so we
# track the module that must actually be loaded and restarted.
apache_debian_cgi_module() {
    _mpm=""

    if command -v a2query >/dev/null 2>&1; then
        _mpm=$(a2query -M 2>/dev/null || true)
    fi
    if [ -z "$_mpm" ]; then
        _mpm=$(apache_ctl -V 2>/dev/null \
            | sed -n 's/^Server MPM:[[:space:]]*//p' \
            | head -1 \
            | tr '[:upper:]' '[:lower:]' \
            | tr -d '[:space:]')
    fi
    case "$_mpm" in
        event|worker) printf 'cgid' ;;
        *) printf 'cgi' ;;
    esac
}

# True if either mod_cgi or mod_cgid is loaded (Debian threaded MPM uses cgid).
apache_debian_cgi_loaded() {
    apache_module_loaded cgi || apache_module_loaded cgid
}

# cgid creates ScriptSock under APACHE_RUN_DIR; www-data must be able to write.
# Narrow /run/apache2 (root-only) is a known cause of HTTP 503 on Ubuntu/Debian.
apache_debian_prepare_cgid_rundir() {
    _dir=""
    _group=""

    [ "$(apache_debian_cgi_module)" = "cgid" ] || return 0

    if [ -r /etc/apache2/envvars ]; then
        # shellcheck disable=SC1091
        . /etc/apache2/envvars
    fi
    _dir="${APACHE_RUN_DIR:-/var/run/apache2}"
    _group="${APACHE_RUN_GROUP:-www-data}"

    if [ ! -d "$_dir" ]; then
        mkdir -p "$_dir" 2>/dev/null || true
    fi
    [ -d "$_dir" ] || return 0

    # Ensure the Apache run group can create the cgid ScriptSock.
    if command -v chmod >/dev/null 2>&1; then
        chgrp "$_group" "$_dir" 2>/dev/null || true
        chmod g+rwx "$_dir" 2>/dev/null || true
    fi
    log_msg "Prepared Apache run dir for cgid: ${_dir} (group ${_group})"
    return 0
}

# Enable one Debian module via a2enmod; set APACHE_MODULES_CHANGED when newly enabled.
apache_debian_enable_one_module() {
    _mod=$1

    if command -v a2query >/dev/null 2>&1; then
        if a2query -m "$_mod" >/dev/null 2>&1; then
            return 0
        fi
    fi
    # Prefer runtime module list when a2query is missing or out of date.
    if apache_module_loaded "$_mod"; then
        return 0
    fi

    if ! command -v a2enmod >/dev/null 2>&1; then
        return 1
    fi
    if a2enmod "$_mod" >/dev/null 2>&1; then
        APACHE_MODULES_CHANGED=1
        log_msg "a2enmod ${_mod} succeeded"
        return 0
    fi
    # a2enmod cgi on threaded MPM enables cgid; treat that as success.
    if [ "$_mod" = "cgi" ] && apache_module_loaded cgid; then
        APACHE_MODULES_CHANGED=1
        log_msg "a2enmod cgi selected cgid (threaded MPM)"
        return 0
    fi
    if [ "$_mod" = "cgi" ] && command -v a2query >/dev/null 2>&1 \
        && a2query -m cgid >/dev/null 2>&1; then
        APACHE_MODULES_CHANGED=1
        log_msg "a2enmod cgi selected cgid (already enabled)"
        return 0
    fi
    return 1
}

enable_apache_modules_debian() {
    _mod=""
    _cgi_mod=""

    if ! command -v a2enmod >/dev/null 2>&1; then
        return 0
    fi

    _cgi_mod=$(apache_debian_cgi_module)
    if ! apache_debian_cgi_loaded; then
        # Prefer the MPM-appropriate module; fall back to cgi (a2enmod redirects).
        if ! apache_debian_enable_one_module "$_cgi_mod"; then
            apache_debian_enable_one_module cgi || true
        fi
    fi
    # rewrite is required for clean /glint/ URLs.
    apache_debian_enable_one_module rewrite || true

    if [ "$_cgi_mod" = "cgid" ]; then
        apache_debian_prepare_cgid_rundir || true
    fi

    if [ "${INSTALL_HTTP_AUTH:-0}" = "1" ] || [ "${CLI_HTTP_AUTH:-0}" -eq 1 ]; then
        for _mod in $APACHE_AUTH_MODULES; do
            apache_debian_enable_one_module "$_mod" || true
        done
    fi
}

# True if an active (non-commented) LoadModule line exists for mod_<name>.
apache_rhel_loadmodule_active() {
    _mod=$1
    _file=""
    _dir="${HTTPD_MODULES_D:-/etc/httpd/conf.modules.d}"

    [ -d "$_dir" ] || return 1
    for _file in "$_dir"/*.conf; do
        [ -f "$_file" ] || continue
        if grep -Eq "^[[:space:]]*LoadModule[[:space:]]+${_mod}_module[[:space:]]" \
            "$_file" 2>/dev/null; then
            return 0
        fi
    done
    return 1
}

apache_rhel_module_so_exists() {
    _mod=$1
    _so=""
    _root="${HTTPD_ROOT:-/etc/httpd}"

    for _so in \
        "${_root}/modules/mod_${_mod}.so" \
        "/usr/lib64/httpd/modules/mod_${_mod}.so" \
        "/usr/lib/httpd/modules/mod_${_mod}.so"
    do
        [ -f "$_so" ] && return 0
    done
    return 1
}

# Uncomment LoadModule in vendor conf.modules.d, or install Glint snippet.
# RHEL/CentOS/Rocky/Alma/Fedora only — does not touch Debian or SUSE layouts.
apache_rhel_ensure_auth_loadmodules() {
    _mod=""
    _file=""
    _tmp=""
    _need_snippet=0
    _changed=0
    _lines=""
    _dir="${HTTPD_MODULES_D:-/etc/httpd/conf.modules.d}"
    _snippet="${HTTPD_AUTH_MODULES_CONF:-${_dir}/15-glint-auth.conf}"

    apache_uses_rhel_httpd || return 0
    [ -d "$_dir" ] || {
        error "RHEL httpd modules directory missing: $_dir"
        return 1
    }

    for _mod in $APACHE_AUTH_MODULES; do
        if apache_module_loaded "$_mod"; then
            continue
        fi
        if apache_rhel_loadmodule_active "$_mod"; then
            if ! apache_rhel_module_so_exists "$_mod"; then
                error "Apache module file missing: mod_${_mod}.so"
                info "Install the full httpd package: dnf install httpd"
                return 1
            fi
            continue
        fi

        # Try uncommenting a commented LoadModule in existing snippets.
        _changed=0
        for _file in "$_dir"/*.conf; do
            [ -f "$_file" ] || continue
            case "$_file" in
                */15-glint-auth.conf) continue ;;
            esac
            if grep -Eq "^[[:space:]]*#[[:space:]]*LoadModule[[:space:]]+${_mod}_module[[:space:]]" \
                "$_file" 2>/dev/null; then
                _tmp="${_file}.glint.$$"
                if sed -E \
                    "s/^([[:space:]]*)#([[:space:]]*)LoadModule[[:space:]]+${_mod}_module[[:space:]]/\\1LoadModule ${_mod}_module /" \
                    "$_file" > "$_tmp" 2>/dev/null \
                    && mv "$_tmp" "$_file"; then
                    info "Enabled LoadModule ${_mod}_module in $(basename "$_file")"
                    log_msg "Uncommented LoadModule ${_mod}_module in $_file"
                    _changed=1
                    APACHE_MODULES_CHANGED=1
                else
                    rm -f "$_tmp" 2>/dev/null || true
                fi
                break
            fi
        done

        if [ "$_changed" -eq 0 ]; then
            if ! apache_rhel_module_so_exists "$_mod"; then
                error "Apache module file missing: mod_${_mod}.so"
                info "Install the full httpd package: dnf install httpd"
                return 1
            fi
            _need_snippet=1
        fi
    done

    if [ "$_need_snippet" -eq 1 ]; then
        _lines="# Glint Lite — HTTP Basic auth modules (managed by install.sh)"
        _lines="${_lines}
# Do not edit; removed by uninstall.sh"
        for _mod in $APACHE_AUTH_MODULES; do
            if apache_module_loaded "$_mod" || apache_rhel_loadmodule_active "$_mod"; then
                continue
            fi
            if ! apache_rhel_module_so_exists "$_mod"; then
                continue
            fi
            _lines="${_lines}
LoadModule ${_mod}_module modules/mod_${_mod}.so"
        done
        case "$_lines" in
            *LoadModule*)
                printf '%s\n' "$_lines" > "$_snippet" || {
                    error "Unable to write $_snippet"
                    return 1
                }
                info "Installed Apache auth module config: $_snippet"
                log_msg "Wrote RHEL auth LoadModule snippet: $_snippet"
                APACHE_MODULES_CHANGED=1
                ;;
        esac
    fi
    return 0
}

# Ensure auth modules are enabled when --auth is used.
# RHEL: LoadModule via conf.modules.d (uncomment or 15-glint-auth.conf).
# Debian: a2enmod. SUSE 16+: APACHE_MODULES in sysconfig (a2enmod alone is not enough).
apache_ensure_auth_modules() {
    _mod=""
    _missing=""
    _need_restart=0

    [ "${INSTALL_HTTP_AUTH:-0}" = "1" ] || [ "${CLI_HTTP_AUTH:-0}" -eq 1 ] || return 0
    [ "$SELECTED_WS" = "apache" ] || return 0

    # SUSE 16+: append auth_* to sysconfig before checking loaded modules.
    # Skip when backend_enable_modules already updated sysconfig in this run.
    if apache_is_suse && apache_suse_uses_sysconfig \
        && [ "${APACHE_SYSCONFIG_MODULES_APPLIED:-0}" -eq 0 ]; then
        if ! apache_suse_sysconfig_add_modules; then
            return 1
        fi
    fi

    # RHEL-family: ensure LoadModule lines exist (a2enmod is not available).
    if apache_uses_rhel_httpd; then
        if ! apache_rhel_ensure_auth_loadmodules; then
            return 1
        fi
    fi

    for _mod in $APACHE_AUTH_MODULES; do
        if apache_module_loaded "$_mod"; then
            continue
        fi
        _need_restart=1
        # Debian/Ubuntu / SUSE 15.x
        if command -v a2enmod >/dev/null 2>&1; then
            a2enmod "$_mod" >/dev/null 2>&1 || true
        fi
    done

    # Only restart when a required auth module is not yet loaded or config changed.
    if [ "$_need_restart" -eq 1 ] || [ "${APACHE_MODULES_CHANGED:-0}" -eq 1 ]; then
        info "Restarting Apache to load authentication modules"
        platform_service_restart "$(apache_service_unit)" >/dev/null 2>&1 || true
    fi

    _missing=""
    for _mod in $APACHE_AUTH_MODULES; do
        if apache_module_loaded "$_mod"; then
            continue
        fi
        # RHEL: if LoadModule is active and the .so exists, accept as configured.
        # httpd -M can fail transiently before a clean restart on some images.
        if apache_uses_rhel_httpd \
            && apache_rhel_loadmodule_active "$_mod" \
            && apache_rhel_module_so_exists "$_mod"; then
            log_msg "Accepting ${_mod}: LoadModule active and mod_${_mod}.so present"
            continue
        fi
        _missing="${_missing} ${_mod}"
    done

    if [ -n "$_missing" ]; then
        error "Apache auth modules not loaded:${_missing}"
        info "Required for HTTP Basic auth: auth_basic authn_file authz_user"
        info "Check: $(apache_ctl_command_name 2>/dev/null || printf apachectl) -M | grep auth"
        if apache_uses_rhel_httpd && command -v httpd >/dev/null 2>&1; then
            info "httpd -M (first lines):"
            httpd -M 2>&1 | head -20 | sed 's/^/    /' || true
        fi
        if apache_is_suse && apache_suse_uses_sysconfig; then
            info "On SUSE 16+, add modules to APACHE_MODULES in ${APACHE_SUSE_SYSCONFIG}"
            info "Then: systemctl restart apache2"
        elif apache_uses_rhel_httpd; then
            info "On RHEL, LoadModule lines belong under ${HTTPD_MODULES_D:-/etc/httpd/conf.modules.d}/"
            info "Glint may install: ${HTTPD_AUTH_MODULES_CONF}"
            info "Then: systemctl restart httpd"
        fi
        return 1
    fi

    if [ "${APACHE_AUTH_MODULES_REPORTED:-0}" -eq 0 ]; then
        success "Apache authentication modules loaded"
        APACHE_AUTH_MODULES_REPORTED=1
    fi
    return 0
}

# --- SUSE 15.x and earlier: a2enmod -------------------------------------------

apache_suse_module_list() {
    _list="$APACHE_SUSE_REQUIRED_MODULES"
    # CLI --auth may be set before load_install_config updates INSTALL_HTTP_AUTH.
    if [ "${INSTALL_HTTP_AUTH:-0}" = "1" ] || [ "${CLI_HTTP_AUTH:-0}" -eq 1 ]; then
        _list="${_list} ${APACHE_AUTH_MODULES}"
    fi
    printf '%s' "$_list"
}

apache_suse_enable_modules_a2enmod() {
    _mod=""

    if ! command -v a2enmod >/dev/null 2>&1; then
        error "a2enmod not found (required on SUSE ${APACHE_SUSE_MAJOR}.x)"
        info "Install apache2 and retry: zypper install apache2"
        return 1
    fi

    info "Enabling Apache modules via a2enmod (SUSE ${APACHE_SUSE_MAJOR}.x)"
    for _mod in $(apache_suse_module_list); do
        if apache_module_loaded "$_mod"; then
            log_msg "Apache module already loaded: $_mod"
            continue
        fi
        if ! a2enmod "$_mod" >/dev/null 2>&1; then
            error "Failed to enable Apache module: $_mod"
            info "Run: a2enmod $_mod && systemctl restart apache2"
            return 1
        fi
        success "Enabled Apache module: $_mod"
        APACHE_MODULES_CHANGED=1
        log_msg "a2enmod $_mod succeeded"
    done
    return 0
}

# --- SUSE 16+: /etc/sysconfig/apache2 ------------------------------------------

apache_suse_read_apache_modules() {
    _sysconfig=$1
    _line=""

    _line=$(grep '^APACHE_MODULES=' "$_sysconfig" 2>/dev/null | head -1)
    if [ -z "$_line" ]; then
        return 1
    fi
    printf '%s' "$_line" | sed -n \
        -e 's/^APACHE_MODULES="\([^"]*\)".*/\1/p' \
        -e "s/^APACHE_MODULES='\([^']*\)'.*/\1/p" \
        -e 's/^APACHE_MODULES=\([^#[:space:]][^#]*\).*/\1/p'
}

apache_suse_sysconfig_add_modules() {
    _sysconfig="$APACHE_SUSE_SYSCONFIG"
    _modules=""
    _new_modules=""
    _mod=""
    _existing=""
    _found=""
    _backup=""
    _tmp=""
    _modules_line=""
    _changed=0

    if [ ! -f "$_sysconfig" ]; then
        error "Apache sysconfig not found: $_sysconfig"
        info "Ensure apache2 is installed: zypper install apache2"
        return 1
    fi

    _modules_line=$(grep '^APACHE_MODULES=' "$_sysconfig" 2>/dev/null | head -1)
    if [ -z "$_modules_line" ]; then
        error "APACHE_MODULES not found in $_sysconfig"
        info "Edit $_sysconfig and set APACHE_MODULES with alias, rewrite, and cgi"
        return 1
    fi

    _modules=$(apache_suse_read_apache_modules "$_sysconfig")

    _new_modules="$_modules"

    for _mod in $(apache_suse_module_list); do
        _found=0
        for _existing in $_new_modules; do
            if [ "$_existing" = "$_mod" ]; then
                _found=1
                break
            fi
        done
        if [ "$_found" -eq 0 ]; then
            _new_modules="${_new_modules} ${_mod}"
            _changed=1
            info "Appending module to APACHE_MODULES: $_mod"
        fi
    done

    if [ "$_changed" -eq 0 ]; then
        if [ "${APACHE_SYSCONFIG_MODULES_REPORTED:-0}" -eq 0 ]; then
            success "Required Apache modules already listed in sysconfig"
            APACHE_SYSCONFIG_MODULES_REPORTED=1
        fi
        log_msg "APACHE_MODULES unchanged: $_modules"
        return 0
    fi

    info "Updating APACHE_MODULES in $_sysconfig (SUSE ${APACHE_SUSE_MAJOR}+)"

    _backup="${_sysconfig}.glint-backup.$$"
    if ! cp "$_sysconfig" "$_backup" 2>/dev/null; then
        error "Unable to backup $_sysconfig"
        return 1
    fi

    _tmp=$(mktemp "${_sysconfig}.glint.XXXXXX" 2>/dev/null) || {
        error "Unable to create temporary file for sysconfig update"
        return 1
    }

    # shellcheck disable=SC2016
    awk -v new="$_new_modules" '
        /^APACHE_MODULES=/ {
            printf "APACHE_MODULES=\"%s\"\n", new
            next
        }
        { print }
    ' "$_sysconfig" > "$_tmp" || {
        rm -f "$_tmp" "$_backup"
        return 1
    }

    if ! mv "$_tmp" "$_sysconfig"; then
        error "Unable to write $_sysconfig"
        cp "$_backup" "$_sysconfig" 2>/dev/null || true
        rm -f "$_tmp" "$_backup"
        return 1
    fi

    success "APACHE_MODULES updated (backup: $_backup)"
    APACHE_MODULES_CHANGED=1
    log_msg "APACHE_MODULES updated in $_sysconfig"
    return 0
}

apache_ctl_command_name() {
    if command -v apache2ctl >/dev/null 2>&1; then
        printf 'apache2ctl'
        return 0
    fi
    if command -v apachectl >/dev/null 2>&1; then
        printf 'apachectl'
        return 0
    fi
    printf 'apachectl'
    return 1
}

apache_verify_required_modules() {
    _mod=""
    _missing=""
    _cgi_mod=""

    if apache_is_suse; then
        for _mod in $APACHE_SUSE_REQUIRED_MODULES; do
            if ! apache_module_loaded "$_mod"; then
                _missing="${_missing}${_missing:+ }${_mod}"
            fi
        done
    elif apache_uses_debian_layout; then
        for _mod in alias rewrite; do
            if ! apache_module_loaded "$_mod"; then
                _missing="${_missing}${_missing:+ }${_mod}"
            fi
        done
        if ! apache_debian_cgi_loaded; then
            _cgi_mod=$(apache_debian_cgi_module)
            _missing="${_missing}${_missing:+ }${_cgi_mod}"
        fi
    else
        # RHEL httpd / other layouts verify modules at install-time only.
        success "Apache CGI modules loaded"
        return 0
    fi

    if [ -n "$_missing" ]; then
        error "Required Apache modules not loaded: $_missing"
        info "Verify with: $(apache_ctl_command_name) -M | grep -E 'alias|rewrite|cgi'"
        if apache_is_suse && apache_suse_uses_sysconfig; then
            info "After sysconfig changes, restart Apache: systemctl restart apache2"
        elif apache_uses_debian_layout; then
            info "After a2enmod, restart Apache (reload is not enough for cgid):"
            info "  systemctl restart apache2"
        fi
        return 1
    fi

    success "Apache CGI modules loaded"
    return 0
}

# Restart apache2 after CGI/auth module enable on Debian/Ubuntu.
# mod_cgid starts only on full restart — graceful reload leaves CGI as HTTP 503.
apache_debian_restart_after_modules() {
    if [ "${APACHE_MODULES_CHANGED:-0}" -ne 1 ]; then
        return 0
    fi
    info "Restarting Apache after module changes (required for CGI/cgid)"
    if ! platform_service_restart "$(apache_service_unit)" >/dev/null 2>&1; then
        error "Failed to restart $(apache_service_unit) after module changes"
        info "Run: $(platform_service_restart_hint "$(apache_service_unit)")"
        return 1
    fi
    success "Apache restarted after module changes"
    # Avoid a second restart from apache_ensure_auth_modules in the same run.
    APACHE_MODULES_CHANGED=0
    return 0
}

# Shared reload_webserver asks the backend whether reload or restart is required.
# Prints: restart | reload
apache_backend_reload_strategy() {
    # SUSE: modules/conf.d changes need a full restart.
    if apache_is_suse; then
        printf 'restart'
        return 0
    fi
    # Threaded MPM + cgid: daemon starts only on restart after module enable.
    if [ "${APACHE_MODULES_CHANGED:-0}" -eq 1 ]; then
        printf 'restart'
        return 0
    fi
    printf 'reload'
    return 0
}

apache_backend_enable_modules() {
    if apache_is_suse; then
        if ! apache_detect_suse_version; then
            return 1
        fi
        info "SUSE ${APACHE_SUSE_MAJOR}.x detected — configuring Apache modules"
        if apache_suse_uses_a2enmod; then
            apache_suse_enable_modules_a2enmod || return 1
        elif apache_suse_uses_sysconfig; then
            apache_suse_sysconfig_add_modules || return 1
            APACHE_SYSCONFIG_MODULES_APPLIED=1
        else
            error "Unsupported SUSE major version: ${APACHE_SUSE_MAJOR}"
            return 1
        fi
        if [ "${APACHE_MODULES_CHANGED:-0}" -eq 1 ]; then
            info "Restarting Apache after SUSE module changes"
            if ! platform_service_restart apache2 >/dev/null 2>&1; then
                error "Failed to restart apache2 after module changes"
                info "Run: $(platform_service_restart_hint apache2)"
                return 1
            fi
            success "Apache restarted after module changes"
        fi
        apache_ensure_auth_modules || return 1
        return 0
    fi

    enable_apache_modules_debian
    if apache_uses_debian_layout; then
        apache_debian_restart_after_modules || return 1
    fi
    apache_ensure_auth_modules || return 1
    return 0
}

# --- Debian-style conf-available symlinks ---------------------------------------

apache_enable_conf_symlink() {
    _available=$1

    if ! ws_conf_enable_symlink "$_available" "/etc/apache2/conf-enabled"; then
        return 1
    fi
    if command -v a2enconf >/dev/null 2>&1; then
        a2enconf glint-lite >/dev/null 2>&1 || true
    fi
    enable_apache_modules_debian
    return 0
}

apache_verify_conf_symlink() {
    ws_conf_verify_symlink "$1" "/etc/apache2/conf-enabled" \
        "/etc/apache2/conf-available"
}

# --- Configuration install ----------------------------------------------------

apache_suse_cgi_root() {
    printf '%s' "$APACHE_CGI_SYMLINK"
}

apache_backend_install_cgi_symlink() {
    _dest="$APACHE_CGI_SYMLINK"
    _src="${INSTALL_DIR}/cgi-bin"
    _target=""

    if [ ! -d "$_src" ]; then
        error "Glint CGI source missing: $_src"
        return 1
    fi

    if ! mkdir -p /srv/www/cgi-bin 2>/dev/null; then
        error "Unable to create /srv/www/cgi-bin"
        info "SUSE requires CGI scripts under /srv/www/cgi-bin/"
        return 1
    fi

    if [ -L "$_dest" ]; then
        _target=$(readlink "$_dest" 2>/dev/null)
        case "$_target" in
            "$_src"|"${INSTALL_DIR}/cgi-bin"|"${INSTALL_DIR%/}/cgi-bin")
                success "CGI symlink up to date: ${_dest} -> ${_target}"
                log_msg "SUSE Apache CGI symlink OK: $_dest -> $_target"
                APACHE_CGI_ROOT="$_dest"
                return 0
                ;;
        esac
    elif [ -e "$_dest" ]; then
        error "CGI path exists and is not a Glint symlink: $_dest"
        info "Suggested fix: remove or relocate $_dest and rerun install.sh"
        return 1
    fi

    if ln -sf "$_src" "$_dest" 2>/dev/null; then
        success "CGI symlink: ${_dest} -> ${_src}"
        log_msg "SUSE Apache CGI symlink created: $_dest -> $_src"
        APACHE_CGI_ROOT="$_dest"
        return 0
    fi

    error "Unable to create CGI symlink: $_dest"
    return 1
}

apache_suse_apply_filesystem_permissions() {
    _dir="${INSTALL_DIR:-/opt/glint-lite}"

    find "$_dir" -type d -exec chmod a+rx {} \; 2>/dev/null || true
    find "$_dir" -type f -exec chmod a+r {} \; 2>/dev/null || true
    find "$_dir/cgi-bin" -name '*.sh' -exec chmod 755 {} \; 2>/dev/null || true
    chmod 755 /srv/www/cgi-bin 2>/dev/null || true
    log_msg "SUSE Apache filesystem permissions applied under $_dir"
}

apache_suse_apply_selinux_contexts() {
    _dir="${INSTALL_DIR:-/opt/glint-lite}"

    if ! command -v selinuxenabled >/dev/null 2>&1 || ! selinuxenabled; then
        return 0
    fi

    if command -v semanage >/dev/null 2>&1; then
        semanage fcontext -a -t httpd_sys_script_exec_t \
            "${_dir}/cgi-bin(/.*)?" 2>/dev/null \
            || semanage fcontext -m -t httpd_sys_script_exec_t \
            "${_dir}/cgi-bin(/.*)?" 2>/dev/null || true
        semanage fcontext -a -t httpd_sys_script_exec_t \
            "${APACHE_CGI_SYMLINK}(/.*)?" 2>/dev/null \
            || semanage fcontext -m -t httpd_sys_script_exec_t \
            "${APACHE_CGI_SYMLINK}(/.*)?" 2>/dev/null || true
        semanage fcontext -a -t httpd_sys_content_t \
            "${_dir}/static(/.*)?" 2>/dev/null \
            || semanage fcontext -m -t httpd_sys_content_t \
            "${_dir}/static(/.*)?" 2>/dev/null || true
        semanage fcontext -a -t httpd_sys_rw_content_t \
            "${_dir}/data(/.*)?" 2>/dev/null \
            || semanage fcontext -m -t httpd_sys_rw_content_t \
            "${_dir}/data(/.*)?" 2>/dev/null || true
        # AuthUserFile lives under config/; httpd_t must read it as content.
        semanage fcontext -a -t httpd_sys_content_t \
            "${_dir}/config(/.*)?" 2>/dev/null \
            || semanage fcontext -m -t httpd_sys_content_t \
            "${_dir}/config(/.*)?" 2>/dev/null || true
        semanage fcontext -a -t httpd_sys_content_t \
            "${_dir}/lib(/.*)?" 2>/dev/null \
            || semanage fcontext -m -t httpd_sys_content_t \
            "${_dir}/lib(/.*)?" 2>/dev/null || true
    fi

    if command -v restorecon >/dev/null 2>&1; then
        info "Restoring SELinux labels for Glint CGI scripts"
        if restorecon -Rv "${_dir}/cgi-bin" "${APACHE_CGI_SYMLINK}" \
            "${_dir}/data" "${_dir}/config" "${_dir}/static" "${_dir}/lib" \
            >> "$LOG_FILE" 2>&1; then
            success "SELinux labels restored for CGI scripts"
        else
            error "Failed to restore SELinux labels for ${_dir}/cgi-bin"
            info "Run: restorecon -Rv ${_dir}/cgi-bin ${APACHE_CGI_SYMLINK}"
            return 1
        fi
    elif command -v chcon >/dev/null 2>&1; then
        chcon -R -t httpd_sys_script_exec_t "${_dir}/cgi-bin" 2>/dev/null || true
        chcon -h -t httpd_sys_script_exec_t "${APACHE_CGI_SYMLINK}" 2>/dev/null || true
        chcon -R -t httpd_sys_content_t "${_dir}/config" 2>/dev/null || true
    else
        warn "SELinux is enabled but restorecon/chcon is not available"
        info "Install policycoreutils and run: restorecon -Rv ${_dir}/cgi-bin"
        return 1
    fi

    return 0
}

apache_backend_verify_cgi_http() {
    _code=""
    _user=""
    _pass=""
    _auth_args=""

    if ! command -v curl >/dev/null 2>&1; then
        warn "curl not available; skipping CGI HTTP probe"
        return 0
    fi

    # With HTTP auth enabled, an unauthenticated probe must get 401 (not 200).
    # Reachability is confirmed by 401; full CGI is verified later with credentials.
    if [ "${INSTALL_HTTP_AUTH:-0}" = "1" ] || [ "${CLI_HTTP_AUTH:-0}" -eq 1 ]; then
        _code=$(curl -sS -o /dev/null -w '%{http_code}' \
            --max-time "${HTTP_VERIFY_TIMEOUT:-2}" \
            'http://127.0.0.1/glint/' 2>/dev/null || printf '000')
        case "$_code" in
            401)
                success "CGI endpoint reachable (HTTP 401 auth required)"
                ;;
            200|301|302)
                error "CGI endpoint returned HTTP ${_code} without credentials (auth bypass)"
                info "Check Apache Require/AuthType in $(apache_config_dest 2>/dev/null || printf 'glint-lite.conf')"
                return 1
                ;;
            *)
                error "CGI endpoint failed (HTTP ${_code:-unknown}) at http://127.0.0.1/glint/"
                info "Check Apache error log: journalctl -u apache2 -n 50 --no-pager"
                info "Verify symlink: ls -l ${APACHE_CGI_SYMLINK}"
                apache_collect_diagnostics
                return 1
                ;;
        esac

        if [ -n "${AUTH_VERIFY_PASSWORD:-}" ]; then
            _user="${AUTH_USERNAME:-admin}"
            _pass="$AUTH_VERIFY_PASSWORD"
            _code=$(curl -sS -o /dev/null -w '%{http_code}' \
                --max-time "${HTTP_VERIFY_TIMEOUT:-2}" \
                -u "${_user}:${_pass}" \
                'http://127.0.0.1/glint/' 2>/dev/null || printf '000')
            case "$_code" in
                200|301|302)
                    success "CGI endpoint authenticated (HTTP ${_code})"
                    return 0
                    ;;
                401)
                    error "CGI authentication failed (HTTP 401) — check AuthUserFile / password"
                    info "AuthUserFile: $(auth_htpasswd_path)"
                    info "Check: ls -laZ $(auth_htpasswd_path)"
                    apache_show_auth_errors
                    return 1
                    ;;
                500)
                    error "CGI returned HTTP 500 after authentication"
                    info "Check AuthUserFile, SELinux labels, and CGI"
                    info "AuthUserFile: ls -laZ $(auth_htpasswd_path)"
                    info "CGI labels: ls -laZ ${APACHE_CGI_SYMLINK}/dashboard.sh"
                    apache_show_auth_errors
                    apache_collect_diagnostics
                    return 1
                    ;;
                *)
                    error "Authenticated CGI probe failed (HTTP ${_code:-unknown})"
                    apache_collect_diagnostics
                    return 1
                    ;;
            esac
        fi
        return 0
    fi

    _code=$(curl -sS -o /dev/null -w '%{http_code}' \
        --max-time "${HTTP_VERIFY_TIMEOUT:-2}" \
        'http://127.0.0.1/glint/' 2>/dev/null || printf '000')

    case "$_code" in
        200|301|302)
            success "CGI endpoint reachable (HTTP ${_code})"
            return 0
            ;;
    esac

    error "CGI endpoint failed (HTTP ${_code:-unknown}) at http://127.0.0.1/glint/"
    info "Check Apache error log: journalctl -u apache2 -n 50 --no-pager"
    info "Verify symlink: ls -l ${APACHE_CGI_SYMLINK}"
    info "Verify modules: $(apache_ctl_command_name) -M | grep -E 'alias|rewrite|cgi'"
    apache_collect_diagnostics
    return 1
}

apache_backend_install_config() {
    _dest=""
    _template="${INSTALLER_DIR}/templates/apache/glint-lite.conf.in"

    load_install_config
    if ! apache_ensure_conf_layout; then
        return 1
    fi

    if apache_is_suse; then
        _template="${INSTALLER_DIR}/templates/apache/glint-lite-suse.conf.in"
        if ! apache_backend_install_cgi_symlink; then
            return 1
        fi
        APACHE_CGI_ROOT=$(apache_suse_cgi_root)
        export APACHE_CGI_ROOT
    fi

    _dest=$(apache_config_dest)
    install_webserver_config "$_dest" "$_template" glint-app
}

configure_apache() {
    apache_backend_install_config
}

apache_backend_after_files_installed() {
    if ! apache_is_suse; then
        return 0
    fi
    if ! apache_backend_install_cgi_symlink; then
        return 1
    fi
    apache_suse_apply_filesystem_permissions
    if ! apache_suse_apply_selinux_contexts; then
        return 1
    fi
    if command -v aa-status >/dev/null 2>&1; then
        log_msg "AppArmor status available on host"
    fi
    return 0
}

apache_validate_app_loaded() {
    _out=""
    _dest=""

    _out=$(apache_ctl -S 2>/dev/null)

    _dest=$(apache_config_dest)
    if [ -f "$_dest" ] && grep -Fq '/glint/' "$_dest" 2>/dev/null; then
        if apache_uses_debian_layout; then
            if [ -L "${APACHE_CONF_ENABLED}" ] || [ -f "${APACHE_CONF_ENABLED}" ]; then
                return 0
            fi
        else
            return 0
        fi
    fi

    if printf '%s' "$_out" | grep -Fq 'glint'; then
        return 0
    fi

    error "Apache effective configuration does not include Glint routing"
    return 1
}

apache_run_configtest() {
    _out=""
    _rc=0

    _out=$(apache_ctl configtest 2>&1) || _rc=$?
    if [ "$_rc" -eq 0 ]; then
        if apache_is_suse && ! printf '%s\n' "$_out" | grep -Fq 'Syntax OK'; then
            GLINT_VALIDATE_OUTPUT="$_out"
            GLINT_VALIDATE_COMMAND="$(apache_ctl_command_name) configtest"
            ws_extract_validate_diagnostics "$_out"
            error "Apache configuration validation did not return Syntax OK"
            print_config_validation_failure
            return 1
        fi
        success "Apache configuration valid (Syntax OK)"
        GLINT_CFG_SYNTAX=0
        return 0
    fi

    GLINT_VALIDATE_OUTPUT="$_out"
    GLINT_VALIDATE_COMMAND="$(apache_ctl_command_name) configtest"
    ws_extract_validate_diagnostics "$_out"
    error "Apache configuration validation failed (${GLINT_VALIDATE_COMMAND})"
    print_config_validation_failure
    return 1
}

# Print recent auth/CGI errors from Apache logs (AH01620, etc.).
apache_show_auth_errors() {
    _log=""
    _lines=""

    for _log in \
        /var/log/apache2/error_log \
        /var/log/httpd/error_log \
        /var/log/apache2/error.log \
        /var/log/httpd/error.log
    do
        if [ -r "$_log" ]; then
            _lines=$(grep -E 'AH016|AH01257|authn_file|auth_basic|Could not open password|cgi:error|cgid:error|Premature end|unable to connect to cgi daemon' \
                "$_log" 2>/dev/null | tail -n 8)
            if [ -n "$_lines" ]; then
                info "Recent Apache errors from ${_log}:"
                printf '%s\n' "$_lines" | sed 's/^/    /'
                return 0
            fi
        fi
    done

    if command -v journalctl >/dev/null 2>&1; then
        _lines=$(journalctl -u apache2 -u httpd -n 80 --no-pager 2>/dev/null \
            | grep -E 'AH016|AH01257|authn_file|auth_basic|Could not open password|cgi:error|cgid:error|Premature end|unable to connect to cgi daemon' \
            | tail -n 8)
        if [ -n "$_lines" ]; then
            info "Recent Apache errors from journal:"
            printf '%s\n' "$_lines" | sed 's/^/    /'
            return 0
        fi
    fi
    info "No AH016/auth lines found; check: journalctl -u apache2 -n 50 --no-pager"
    return 0
}

apache_collect_diagnostics() {
    if apache_is_suse; then
        log_msg "Apache/SUSE diagnostics begin"
        {
            printf '\n==== Apache/SUSE diagnostics ====\n'
            printf 'Command: %s -M\n' "$(apache_ctl_command_name)"
            apache_ctl -M 2>&1 || true
            printf '\nCommand: %s -S\n' "$(apache_ctl_command_name)"
            apache_ctl -S 2>&1 || true
            printf '\nCommand: %s configtest\n' "$(apache_ctl_command_name)"
            apache_ctl configtest 2>&1 || true
            printf '\nCommand: journalctl -u apache2 -n 100 --no-pager\n'
            if command -v journalctl >/dev/null 2>&1; then
                journalctl -u apache2 -n 100 --no-pager 2>&1 || true
            else
                printf 'journalctl not found\n'
            fi
            printf '\nCommand: firewall-cmd --list-services\n'
            if command -v firewall-cmd >/dev/null 2>&1; then
                firewall-cmd --list-services 2>&1 || true
            else
                printf 'firewall-cmd not found\n'
            fi
            printf '\nCommand: getenforce\n'
            if command -v getenforce >/dev/null 2>&1; then
                getenforce 2>&1 || true
            else
                printf 'getenforce not found\n'
            fi
            printf '\nCommand: sestatus\n'
            if command -v sestatus >/dev/null 2>&1; then
                sestatus 2>&1 || true
            else
                printf 'sestatus not found\n'
            fi
            printf '\nCommand: ls -ld %s\n' "$INSTALL_DIR"
            ls -ld "$INSTALL_DIR" 2>&1 || true
            printf '\nCommand: ls -ld %s/cgi-bin\n' "$INSTALL_DIR"
            ls -ld "$INSTALL_DIR/cgi-bin" 2>&1 || true
            printf '\nCommand: ls -l %s/cgi-bin\n' "$INSTALL_DIR"
            ls -l "$INSTALL_DIR/cgi-bin" 2>&1 || true
            printf '==== Apache/SUSE diagnostics end ====\n'
        } >> "$LOG_FILE" 2>&1
        log_msg "Apache/SUSE diagnostics written to log"
        return 0
    fi

    if apache_uses_debian_layout; then
        log_msg "Apache/Debian diagnostics begin"
        {
            printf '\n==== Apache/Debian diagnostics ====\n'
            printf 'Command: %s -M\n' "$(apache_ctl_command_name)"
            apache_ctl -M 2>&1 || true
            printf '\nCommand: %s -V | grep MPM\n' "$(apache_ctl_command_name)"
            apache_ctl -V 2>&1 | grep -i MPM || true
            if command -v a2query >/dev/null 2>&1; then
                printf '\nCommand: a2query -M\n'
                a2query -M 2>&1 || true
                printf '\nCommand: a2query -m cgi / cgid / rewrite\n'
                a2query -m cgi 2>&1 || true
                a2query -m cgid 2>&1 || true
                a2query -m rewrite 2>&1 || true
            fi
            printf '\nCommand: ls -ld /var/run/apache2\n'
            ls -ld /var/run/apache2 2>&1 || true
            printf '\nCommand: ls -la /var/run/apache2/\n'
            ls -la /var/run/apache2/ 2>&1 || true
            printf '\nCommand: tail -40 /var/log/apache2/error.log\n'
            if [ -r /var/log/apache2/error.log ]; then
                tail -40 /var/log/apache2/error.log 2>&1 || true
            else
                printf 'error.log not readable\n'
            fi
            printf '\nCommand: journalctl -u apache2 -n 50 --no-pager\n'
            if command -v journalctl >/dev/null 2>&1; then
                journalctl -u apache2 -n 50 --no-pager 2>&1 || true
            else
                printf 'journalctl not found\n'
            fi
            printf '==== Apache/Debian diagnostics end ====\n'
        } >> "${LOG_FILE:-/dev/null}" 2>&1
        log_msg "Apache/Debian diagnostics written to log"
    fi
    return 0
}

# User-facing CGI failure diagnostics (called from shared verify via backend_cgi_diagnostics).
apache_cgi_diagnostics() {
    _link="${APACHE_CGI_SYMLINK:-/srv/www/cgi-bin/glint}"
    _conf="${APACHE_CONF_D:-/etc/apache2/conf.d/glint-lite.conf}"
    _svc=$(apache_service_unit 2>/dev/null || printf 'apache2')

    if apache_is_suse; then
        if [ ! -L "$_link" ]; then
            warn "Missing SUSE CGI symlink: ${_link}"
            info "Remediation: ln -sf ${INSTALL_DIR}/cgi-bin ${_link}"
        elif [ ! -e "${_link}/dashboard.sh" ]; then
            warn "SUSE CGI symlink does not resolve to dashboard.sh"
            info "Remediation: ln -sf ${INSTALL_DIR}/cgi-bin ${_link}"
        fi
        if [ -f "$_conf" ] \
            && grep -Fq "${INSTALL_DIR}/cgi-bin/" "$_conf" 2>/dev/null \
            && ! grep -Fq '/srv/www/cgi-bin/glint' "$_conf" 2>/dev/null; then
            warn "Apache config points CGI directly at ${INSTALL_DIR}/cgi-bin (not allowed on SUSE)"
            info "Remediation: re-run install.sh to use /srv/www/cgi-bin/glint"
        fi
        if command -v journalctl >/dev/null 2>&1; then
            warn "Apache journal (recent):"
            journalctl -u apache2 -n 40 --no-pager 2>/dev/null | sed 's/^/    /' || true
        fi
    fi

    if apache_uses_debian_layout && ! apache_is_suse; then
        info "Apache MPM / CGI modules:"
        if command -v apache2ctl >/dev/null 2>&1; then
            apache2ctl -M 2>/dev/null | grep -E 'mpm_|cgi' | sed 's/^/    /' || true
        elif command -v a2query >/dev/null 2>&1; then
            a2query -M 2>/dev/null | sed 's/^/    MPM: /' || true
            a2query -m cgi 2>/dev/null | sed 's/^/    /' || true
            a2query -m cgid 2>/dev/null | sed 's/^/    /' || true
        fi
        if [ -d /var/run/apache2 ]; then
            info "Apache run directory (cgid ScriptSock):"
            ls -ld /var/run/apache2 2>/dev/null | sed 's/^/    /' || true
            ls -la /var/run/apache2/cgi* 2>/dev/null | sed 's/^/    /' || true
        fi
        if [ -r /var/log/apache2/error.log ]; then
            warn "Recent Apache error.log (cgi/cgid):"
            grep -E 'cgi|cgid|AH01257|Permission denied|ScriptSock' \
                /var/log/apache2/error.log 2>/dev/null | tail -n 12 \
                | sed 's/^/    /' || true
        fi
        info "Remediation if HTTP 503: $(platform_service_restart_hint "${_svc}")"
        info "  (mod_cgid does not start on reload alone)"
    fi

    if apache_uses_rhel_httpd; then
        info "RHEL httpd CGI modules:"
        if command -v httpd >/dev/null 2>&1; then
            httpd -M 2>/dev/null | grep -E 'mpm_|cgi' | sed 's/^/    /' || true
        fi
        info "Remediation: $(platform_service_restart_hint httpd)"
    fi
    return 0
}

# --- Service management (SUSE) ------------------------------------------------

apache_backend_enable_service() {
    _svc="apache2"

    if ! apache_is_suse; then
        return 0
    fi

    info "Enabling Apache service on boot"
    if ! platform_service_enable "$_svc"; then
        error "Failed to enable $_svc ($(platform_service_restart_hint "$_svc" | sed 's/restart/enable/'))"
        warn "Enable ${_svc} manually for your init system"
        return 1
    fi
    success "Apache enabled on boot"
    info "Starting Apache service"
    if ! platform_service_start "$_svc"; then
        error "Failed to start $_svc"
        info "Run: $(platform_service_restart_hint "$_svc")"
        return 1
    fi
    success "Apache active"
    log_msg "Apache service enabled: $_svc"
    return 0
}

# --- Firewall (SUSE / firewalld) ----------------------------------------------

apache_backend_configure_firewall() {
    _services=""

    if ! apache_is_suse; then
        return 0
    fi

    if [ "$(platform_service_init)" = "unknown" ]; then
        warn "Unknown init system; configure firewalld manually"
        return 0
    fi

    section "Firewall"

    if ! command -v firewall-cmd >/dev/null 2>&1; then
        if [ "$PKG_MANAGER" = "zypper" ]; then
            info "Installing firewalld via Zypper"
            if ! install_packages firewalld; then
                error "Failed to install firewalld"
                info "Run: zypper install firewalld"
                return 1
            fi
            success "firewalld installed"
        else
            error "firewall-cmd not found and no Zypper available"
            return 1
        fi
    fi

    info "Enabling firewalld"
    if ! platform_service_enable firewalld; then
        error "Failed to enable firewalld"
        return 1
    fi
    if ! platform_service_start firewalld; then
        error "Failed to start firewalld"
        info "Run: $(platform_service_restart_hint firewalld)"
        return 1
    fi
    success "firewalld active"

    info "Opening HTTP service permanently"
    if ! firewall-cmd --permanent --add-service=http >/dev/null 2>&1; then
        error "Failed to add HTTP service to firewalld"
        info "Run: firewall-cmd --permanent --add-service=http"
        return 1
    fi
    if ! firewall-cmd --reload >/dev/null 2>&1; then
        error "Failed to reload firewalld"
        info "Run: firewall-cmd --reload"
        return 1
    fi

    _services=$(firewall-cmd --list-services 2>/dev/null || true)
    info "firewall-cmd --list-services: ${_services:-<none>}"

    case "$_services" in
        *http*)
            success "HTTP service open in firewalld"
            ;;
        *)
            error "HTTP service not listed in firewalld after configuration"
            info "Run: firewall-cmd --permanent --add-service=http && firewall-cmd --reload"
            return 1
            ;;
    esac

    log_msg "Firewalld configured; services: $_services"
    return 0
}

# --- Verification (SUSE install-time) -------------------------------------------

apache_backend_verify_pre_reload() {
    if ! apache_is_suse; then
        return 0
    fi

    if ! rpm -q apache2 >/dev/null 2>&1; then
        error "apache2 package not installed (rpm -q apache2)"
        apache_collect_diagnostics
        return 1
    fi
    success "apache2 package installed"

    if ! apache_run_configtest; then
        apache_collect_diagnostics
        return 1
    fi

    return 0
}

apache_backend_verify_post_reload() {
    _svc="apache2"
    _services=""

    if ! apache_is_suse; then
        return 0
    fi

    if ! platform_service_is_active "$_svc"; then
        error "Apache is not running"
        info "Run: $(platform_service_restart_hint "$_svc")"
        apache_collect_diagnostics
        return 1
    fi
    success "Apache running"

    if ! apache_verify_required_modules; then
        apache_collect_diagnostics
        return 1
    fi

    if ! apache_run_configtest; then
        apache_collect_diagnostics
        return 1
    fi

    if command -v firewall-cmd >/dev/null 2>&1 \
        && firewall-cmd --state >/dev/null 2>&1; then
        _services=$(firewall-cmd --list-services 2>/dev/null || true)
        case "$_services" in
            *http*) success "HTTP allowed in firewalld" ;;
            *)
                error "HTTP not allowed in firewalld"
                info "Run: firewall-cmd --permanent --add-service=http && firewall-cmd --reload"
                apache_collect_diagnostics
                return 1
                ;;
        esac
    fi

    if ! apache_validate_app_loaded; then
        apache_collect_diagnostics
        return 1
    fi

    if ! apache_backend_verify_cgi_http; then
        return 1
    fi

    return 0
}

# Preferred Apache process user for this layout (empty if no preference).
apache_detect_web_user() {
    if apache_is_suse; then
        if id wwwrun >/dev/null 2>&1; then
            printf '%s' wwwrun
            return 0
        fi
        if id apache >/dev/null 2>&1; then
            printf '%s' apache
            return 0
        fi
        printf '%s' wwwrun
        return 0
    fi
    if id www-data >/dev/null 2>&1; then
        printf '%s' www-data
        return 0
    fi
    if id apache >/dev/null 2>&1; then
        printf '%s' apache
        return 0
    fi
    return 1
}

# Dry-run path hints for shared backend_dry_run_configs.
apache_backend_dry_run_configs() {
    if apache_uses_debian_layout; then
        info "Would write: $APACHE_CONF_AVAILABLE"
        info "Would enable: $APACHE_CONF_ENABLED"
    elif apache_is_suse; then
        info "Would write: $APACHE_CONF_D (SUSE template)"
        info "Would create CGI symlink: $APACHE_CGI_SYMLINK"
        info "Would configure modules per SUSE version"
        info "Would install/configure firewalld and open HTTP"
    elif [ -d /etc/apache2 ]; then
        info "Would write: $APACHE_CONF_D"
    else
        info "Would write: $HTTPD_CONF"
    fi
    return 0
}

# Strict firewall verify when this layout requires firewalld HTTP.
# Prints subsection items via shared verify helpers when available.
# Returns 0 OK/N/A, 1 fail. Soft advisory layouts return 0 after warnings.
apache_backend_verify_firewall() {
    _services=""
    _strict=0

    if apache_is_suse; then
        _strict=1
    fi

    if ! command -v firewall-cmd >/dev/null 2>&1; then
        return 0
    fi
    if ! firewall-cmd --state >/dev/null 2>&1; then
        if [ "$_strict" -eq 1 ]; then
            if type _verify_subsection >/dev/null 2>&1; then
                _verify_subsection "Firewall" "---------"
                _verify_cfg_item "firewalld running" 1
            fi
            return 1
        fi
        return 0
    fi

    if type _verify_subsection >/dev/null 2>&1; then
        _verify_subsection "Firewall" "---------"
    fi
    _services=$(firewall-cmd --list-services 2>/dev/null || true)
    info "firewall-cmd --list-services: ${_services:-<none>}"

    case "$_services" in
        *http*)
            if [ "$_strict" -eq 1 ] && type _verify_cfg_item >/dev/null 2>&1; then
                _verify_cfg_item "HTTP service allowed (firewalld)" 0
            else
                success "HTTP service is open in firewalld"
            fi
            ;;
        *)
            if [ "$_strict" -eq 1 ]; then
                if type _verify_cfg_item >/dev/null 2>&1; then
                    _verify_cfg_item "HTTP service allowed (firewalld)" 1
                else
                    error "HTTP service is not open in firewalld"
                fi
                info "Remediation: sudo firewall-cmd --permanent --add-service=http && sudo firewall-cmd --reload"
                return 1
            fi
            warn "HTTP service is not open in firewalld"
            info "Remediation: sudo firewall-cmd --permanent --add-service=http && sudo firewall-cmd --reload"
            ;;
    esac

    case "$_services" in
        *https*)
            success "HTTPS service is open in firewalld"
            ;;
        *)
            warn "HTTPS service is not open in firewalld"
            info "Remediation: sudo firewall-cmd --permanent --add-service=https && sudo firewall-cmd --reload"
            ;;
    esac
    return 0
}

# Extra HTTP status remediation lines (layout-specific).
apache_http_status_hints() {
    _code=$1
    case "$_code" in
        403)
            info "  - CGI symlink: ${APACHE_CGI_SYMLINK:-/srv/www/cgi-bin/glint}"
            if apache_is_suse; then
                info "  - ScriptAlias must target ${APACHE_CGI_SYMLINK:-/srv/www/cgi-bin/glint}/ on this layout"
            fi
            ;;
        503)
            info "  - CGI daemon (cgid): $(platform_service_restart_hint "$(apache_service_unit 2>/dev/null || printf 'apache2')")"
            info "  - Loaded modules: apache2ctl -M | grep -E 'mpm_|cgi'"
            info "  - ScriptSock dir writable by web user: ls -ld /var/run/apache2 /run/httpd 2>/dev/null"
            info "  - Error log: check Apache error_log / error.log"
            ;;
    esac
    return 0
}
