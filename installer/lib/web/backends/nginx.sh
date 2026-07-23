# Glint Lite installer — Nginx-specific configuration.

NGINX_SNIPPET_DEBIAN="/etc/nginx/snippets/glint-lite.conf"
NGINX_SNIPPET_RHEL="/etc/nginx/default.d/glint-lite.conf"
NGINX_SNIPPET="$NGINX_SNIPPET_DEBIAN"
NGINX_INCLUDE_DIRECTIVE="include /etc/nginx/snippets/glint-lite.conf;"
NGINX_LEGACY_CONF="/etc/nginx/conf.d/glint-lite.conf"
NGINX_SITE_CONF=""
NGINX_SITE_BACKUP=""
NGINX_INCLUDE_ADDED=0
NGINX_BACKUP_DIR=""
NGINX_LAYOUT=""

# RHEL/CentOS/Rocky/Alma: default server lives in nginx.conf and already
# includes /etc/nginx/default.d/*.conf — drop the snippet there (no inject).
nginx_uses_rhel_default_d() {
    [ -d /etc/nginx/default.d ] || return 1
    [ -f /etc/nginx/nginx.conf ] || return 1
    grep -Eq 'include[[:space:]].*default\.d/' /etc/nginx/nginx.conf 2>/dev/null \
        || return 1
    # Prefer default.d when there is no Debian-style sites-enabled default.
    if [ -f /etc/nginx/sites-enabled/default ] \
        || [ -L /etc/nginx/sites-enabled/default ]; then
        return 1
    fi
    return 0
}

nginx_detect_layout() {
    if nginx_uses_rhel_default_d; then
        NGINX_LAYOUT="rhel-default-d"
        NGINX_SNIPPET="$NGINX_SNIPPET_RHEL"
    else
        NGINX_LAYOUT="debian-snippets"
        NGINX_SNIPPET="$NGINX_SNIPPET_DEBIAN"
    fi
    log_msg "Nginx layout: $NGINX_LAYOUT (snippet=$NGINX_SNIPPET)"
}

# Resolve symlinks so we edit the real file (sites-available) and keep the
# sites-enabled symlink packaging expects.
nginx_resolve_conf_path() {
    _nrcp=$1
    _nrcp_real=""

    [ -n "$_nrcp" ] || return 1
    if [ -L "$_nrcp" ]; then
        # Prefer plain readlink for absolute targets (avoids macOS /var vs
        # /private/var canonicalization mismatches in tests; fine on Linux).
        _nrcp_real=$(readlink "$_nrcp" 2>/dev/null || true)
        case "$_nrcp_real" in
            /*)
                if [ -f "$_nrcp_real" ]; then
                    printf '%s\n' "$_nrcp_real"
                    return 0
                fi
                ;;
            '')
                ;;
            *)
                _nrcp_real="$(CDPATH= cd -P -- "$(dirname "$_nrcp")" 2>/dev/null && pwd)/${_nrcp_real}"
                if [ -f "$_nrcp_real" ]; then
                    printf '%s\n' "$_nrcp_real"
                    return 0
                fi
                ;;
        esac
        if command -v readlink >/dev/null 2>&1; then
            _nrcp_real=$(readlink -f "$_nrcp" 2>/dev/null || true)
            if [ -n "$_nrcp_real" ] && [ -f "$_nrcp_real" ]; then
                printf '%s\n' "$_nrcp_real"
                return 0
            fi
        fi
    fi
    printf '%s\n' "$_nrcp"
}

# True when a site file looks like the port-80 default_server.
nginx_site_is_http_default() {
    _nsid=$1

    [ -f "$_nsid" ] || return 1
    # Active (non-comment) listen …80…default_server or listen …default_server…80
    grep -Eq '^[[:space:]]*listen[[:space:]]+[^#;]*80[^#;]*default_server' \
        "$_nsid" 2>/dev/null \
        || grep -Eq '^[[:space:]]*listen[[:space:]]+[^#;]*default_server[^#;]*80' \
            "$_nsid" 2>/dev/null
}

# Debian/Ubuntu: stock postinst creates sites-enabled/default → sites-available.
# Reinstalls/upgrades sometimes leave sites-enabled empty — then Glint injects
# nowhere useful and /glint/ 404s while nginx -t still passes.
nginx_ensure_debian_default_site() {
    _avail="/etc/nginx/sites-available/default"
    _enabled="/etc/nginx/sites-enabled/default"

    mkdir -p /etc/nginx/sites-available /etc/nginx/sites-enabled \
        /etc/nginx/snippets 2>/dev/null || return 1

    if [ ! -f "$_avail" ]; then
        cat > "$_avail" <<'EOF'
# Glint Lite — minimal default site (stock sites-available/default was missing)
server {
	listen 80 default_server;
	listen [::]:80 default_server;
	server_name _;
	root /var/www/html;
	index index.html index.htm;
	location / {
		try_files $uri $uri/ =404;
	}
}
EOF
        log_msg "Created minimal nginx default site: $_avail"
    fi

    if [ -L "$_enabled" ] && [ ! -e "$_enabled" ]; then
        rm -f "$_enabled" 2>/dev/null || true
    fi

    if [ ! -e "$_enabled" ]; then
        ln -sf /etc/nginx/sites-available/default "$_enabled" 2>/dev/null \
            || ln -sf ../sites-available/default "$_enabled" 2>/dev/null \
            || return 1
        log_msg "Enabled nginx default site: $_enabled"
    fi
    return 0
}

# Paths nginx actually loads on Debian/Ubuntu (not sites-available alone).
nginx_loaded_site_candidates() {
    _nlc=""

    for _nlc in /etc/nginx/sites-enabled/* \
        /etc/nginx/conf.d/*.conf \
        /etc/nginx/http.d/*.conf; do
        [ -f "$_nlc" ] || [ -L "$_nlc" ] || continue
        # Skip broken symlinks
        [ -e "$_nlc" ] || continue
        printf '%s\n' "$_nlc"
    done
    if [ -f /etc/nginx/nginx.conf ]; then
        printf '%s\n' /etc/nginx/nginx.conf
    fi
}

nginx_backup_dir() {
    if [ -n "$NGINX_BACKUP_DIR" ] && [ -d "$NGINX_BACKUP_DIR" ]; then
        printf '%s' "$NGINX_BACKUP_DIR"
        return 0
    fi

    if mkdir -p /var/backups/glint-lite 2>/dev/null; then
        NGINX_BACKUP_DIR="/var/backups/glint-lite"
        printf '%s' "$NGINX_BACKUP_DIR"
        return 0
    fi

    if mkdir -p "${INSTALL_DIR}/backups" 2>/dev/null; then
        NGINX_BACKUP_DIR="${INSTALL_DIR}/backups"
        printf '%s' "$NGINX_BACKUP_DIR"
        return 0
    fi

    mkdir -p /tmp/glint-lite 2>/dev/null || true
    NGINX_BACKUP_DIR="/tmp/glint-lite"
    printf '%s' "$NGINX_BACKUP_DIR"
}

nginx_backup_file_external() {
    _src=$1
    _dest=""
    _dir=""
    _base=""
    _ts=""

    [ -f "$_src" ] || return 1
    _dir=$(nginx_backup_dir)
    _base=$(basename "$_src")
    _ts=$(date '+%Y%m%d-%H%M' 2>/dev/null || printf 'unknown')
    _dest="${_dir}/${_base}.${_ts}.bak"
    cp "$_src" "$_dest" 2>/dev/null || return 1
    log_msg "Nginx configuration backed up: $_src -> $_dest"
    printf '%s' "$_dest"
}

nginx_work_file() {
    _prefix=$1
    _dir=""

    _dir=$(nginx_backup_dir)
    mkdir -p "$_dir" 2>/dev/null || return 1
    mktemp "${_dir}/${_prefix}.XXXXXX" 2>/dev/null
}

nginx_cleanup_config_dirs() {
    _dir=""
    _file=""
    _base=""

    for _dir in /etc/nginx/sites-enabled /etc/nginx/conf.d /etc/nginx/http.d \
        /etc/nginx/default.d /etc/nginx/snippets; do
        [ -d "$_dir" ] || continue
        for _file in "$_dir"/*; do
            [ -e "$_file" ] || continue
            _base=$(basename "$_file")
            case "$_base" in
                *.bak|*.backup|*.tmp|*.orig|*.glint-backup*|*.glint-inject*|*.glint-rollback*|*.glint-uninstall*|*.render.*)
                    rm -f "$_file" 2>/dev/null || true
                    log_msg "Removed stray nginx installer file: $_file"
                    ;;
            esac
        done
    done
}

# EPEL README.SELinux: label fcgiwrap runtime dir so nginx (httpd_t) can
# connect. Without httpd_var_run_t, CGI returns HTTP 502 under Enforcing.
nginx_prepare_fcgiwrap_selinux() {
    if ! command -v selinuxenabled >/dev/null 2>&1 || ! selinuxenabled; then
        return 0
    fi

    if command -v semanage >/dev/null 2>&1; then
        for _pat in '/run/fcgiwrap(/.*)?' '/var/run/fcgiwrap(/.*)?'; do
            if semanage fcontext -l 2>/dev/null | grep -F "$_pat" >/dev/null 2>&1; then
                semanage fcontext -m -t httpd_var_run_t "$_pat" >/dev/null 2>&1 || true
            else
                semanage fcontext -a -t httpd_var_run_t "$_pat" >/dev/null 2>&1 || true
            fi
        done
        log_msg "SELinux fcontext for /run/fcgiwrap: httpd_var_run_t"
    fi

    if command -v restorecon >/dev/null 2>&1; then
        restorecon -Rv /run/fcgiwrap /var/run/fcgiwrap >/dev/null 2>&1 || true
    fi

    # Peer domain for EPEL fcgiwrap@user is unconfined_service_t; stock policy
    # often denies httpd_t connectto. Prefer upgraded glint_lite; else install
    # a tiny companion module so Nginx CGI works without a full policy rebuild.
    nginx_ensure_fcgiwrap_connectto_policy || true
    return 0
}

# Allow httpd_t → unconfined_service_t unix connectto (Nginx → fcgiwrap).
# Idempotent: skips if glint_lite already grants it or module is loaded.
nginx_ensure_fcgiwrap_connectto_policy() {
    _te=""
    _mod=""
    _pp=""
    _tmpdir=""

    if ! command -v selinuxenabled >/dev/null 2>&1 || ! selinuxenabled; then
        return 0
    fi
    if ! command -v checkmodule >/dev/null 2>&1 \
        || ! command -v semodule_package >/dev/null 2>&1 \
        || ! command -v semodule >/dev/null 2>&1; then
        return 0
    fi

    # Already covered by glint_lite ≥1.2 or a prior companion install.
    if sesearch -A -s httpd_t -t unconfined_service_t -c unix_stream_socket \
        -p connectto 2>/dev/null | grep -q allow; then
        log_msg "SELinux already allows httpd_t connectto unconfined_service_t"
        return 0
    fi

    _tmpdir=$(mktemp -d /tmp/glint-nginx-fcgi.XXXXXX 2>/dev/null) || return 1
    _te="${_tmpdir}/glint_nginx_fcgi.te"
    _mod="${_tmpdir}/glint_nginx_fcgi.mod"
    _pp="${_tmpdir}/glint_nginx_fcgi.pp"

    cat > "$_te" <<'EOF'
module glint_nginx_fcgi 1.0;

require {
    type httpd_t;
    type unconfined_service_t;
    class unix_stream_socket connectto;
}

allow httpd_t unconfined_service_t:unix_stream_socket connectto;
EOF

    if checkmodule -M -m -o "$_mod" "$_te" >/dev/null 2>&1 \
        && semodule_package -o "$_pp" -m "$_mod" >/dev/null 2>&1 \
        && semodule -i "$_pp" >/dev/null 2>&1; then
        log_msg "Installed SELinux module glint_nginx_fcgi (nginx→fcgiwrap)"
        rm -rf "$_tmpdir" 2>/dev/null || true
        return 0
    fi

    log_msg "Unable to install glint_nginx_fcgi SELinux module"
    rm -rf "$_tmpdir" 2>/dev/null || true
    return 1
}

# Temp files from mktemp are mode 0600 and often carry a non-httpd SELinux
# label. After install into /etc/nginx, fix DAC + restorecon so confined
# nginx -t (ExecStartPre) can open the file.
nginx_finalize_config_file() {
    _file=$1

    [ -n "$_file" ] && [ -f "$_file" ] || return 1
    chmod 644 "$_file" 2>/dev/null || true
    if command -v restorecon >/dev/null 2>&1; then
        restorecon -F "$_file" 2>/dev/null || true
        restorecon -F "$(dirname "$_file")" 2>/dev/null || true
    elif command -v chcon >/dev/null 2>&1; then
        chcon -t httpd_config_t "$_file" 2>/dev/null || true
    fi
    log_msg "Finalized nginx config permissions/context: $_file"
    return 0
}

nginx_run_config_test() {
    _rc=0

    nginx_cleanup_config_dirs
    if ! command -v nginx >/dev/null 2>&1; then
        return 1
    fi
    GLINT_VALIDATE_COMMAND='nginx -t'
    GLINT_VALIDATE_OUTPUT=$(nginx -t 2>&1) || _rc=$?
    return "$_rc"
}

nginx_find_site_with_include() {
    _file=""
    _resolved=""

    # Only treat includes in files nginx actually loads as "enabled".
    # sites-available alone is not loaded unless symlinked from sites-enabled.
    while IFS= read -r _file; do
        [ -n "$_file" ] || continue
        _resolved=$(nginx_resolve_conf_path "$_file")
        if grep -Fq "$NGINX_INCLUDE_DIRECTIVE" "$_resolved" 2>/dev/null \
            || grep -Fq "$NGINX_INCLUDE_DIRECTIVE" "$_file" 2>/dev/null; then
            printf '%s' "$_resolved"
            return 0
        fi
    done <<EOF
$(nginx_loaded_site_candidates)
EOF
    return 1
}

nginx_find_server_block() {
    _file=""
    _resolved=""

    if nginx_find_site_with_include >/dev/null 2>&1; then
        nginx_find_site_with_include
        return 0
    fi

    # Debian/Ubuntu: make sure the stock default site is enabled first.
    if [ "${NGINX_LAYOUT:-}" = "debian-snippets" ] \
        || ! nginx_uses_rhel_default_d; then
        nginx_ensure_debian_default_site || true
    fi

    # Prefer the port-80 default_server among loaded sites (conf.d first in
    # nginx.conf, so a conf.d default_server wins over sites-enabled).
    for _file in /etc/nginx/conf.d/*.conf /etc/nginx/http.d/*.conf \
        /etc/nginx/sites-enabled/*; do
        [ -f "$_file" ] || [ -L "$_file" ] || continue
        [ -e "$_file" ] || continue
        if nginx_site_is_http_default "$_file"; then
            nginx_resolve_conf_path "$_file"
            return 0
        fi
    done

    if [ -f /etc/nginx/sites-enabled/default ] \
        || [ -L /etc/nginx/sites-enabled/default ]; then
        if [ -e /etc/nginx/sites-enabled/default ]; then
            nginx_resolve_conf_path /etc/nginx/sites-enabled/default
            return 0
        fi
    fi

    if [ -d /etc/nginx/sites-enabled ]; then
        for _file in /etc/nginx/sites-enabled/*; do
            [ -f "$_file" ] || [ -L "$_file" ] || continue
            [ -e "$_file" ] || continue
            _resolved=$(nginx_resolve_conf_path "$_file")
            if grep -q 'server[[:space:]]*{' "$_resolved" 2>/dev/null; then
                printf '%s' "$_resolved"
                return 0
            fi
        done
    fi

    for _file in /etc/nginx/conf.d/*.conf /etc/nginx/http.d/*.conf; do
        [ -f "$_file" ] || continue
        if grep -q 'server[[:space:]]*{' "$_file" 2>/dev/null; then
            printf '%s' "$_file"
            return 0
        fi
    done

    # RHEL-family: the only server{} is often inside nginx.conf itself.
    if [ -f /etc/nginx/nginx.conf ] \
        && grep -q 'server[[:space:]]*{' /etc/nginx/nginx.conf 2>/dev/null; then
        printf '%s' '/etc/nginx/nginx.conf'
        return 0
    fi

    error "Unable to find an nginx server block"
    info "Expected sites-enabled/*, conf.d/*.conf, or a server{} in nginx.conf"
    return 1
}

nginx_site_has_include() {
    _site=$1
    grep -Fq "$NGINX_INCLUDE_DIRECTIVE" "$_site" 2>/dev/null
}

nginx_remove_legacy_conf_d() {
    if [ ! -f "$NGINX_LEGACY_CONF" ]; then
        return 0
    fi
    rm -f "$NGINX_LEGACY_CONF" 2>/dev/null || true
    log_msg "Removed legacy nginx conf.d configuration: $NGINX_LEGACY_CONF"
    return 0
}

nginx_write_site_with_include() {
    _site=$1
    _tmp=$2

    # Only match active server { blocks — not commented #server { examples.
    awk '
BEGIN { in_server=0; depth=0; inserted=0 }
/^[[:space:]]*server[[:space:]]*\{/ {
    if (!inserted) {
        in_server=1
        depth=0
    }
}
{
    if (in_server) {
        line = $0
        opens = 0
        closes = 0
        tmp = line
        while (match(tmp, /\{/)) {
            opens++
            tmp = substr(tmp, RSTART + RLENGTH)
        }
        tmp = line
        while (match(tmp, /\}/)) {
            closes++
            tmp = substr(tmp, RSTART + RLENGTH)
        }
        depth = depth + opens - closes
        if (depth == 0 && closes > 0) {
            print "    # Glint Lite (managed by install.sh)"
            print "    include /etc/nginx/snippets/glint-lite.conf;"
            in_server = 0
            inserted = 1
        }
    }
    print $0
}
' "$_site" > "$_tmp"
}

nginx_inject_site_include() {
    _site=$1
    _tmp=""
    _backup=""

    _site=$(nginx_resolve_conf_path "$_site")
    [ -f "$_site" ] || {
        error "Nginx site file missing: $_site"
        return 1
    }

    if nginx_site_has_include "$_site"; then
        NGINX_INCLUDE_ADDED=0
        log_msg "Nginx site include already present: $_site"
        return 0
    fi

    _tmp=$(nginx_work_file "glint-site.inject") || {
        error "Unable to create temporary nginx site file"
        return 1
    }

    if ! nginx_write_site_with_include "$_site" "$_tmp"; then
        rm -f "$_tmp" 2>/dev/null || true
        error "Unable to prepare nginx site configuration: $_site"
        return 1
    fi

    if cmp -s "$_tmp" "$_site" 2>/dev/null; then
        rm -f "$_tmp" 2>/dev/null || true
        # awk produced no change — include was not inserted (silent success was a bug).
        if ! nginx_site_has_include "$_site"; then
            error "Unable to inject Glint include into $_site"
            info "No server { } block was updated; check the site configuration syntax."
            return 1
        fi
        NGINX_INCLUDE_ADDED=0
        return 0
    fi

    if ! grep -Fq "$NGINX_INCLUDE_DIRECTIVE" "$_tmp" 2>/dev/null; then
        rm -f "$_tmp" 2>/dev/null || true
        error "Prepared nginx site is missing Glint include: $_site"
        return 1
    fi

    _backup=$(nginx_backup_file_external "$_site") || {
        rm -f "$_tmp" 2>/dev/null || true
        error "Unable to back up nginx site configuration: $_site"
        return 1
    }
    NGINX_SITE_BACKUP="$_backup"

    # Prefer install(1) / cp onto the real file so a sites-enabled symlink is
    # preserved (mv onto a symlink replaces the link with a regular file).
    if command -v install >/dev/null 2>&1; then
        if ! install -m 644 "$_tmp" "$_site"; then
            rm -f "$_tmp" 2>/dev/null || true
            error "Unable to update nginx site configuration: $_site"
            return 1
        fi
        rm -f "$_tmp" 2>/dev/null || true
    else
        if ! cp "$_tmp" "$_site"; then
            rm -f "$_tmp" 2>/dev/null || true
            error "Unable to update nginx site configuration: $_site"
            return 1
        fi
        rm -f "$_tmp" 2>/dev/null || true
    fi

    if nginx_run_config_test; then
        NGINX_INCLUDE_ADDED=1
        log_msg "Injected Glint include into $_site"
        return 0
    fi

    if [ -n "$NGINX_SITE_BACKUP" ] && [ -f "$NGINX_SITE_BACKUP" ]; then
        cp "$NGINX_SITE_BACKUP" "$_site" 2>/dev/null || true
    fi
    ws_extract_validate_diagnostics "$GLINT_VALIDATE_OUTPUT"
    print_config_validation_failure
    info "Original configuration restored."
    log_msg "Nginx site configuration restored from backup after nginx -t failure"
    NGINX_INCLUDE_ADDED=0
    return 1
}

nginx_rollback_site_include() {
    _tmp=""

    if [ -z "$NGINX_SITE_CONF" ] || [ ! -f "$NGINX_SITE_CONF" ]; then
        return 0
    fi

    if [ -n "$NGINX_SITE_BACKUP" ] && [ -f "$NGINX_SITE_BACKUP" ]; then
        cp "$NGINX_SITE_BACKUP" "$NGINX_SITE_CONF" 2>/dev/null || true
        log_msg "Nginx site configuration rolled back from $NGINX_SITE_BACKUP"
        return 0
    fi

    if [ "${NGINX_INCLUDE_ADDED:-0}" -eq 1 ]; then
        _tmp=$(nginx_work_file "glint-site.rollback") || return 1
        sed \
            -e '/# Glint Lite (managed by install.sh)/d' \
            -e '\|include /etc/nginx/snippets/glint-lite.conf;|d' \
            "$NGINX_SITE_CONF" > "$_tmp" 2>/dev/null \
            && mv "$_tmp" "$NGINX_SITE_CONF"
        log_msg "Removed Glint include from $NGINX_SITE_CONF"
    fi
}

rollback_nginx_config() {
    rollback_install_config "$NGINX_SNIPPET" 1
    # Also clear the alternate layout path if present.
    if [ "$NGINX_SNIPPET" = "$NGINX_SNIPPET_RHEL" ]; then
        rm -f "$NGINX_SNIPPET_DEBIAN" 2>/dev/null || true
    else
        rm -f "$NGINX_SNIPPET_RHEL" 2>/dev/null || true
    fi
    nginx_rollback_site_include
    return 0
}

nginx_verify_snippet_installed() {
    if [ ! -f "$NGINX_SNIPPET" ]; then
        error "Nginx snippet missing: $NGINX_SNIPPET"
        return 1
    fi
    if ! grep -Fq '/glint/' "$NGINX_SNIPPET" 2>/dev/null; then
        error "Nginx snippet does not include Glint routing"
        return 1
    fi
    return 0
}

nginx_verify_site_include() {
    _site=""

    # RHEL default.d is already included from nginx.conf — no inject needed.
    if [ "${NGINX_LAYOUT:-}" = "rhel-default-d" ] \
        || nginx_uses_rhel_default_d; then
        if [ -f "$NGINX_SNIPPET_RHEL" ] && grep -Fq '/glint/' "$NGINX_SNIPPET_RHEL"; then
            NGINX_SNIPPET="$NGINX_SNIPPET_RHEL"
            NGINX_SITE_CONF="/etc/nginx/nginx.conf"
            return 0
        fi
        error "Glint nginx config missing from /etc/nginx/default.d/"
        return 1
    fi

    _site=$(nginx_find_site_with_include 2>/dev/null) || _site=""
    if [ -z "$_site" ]; then
        # Fall back to the site we just edited (must still be a loaded path).
        if [ -n "${NGINX_SITE_CONF:-}" ] && [ -f "$NGINX_SITE_CONF" ] \
            && nginx_site_has_include "$NGINX_SITE_CONF"; then
            _site="$NGINX_SITE_CONF"
        fi
    fi
    if [ -z "$_site" ] || [ ! -f "$_site" ]; then
        error "Glint nginx include is not present in any loaded server block"
        info "Expected include in sites-enabled/* or conf.d/*.conf (not sites-available alone)"
        return 1
    fi
    if ! nginx_site_has_include "$_site"; then
        error "Glint nginx include missing from $_site"
        return 1
    fi
    NGINX_SITE_CONF="$_site"
    return 0
}

_audit_nginx_enabled() {
    if nginx_verify_site_include; then
        _audit_print "Configuration enabled" 0
        _audit_print "Symlink verified" 0
        return 0
    fi
    _audit_print "Configuration enabled" 1
    _audit_print "Symlink verified" 1
    return 1
}

nginx_effective_has_glint() {
    if ! command -v nginx >/dev/null 2>&1; then
        return 1
    fi
    if nginx -T 2>/dev/null | grep -Eq 'location[[:space:]]+.*/glint'; then
        return 0
    fi
    if nginx -T 2>/dev/null | grep -Fq '/glint/'; then
        return 0
    fi
    return 1
}

nginx_validate_app_loaded() {
    if ! nginx_verify_snippet_installed; then
        return 1
    fi
    if ! nginx_verify_site_include; then
        return 1
    fi
    # Require effective config — snippet on disk alone previously false-passed
    # Ubuntu installs where the include never landed in a loaded server block.
    if nginx_effective_has_glint; then
        return 0
    fi
    error "Nginx effective configuration does not include Glint routing"
    info "Run: nginx -T 2>/dev/null | grep glint"
    info "Remediation: ensure sites-enabled/default is enabled and re-run install.sh"
    return 1
}

detect_fcgiwrap_socket() {
    _sock=""
    _candidate=""
    _user="${WEB_USER:-nginx}"

    # Prefer live sockets (EPEL uses /run/fcgiwrap/fcgiwrap-<user>.sock).
    for _candidate in \
        "/run/fcgiwrap/fcgiwrap-${_user}.sock" \
        "/var/run/fcgiwrap/fcgiwrap-${_user}.sock" \
        /run/fcgiwrap/fcgiwrap.sock \
        /var/run/fcgiwrap/fcgiwrap.sock \
        /var/run/fcgiwrap.socket \
        /run/fcgiwrap.socket; do
        if [ -S "$_candidate" ] 2>/dev/null; then
            printf '%s' "$_candidate"
            return 0
        fi
    done
    if [ -f /etc/conf.d/fcgiwrap ]; then
        _sock=$(grep -E '^FCGIWRAP_SOCKET=' /etc/conf.d/fcgiwrap 2>/dev/null \
            | head -1 | cut -d= -f2- | tr -d '"')
        if [ -n "$_sock" ]; then
            printf '%s' "$_sock"
            return 0
        fi
    fi
    # EPEL template unit default when socket is not up yet.
    if [ -f /usr/lib/systemd/system/fcgiwrap@.socket ] \
        || [ -f /lib/systemd/system/fcgiwrap@.socket ]; then
        printf '/run/fcgiwrap/fcgiwrap-%s.sock' "$_user"
        return 0
    fi
    printf '/var/run/fcgiwrap.socket'
}

# Rewrite fcgiwrap socket path in a rendered snippet.
# Never use a caller-visible temp name (_tmp): POSIX sh has no locals, and an
# earlier bug clobbered configure_nginx's path then deleted the .fcgi sidecar.
nginx_adjust_fcgiwrap_socket() {
    _ng_fcgi_file=$1
    _ng_fcgi_sock=""
    _ng_fcgi_out=""

    [ -f "$_ng_fcgi_file" ] || return 0
    _ng_fcgi_sock=$(detect_fcgiwrap_socket)
    _ng_fcgi_out=$(mktemp "${_ng_fcgi_file}.XXXXXX" 2>/dev/null) || {
        error "Unable to create temp file for fcgiwrap socket rewrite"
        return 1
    }
    # Replace any unix:…fcgiwrap… socket form with the detected path.
    if ! sed -E \
        -e "s|unix:/var/run/fcgiwrap\\.socket|unix:${_ng_fcgi_sock}|g" \
        -e "s|unix:/run/fcgiwrap[^;[:space:]]*|unix:${_ng_fcgi_sock}|g" \
        -e "s|unix:/var/run/fcgiwrap[^;[:space:]]*|unix:${_ng_fcgi_sock}|g" \
        "$_ng_fcgi_file" > "$_ng_fcgi_out"; then
        rm -f "$_ng_fcgi_out" 2>/dev/null || true
        return 1
    fi
    if ! cat "$_ng_fcgi_out" > "$_ng_fcgi_file"; then
        rm -f "$_ng_fcgi_out" 2>/dev/null || true
        return 1
    fi
    rm -f "$_ng_fcgi_out" 2>/dev/null || true
    log_msg "Nginx fcgiwrap socket set to: $_ng_fcgi_sock"
    return 0
}

configure_nginx() {
    _site=""
    # Dedicated name — never _tmp (shared across sourced helpers).
    _snippet_render=""

    load_install_config
    NGINX_SITE_CONF=""
    NGINX_SITE_BACKUP=""
    NGINX_INCLUDE_ADDED=0

    nginx_cleanup_config_dirs
    nginx_detect_layout

    nginx_remove_legacy_conf_d

    _snippet_render=$(nginx_work_file "glint-snippet.render") || {
        error "Unable to create temporary nginx snippet file"
        return 1
    }
    GLINT_TEMPLATE_RENDERED=0
    if ! render_template \
        "${INSTALLER_DIR}/templates/nginx/glint-lite.conf.in" "$_snippet_render"; then
        rm -f "$_snippet_render" 2>/dev/null || true
        return 1
    fi
    GLINT_TEMPLATE_RENDERED=1
    if ! nginx_adjust_fcgiwrap_socket "$_snippet_render"; then
        rm -f "$_snippet_render" 2>/dev/null || true
        error "Failed to set fcgiwrap socket in nginx snippet"
        return 1
    fi
    if [ ! -f "$_snippet_render" ]; then
        error "Nginx snippet render missing after fcgiwrap adjust: $_snippet_render"
        return 1
    fi

    if ! install_config "$NGINX_SNIPPET" "$_snippet_render" 1; then
        rm -f "$_snippet_render" 2>/dev/null || true
        return 1
    fi
    nginx_finalize_config_file "$NGINX_SNIPPET" || true

    if [ "$NGINX_LAYOUT" = "rhel-default-d" ]; then
        # Already pulled in via include /etc/nginx/default.d/*.conf
        NGINX_SITE_CONF="/etc/nginx/nginx.conf"
        NGINX_INCLUDE_ADDED=0
        log_msg "Using RHEL default.d snippet (no site inject): $NGINX_SNIPPET"
        if ! nginx_run_config_test; then
            ws_extract_validate_diagnostics "$GLINT_VALIDATE_OUTPUT"
            print_config_validation_failure
            rollback_nginx_config
            print_config_rollback_notice
            return 1
        fi
    else
        nginx_ensure_debian_default_site || {
            error "Unable to enable nginx default site under sites-enabled/"
            rollback_nginx_config
            return 1
        }
        _site=$(nginx_find_server_block) || {
            rollback_nginx_config
            return 1
        }
        NGINX_SITE_CONF="$_site"
        log_msg "Using nginx server block: $_site"
        info "Nginx site: $_site"

        if ! nginx_inject_site_include "$NGINX_SITE_CONF"; then
            rollback_nginx_config
            print_config_rollback_notice
            return 1
        fi
        # Keep NGINX_SITE_CONF as the resolved editable path.
        NGINX_SITE_CONF=$(nginx_resolve_conf_path "$NGINX_SITE_CONF")
        nginx_finalize_config_file "$NGINX_SITE_CONF" || true
        nginx_finalize_config_file "$NGINX_SNIPPET" || true

        if ! nginx_effective_has_glint; then
            error "Glint routes are not present in nginx effective configuration"
            info "Include target was: ${NGINX_SITE_CONF}"
            info "Run: nginx -T 2>/dev/null | grep -E 'glint|default_server'"
            rollback_nginx_config
            print_config_rollback_notice
            return 1
        fi
    fi

    if ! audit_config "$NGINX_SNIPPET" glint-app; then
        rollback_nginx_config
        return 1
    fi
    if ! validate_config glint-app; then
        rollback_nginx_config
        print_config_rollback_notice
        return 1
    fi
    return 0
}


nginx_cgi_diagnostics() {
    _user="${WEB_USER:-nginx}"
    _fcgi_unit="fcgiwrap"
    _sock=""

    if [ -f /usr/lib/systemd/system/fcgiwrap@.socket ] \
        || [ -f /lib/systemd/system/fcgiwrap@.socket ]; then
        _fcgi_unit="fcgiwrap@${_user}.socket"
    fi
    if type detect_fcgiwrap_socket >/dev/null 2>&1; then
        _sock=$(detect_fcgiwrap_socket)
    else
        _sock="/run/fcgiwrap/fcgiwrap-${_user}.sock"
    fi
    if [ -S "$_sock" ]; then
        info "fcgiwrap socket: ${_sock}"
        ls -laZ "$_sock" 2>/dev/null | sed 's/^/    /' || true
    else
        warn "fcgiwrap socket missing: ${_sock}"
        info "Remediation: $(platform_service_restart_hint "${_fcgi_unit}")"
    fi
    if type platform_service_status >/dev/null 2>&1; then
        info "${_fcgi_unit} status:"
        platform_service_status "$_fcgi_unit" 2>/dev/null | sed 's/^/    /' || true
    fi
    if [ -f /var/log/nginx/error.log ]; then
        warn "Recent nginx error.log lines:"
        tail -n 20 /var/log/nginx/error.log 2>/dev/null | sed 's/^/    /' || true
    fi
    info "Remediation: $(platform_service_restart_hint "${_fcgi_unit}"); $(platform_service_restart_hint nginx)"
    return 0
}

nginx_collect_diagnostics() {
    nginx_cgi_diagnostics
    return 0
}
