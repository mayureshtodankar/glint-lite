# Glint Lite installer — application file installation.

RUNTIME_SRC="${REPO_ROOT}/runtime"

log_install_activity() {
    _msg=$1
    _dir="${GLINT_INSTALL_DIR:-/opt/glint-lite}/data"

    if inst_is_dry_run; then
        return 0
    fi
    mkdir -p "$_dir" 2>/dev/null || true
    printf '[%s] INSTALLER: %s\n' "$(inst_timestamp)" "$_msg" \
        >> "${_dir}/glint.log" 2>/dev/null || true
}

install_files() {
    if inst_is_dry_run; then
        inst_dry_run_note "Would copy runtime/cgi-bin, runtime/lib, runtime/static to $INSTALL_DIR"
        inst_dry_run_note "Would copy shared/ to ${INSTALL_DIR}/shared"
        inst_dry_run_note "Would install or preserve ${INSTALL_DIR}/config/glint-lite.conf"
        inst_dry_run_note "Would apply permissions under $INSTALL_DIR"
        return 0
    fi
    mkdir -p "$INSTALL_DIR/data/cache"
    if [ ! -f "${INSTALL_DIR}/data/glint.log" ]; then
        : > "${INSTALL_DIR}/data/glint.log"
    fi
    cp -R "${RUNTIME_SRC}/cgi-bin" "${RUNTIME_SRC}/lib" \
        "${RUNTIME_SRC}/static" "$INSTALL_DIR"
    if [ -d "${REPO_ROOT}/shared" ]; then
        cp -R "${REPO_ROOT}/shared" "$INSTALL_DIR"
        INST_FILES_UPDATED=$((INST_FILES_UPDATED + 1))
    fi
    INST_FILES_UPDATED=$((INST_FILES_UPDATED + 3))
    if [ -f "${REPO_ROOT}/LICENSE" ]; then
        cp "${REPO_ROOT}/LICENSE" "$INSTALL_DIR/"
        INST_FILES_UPDATED=$((INST_FILES_UPDATED + 1))
    fi
    if ! inject_cgi_install_dirs; then
        error "Failed to configure CGI install paths"
        return 1
    fi
    if ! validate_cgi_scripts; then
        error "CGI script validation failed"
        return 1
    fi
    success "Application files installed"
    mkdir -p "$INSTALL_DIR/config"
    if [ -f "${INSTALL_DIR}/config/glint-lite.conf" ]; then
        success "Existing configuration preserved"
        log_msg "Existing configuration preserved"
    else
        cp "${RUNTIME_SRC}/config/glint-lite.conf" "${INSTALL_DIR}/config/"
        success "Default configuration installed"
        INST_FILES_UPDATED=$((INST_FILES_UPDATED + 1))
    fi
    chmod -R a+r "$INSTALL_DIR"
    find "$INSTALL_DIR/cgi-bin" -name '*.sh' -exec chmod 755 {} \;
    chmod 775 "$INSTALL_DIR/data" "${INSTALL_DIR}/data/cache"
    # AuthUserFile: use web user's primary group (SUSE: wwwrun → www).
    _auth_group=""
    if type auth_web_group >/dev/null 2>&1; then
        _auth_group=$(auth_web_group)
    elif [ -n "${WEB_USER:-}" ] && id "$WEB_USER" >/dev/null 2>&1; then
        _auth_group=$(id -gn "$WEB_USER" 2>/dev/null || printf '%s' "$WEB_USER")
    fi
    # Legacy install-tree AuthUserFile (nginx/lighttpd or pre-migration Apache).
    if [ -f "${INSTALL_DIR}/config/htpasswd" ]; then
        chmod 640 "${INSTALL_DIR}/config/htpasswd" 2>/dev/null || true
        if [ -n "$_auth_group" ]; then
            chown "root:${_auth_group}" "${INSTALL_DIR}/config/htpasswd" 2>/dev/null || true
        fi
        if command -v restorecon >/dev/null 2>&1; then
            restorecon -F "${INSTALL_DIR}/config/htpasswd" 2>/dev/null || true
        fi
    fi
    # AuthUserFile under /etc (preferred for SELinux: Apache + Lighttpd).
    if type paths_htpasswd_candidates >/dev/null 2>&1; then
        while IFS= read -r _authf; do
            [ -n "$_authf" ] || continue
            case "$_authf" in
                "${INSTALL_DIR}/config/htpasswd") continue ;;
            esac
            if [ -f "$_authf" ]; then
                chmod 640 "$_authf" 2>/dev/null || true
                if [ -n "$_auth_group" ]; then
                    chown "root:${_auth_group}" "$_authf" 2>/dev/null || true
                fi
                if type security_restore_context >/dev/null 2>&1; then
                    security_restore_context "$_authf"
                elif command -v restorecon >/dev/null 2>&1; then
                    restorecon -F "$_authf" 2>/dev/null || true
                fi
            fi
        done <<EOF
$(paths_htpasswd_candidates)
EOF
    else
        for _authf in \
            /etc/apache2/glint-lite.htpasswd \
            /etc/httpd/glint-lite.htpasswd \
            /etc/lighttpd/glint-lite.htpasswd
        do
            if [ -f "$_authf" ]; then
                chmod 640 "$_authf" 2>/dev/null || true
                if [ -n "$_auth_group" ]; then
                    chown "root:${_auth_group}" "$_authf" 2>/dev/null || true
                fi
                if command -v restorecon >/dev/null 2>&1; then
                    restorecon -F "$_authf" 2>/dev/null || true
                fi
            fi
        done
    fi
    INST_FILES_REPAIRED=$((INST_FILES_REPAIRED + 1))
    if id "$WEB_USER" >/dev/null 2>&1; then
        chown -R "root:${WEB_USER}" "$INSTALL_DIR/data"
    fi
    if [ "${SELECTED_WS:-}" = "apache" ] \
        && command -v apache_backend_after_files_installed >/dev/null 2>&1; then
        apache_backend_after_files_installed || return 1
    fi
    success "Permissions applied"
    if [ ! -x "${INSTALL_DIR}/cgi-bin/dashboard.sh" ]; then
        error "Dashboard CGI is not executable"
        info "Check permissions under ${INSTALL_DIR}/cgi-bin and rerun install.sh"
        return 1
    fi
    if [ ! -w "${INSTALL_DIR}/data" ]; then
        error "Data directory is not writable"
        info "Check ownership of ${INSTALL_DIR}/data and rerun install.sh"
        return 1
    fi
}

inject_cgi_install_dirs() {
    _file=""
    _tmp=""
    _line=""

    _line="GLINT_ROOT=\"${INSTALL_DIR}\""

    for _file in "${INSTALL_DIR}/cgi-bin"/*.sh "${INSTALL_DIR}/cgi-bin"/api/*.sh; do
        [ -f "$_file" ] || continue
        _tmp="${_file}.inject.$$"
        if ! sed \
            -e "s|${GLINT_INSTALL_DIR_PLACEHOLDER}|${INSTALL_DIR}|g" \
            -e "s|^GLINT_ROOT=.*|${_line}|" \
            "$_file" > "$_tmp"; then
            rm -f "$_tmp" 2>/dev/null || true
            error "Unable to update GLINT_ROOT in $_file"
            return 1
        fi
        if ! cmp -s "$_tmp" "$_file" 2>/dev/null; then
            mv "$_tmp" "$_file"
            chmod 755 "$_file" 2>/dev/null || true
            log_msg "Updated GLINT_ROOT in $_file"
        else
            rm -f "$_tmp" 2>/dev/null || true
        fi
    done
    return 0
}

validate_cgi_scripts() {
    _file=""
    _expected=""
    _fail=0

    _expected="GLINT_ROOT=\"${INSTALL_DIR}\""

    for _file in "${INSTALL_DIR}/cgi-bin"/*.sh "${INSTALL_DIR}/cgi-bin"/api/*.sh; do
        [ -f "$_file" ] || continue

        if ! grep -Fx "$_expected" "$_file" >/dev/null 2>&1; then
            error "CGI script has incorrect GLINT_ROOT: $_file"
            grep '^GLINT_ROOT=' "$_file" 2>/dev/null | sed 's/^/    /' || true
            _fail=1
        fi

        if grep -E 'dirname[[:space:]]+"?\$0|readlink|realpath' "$_file" >/dev/null 2>&1; then
            error "CGI script uses dynamic path resolution: $_file"
            _fail=1
        fi

        if grep -F "$GLINT_INSTALL_DIR_PLACEHOLDER" "$_file" >/dev/null 2>&1; then
            error "CGI script install path was not injected: $_file"
            _fail=1
        fi
    done

    if [ "$_fail" -ne 0 ]; then
        return 1
    fi
    success "CGI scripts configured for ${INSTALL_DIR}"
    log_msg "CGI scripts validated (${INSTALL_DIR})"
    return 0
}

install_glintctl() {
    _src="${RUNTIME_SRC}/glintctl"
    _dest="/usr/bin/glintctl"
    if [ ! -f "$_src" ]; then
        warn "glintctl utility not found in package"
        log_msg "glintctl install skipped: source missing"
        return 1
    fi
    if inst_is_dry_run; then
        inst_dry_run_note "Would install glintctl to $_dest"
        return 0
    fi
    cp "$_src" "$_dest"
    chmod 755 "$_dest"
    success "glintctl installed"
    log_msg "glintctl installed: $_dest"
    return 0
}

warm_monitoring_cache() {
    _install="${INSTALL_DIR:-/opt/glint-lite}"
    _web_user="${WEB_USER:-apache}"

    if inst_is_dry_run; then
        inst_dry_run_note "Would warm monitoring cache as ${_web_user}"
        return 0
    fi
    if [ ! -d "${_install}/lib" ] 2>/dev/null; then
        warn "Install tree missing; dashboard cache not pre-seeded"
        return 1
    fi
    info "Seeding monitoring cache for dashboard CGI"
    if ! id "$_web_user" >/dev/null 2>&1; then
        warn "Web user ${_web_user} missing; cache seed skipped"
        return 1
    fi
    if sudo -u "$_web_user" env GLINT_ROOT="$_install" sh -s <<'EOF'
set -e
GLINT_ROOT="${GLINT_ROOT:?}"
export GLINT_ROOT
# shellcheck disable=SC1091
. "${GLINT_ROOT}/lib/common.sh"
glint_init
# shellcheck disable=SC1091
. "${GLINT_ROOT}/lib/collectors/services/load.sh"
collect_services 1
# shellcheck disable=SC1091
. "${GLINT_ROOT}/lib/collectors/network/load.sh" 2>/dev/null || true
if type collect_network >/dev/null 2>&1; then
    collect_network 1 || true
fi
# shellcheck disable=SC1091
. "${GLINT_ROOT}/lib/collectors/storage/load.sh" 2>/dev/null || true
if type collect_storage >/dev/null 2>&1; then
    collect_storage || true
fi
EOF
    then
        success "Monitoring cache seeded for ${_web_user}"
        log_msg "Monitoring cache seeded as ${_web_user}"
        return 0
    fi
    warn "Service cache seed incomplete (dashboard may retry via stale cache)"
    log_msg "Monitoring cache seed failed for ${_web_user}"
    return 1
}
