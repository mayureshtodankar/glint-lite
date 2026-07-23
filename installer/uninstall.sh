#!/bin/sh
# Glint Lite uninstaller
#
# Idempotent: missing resources are warnings, not errors. Safe to run repeatedly.

# Do not use set -e — partial/missing artifacts must not abort teardown.
set -u

GLINT_VERSION="1.0.0"
INSTALL_DIR="${GLINT_INSTALL_DIR:-/opt/glint-lite}"
INSTALLER_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
REPO_ROOT=$(CDPATH= cd -- "${INSTALLER_DIR}/.." && pwd)
ASSUME_YES=0
REMOVE_MODE=""
UNINST_REMOVED_ITEMS=""

LIGHTTPD_CGI_CONF_NAME="15-glint-cgi.conf"
LIGHTTPD_CGI_CONF_AVAILABLE="/etc/lighttpd/conf-available/${LIGHTTPD_CGI_CONF_NAME}"
LIGHTTPD_CGI_CONF_ENABLED="/etc/lighttpd/conf-enabled/${LIGHTTPD_CGI_CONF_NAME}"
LIGHTTPD_CONF_NAME="95-glint-lite.conf"
LIGHTTPD_CONF_AVAILABLE="/etc/lighttpd/conf-available/${LIGHTTPD_CONF_NAME}"
LIGHTTPD_CONF_ENABLED="/etc/lighttpd/conf-enabled/${LIGHTTPD_CONF_NAME}"
LIGHTTPD_SUSE_MODULES_CONF="/etc/lighttpd/conf.d/10-glint-lite-modules.conf"
NGINX_SNIPPET="/etc/nginx/snippets/glint-lite.conf"
NGINX_INCLUDE_DIRECTIVE="include /etc/nginx/snippets/glint-lite.conf;"
NGINX_LEGACY_CONF="/etc/nginx/conf.d/glint-lite.conf"
APACHE_CONF_AVAILABLE="/etc/apache2/conf-available/glint-lite.conf"
APACHE_CONF_ENABLED="/etc/apache2/conf-enabled/glint-lite.conf"
APACHE_CONF_D="/etc/apache2/conf.d/glint-lite.conf"
HTTPD_CONF="/etc/httpd/conf.d/glint-lite.conf"
APACHE_CGI_SYMLINK="/srv/www/cgi-bin/glint"
SUDOERS_FILE="/etc/sudoers.d/glint-lite"

# shellcheck disable=SC1091
. "${REPO_ROOT}/runtime/lib/platform-facade.sh"
# shellcheck disable=SC1091
. "${INSTALLER_DIR}/lib/core/common.sh"
# shellcheck disable=SC1091
. "${INSTALLER_DIR}/lib/system/services.sh"
# shellcheck disable=SC1091
. "${INSTALLER_DIR}/lib/system/paths.sh"
inst_init_installer "$GLINT_VERSION" "$REPO_ROOT"
platform_detect_all

for _arg in "$@"; do
    case "$_arg" in
        -y|--yes) ASSUME_YES=1 ;;
        --app-only) REMOVE_MODE="app" ;;
        --with-config) REMOVE_MODE="config" ;;
        --full) REMOVE_MODE="full" ;;
        --help)
            printf 'Glint Lite Uninstaller\n'
            printf 'Usage: uninstall.sh [OPTIONS]\n\n'
            printf 'Options\n'
            printf '  --app-only       Remove application files; keep configuration and logs\n'
            printf '  --with-config    Remove application and configuration; keep logs/cache\n'
            printf '  --full           Remove everything including cache, logs, and integration\n'
            printf '  --yes            Non-interactive confirmation\n'
            exit 0
            ;;
    esac
done

uninst_progress() {
    inst_info "$1"
    inst_log_pass "$1"
}

# Best-effort service reload/restart without requiring a specific init system.
uninst_try_reload_service() {
    platform_service_reload_or_restart "$1" || true
    return 0
}

uninst_safe_mv() {
    _src=$1
    _dst=$2

    if mv "$_src" "$_dst" 2>/dev/null; then
        return 0
    fi
    rm -f "$_src" 2>/dev/null || true
    return 1
}

nginx_remove_site_include() {
    _file=""
    _tmp=""
    _dir=""

    if mkdir -p /var/backups/glint-lite 2>/dev/null; then
        _dir="/var/backups/glint-lite"
    elif mkdir -p "${INSTALL_DIR}/backups" 2>/dev/null; then
        _dir="${INSTALL_DIR}/backups"
    else
        mkdir -p /tmp/glint-lite 2>/dev/null || true
        _dir="/tmp/glint-lite"
    fi

    for _file in /etc/nginx/sites-enabled/* \
        /etc/nginx/sites-available/* \
        /etc/nginx/conf.d/*.conf \
        /etc/nginx/http.d/*.conf; do
        [ -f "$_file" ] || continue
        if ! grep -Fq "$NGINX_INCLUDE_DIRECTIVE" "$_file" 2>/dev/null; then
            continue
        fi
        _tmp=$(mktemp "${_dir}/glint-uninstall.XXXXXX" 2>/dev/null) || continue
        if sed \
            -e '/# Glint Lite (managed by install.sh)/d' \
            -e '\|include /etc/nginx/snippets/glint-lite.conf;|d' \
            "$_file" > "$_tmp" 2>/dev/null; then
            uninst_safe_mv "$_tmp" "$_file" || true
        else
            rm -f "$_tmp" 2>/dev/null || true
        fi
    done
}

# Remove Glint CGI symlinks wherever they may have been installed (layout discovery).
uninst_remove_cgi_symlinks() {
    _cgi_root=""
    _target=""

    while IFS= read -r _cgi_root; do
        [ -n "$_cgi_root" ] || continue
        [ -L "$_cgi_root" ] || continue
        _target=$(readlink "$_cgi_root" 2>/dev/null || true)
        case "$_target" in
            *glint-lite/cgi-bin*|*glint-lite*/cgi-bin)
                rm -f "$_cgi_root" 2>/dev/null || true
                uninst_progress "Removed CGI symlink: ${_cgi_root}"
                uninst_record_removed "CGI"
                ;;
        esac
    done <<EOF
$(paths_cgi_symlink_candidates)
EOF
}

remove_webserver_configs() {
    uninst_remove_cgi_symlinks
    while IFS= read -r _path; do
        [ -n "$_path" ] || continue
        if [ -e "$_path" ] || [ -L "$_path" ]; then
            rm -f "$_path" 2>/dev/null || true
            uninst_progress "Removed $_path"
        fi
    done <<EOF
$(paths_managed_web_artifacts)
EOF
    if [ -d /etc/systemd/system/lighttpd.service.d ]; then
        rmdir /etc/systemd/system/lighttpd.service.d 2>/dev/null || true
        platform_service_daemon_reload
    fi
    # Strip Glint-managed Lighttpd includes (SUSE modules.conf / lighttpd.conf).
    while IFS= read -r _ltpd_conf; do
        [ -n "$_ltpd_conf" ] || continue
        [ -f "$_ltpd_conf" ] || continue
        if grep -Fq 'Glint Lite:' "$_ltpd_conf" 2>/dev/null; then
            _tmp="${_ltpd_conf}.glint-uninst.$$"
            if awk '
                /# Glint Lite:/ { skip = 1; next }
                skip && /^[[:space:]]*include[[:space:]]+/ { skip = 0; next }
                skip && /^[[:space:]]*$/ { next }
                { skip = 0; print }
            ' "$_ltpd_conf" > "$_tmp" 2>/dev/null; then
                uninst_safe_mv "$_tmp" "$_ltpd_conf" || true
            else
                rm -f "$_tmp" 2>/dev/null || true
            fi
        fi
    done <<EOF
$(paths_lighttpd_main_conf)
EOF
    nginx_remove_site_include
    uninst_record_removed "Web server configuration"
    uninst_progress "Web server configuration removed"
}

remove_glintctl() {
    for _path in /usr/bin/glintctl /usr/local/bin/glintctl; do
        if [ -f "$_path" ] || [ -L "$_path" ]; then
            rm -f "$_path" 2>/dev/null || true
            uninst_progress "Removed glintctl: $_path"
            uninst_record_removed "glintctl"
        fi
    done
}

restart_webservers_if_present() {
    if command -v lighttpd >/dev/null 2>&1; then
        if [ -f /etc/lighttpd/lighttpd.conf ] \
            && lighttpd -tt -f /etc/lighttpd/lighttpd.conf >/dev/null 2>&1; then
            uninst_try_reload_service lighttpd
        fi
    fi
    if command -v nginx >/dev/null 2>&1 && nginx -t >/dev/null 2>&1; then
        uninst_try_reload_service nginx
    fi
    if command -v apache2ctl >/dev/null 2>&1 || command -v apachectl >/dev/null 2>&1; then
        if [ -d /etc/apache2 ]; then
            uninst_try_reload_service apache2
        elif [ -d /etc/httpd ]; then
            uninst_try_reload_service httpd
        fi
    fi
}

detect_install_version() {
    if [ -r "${INSTALL_DIR}/config/glint-lite.conf" ]; then
        awk -F= '/^GLINT_VERSION=/{ print $2; exit }' "${INSTALL_DIR}/config/glint-lite.conf" 2>/dev/null \
            | sed 's/^["'"'"']//;s/["'"'"']$//' \
            || printf '%s\n' "$GLINT_VERSION"
    else
        printf '%s\n' "$GLINT_VERSION"
    fi
}

uninst_anything_present() {
    [ -d "$INSTALL_DIR" ] && return 0
    if type paths_any_integration_present >/dev/null 2>&1 \
        && paths_any_integration_present; then
        return 0
    fi
    [ -f /usr/bin/glintctl ] && return 0
    [ -f /usr/local/bin/glintctl ] && return 0
    return 1
}

show_detected_installation() {
    _ver=$(detect_install_version)
    inst_section "Detection"
    if uninst_anything_present; then
        inst_success "Glint Lite installation detected"
    else
        inst_warn "No Glint Lite installation detected"
    fi
    inst_summary_row "Version" "$_ver"
    inst_summary_row "Install Path" "$INSTALL_DIR"
    if [ -r "${INSTALL_DIR}/config/glint-lite.conf" ]; then
        inst_summary_row "Configuration" "${INSTALL_DIR}/config/glint-lite.conf"
    else
        inst_summary_row "Configuration" "(none)"
    fi
    if [ -f "${INSTALL_DIR}/data/glint.log" ]; then
        inst_summary_row "Logs" "${INSTALL_DIR}/data/glint.log"
    else
        inst_summary_row "Logs" "(none)"
    fi
    if [ -d "${INSTALL_DIR}/data/cache" ]; then
        inst_summary_row "Cache" "${INSTALL_DIR}/data/cache"
    fi
}

choose_removal_mode() {
    _choice=""
    if [ -n "$REMOVE_MODE" ]; then
        return 0
    fi
    if [ "$ASSUME_YES" -eq 1 ]; then
        REMOVE_MODE="full"
        return 0
    fi
    inst_section "Removal Options"
    inst_info "Choose what to remove:"
    inst_info "1) Application only"
    inst_info "   Removes cgi-bin, lib, and static files. Keeps configuration and logs."
    inst_info "2) Application + Configuration"
    inst_info "   Removes application files and config/. Keeps logs and cache."
    inst_info "3) Everything"
    inst_info "   Removes the full install directory, web server integration, and glintctl."
    inst_info "4) Cancel"
    printf 'Choice [4]: '
    read -r _choice || _choice=""
    _choice=$(printf '%s' "$_choice" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    case "$_choice" in
        1) REMOVE_MODE="app" ;;
        2) REMOVE_MODE="config" ;;
        3) REMOVE_MODE="full" ;;
        4|"") REMOVE_MODE="cancel" ;;
        *) REMOVE_MODE="cancel" ;;
    esac
}

preview_removal() {
    inst_section "Confirmation"
    inst_info "The following will be removed:"
    case "$REMOVE_MODE" in
        app)
            inst_info "  Application (cgi-bin, lib, static)"
            inst_info "  Web server integration and CGI symlink"
            inst_info "  glintctl command"
            inst_info "Preserved: configuration, logs, cache"
            ;;
        config)
            inst_info "  Application files"
            inst_info "  Configuration (${INSTALL_DIR}/config/)"
            inst_info "  Web server integration and CGI symlink"
            inst_info "  glintctl command"
            inst_info "Preserved: logs and cache under ${INSTALL_DIR}/data/"
            ;;
        full)
            inst_info "  Complete installation directory: $INSTALL_DIR"
            inst_info "  Configuration, cache, and logs"
            inst_info "  Web server integration and CGI symlink"
            inst_info "  glintctl command"
            inst_info "  sudoers entry (if present)"
            ;;
        cancel)
            inst_info "(nothing — cancelled)"
            ;;
    esac
}

confirm_removal() {
    _answer=""
    if [ "$REMOVE_MODE" = "cancel" ]; then
        return 1
    fi
    if [ "$ASSUME_YES" -eq 1 ]; then
        return 0
    fi
    printf '\nContinue? [y/N] '
    read -r _answer || _answer=""
    case "$_answer" in
        y|Y|yes|YES) return 0 ;;
        *) return 1 ;;
    esac
}

perform_removal() {
    inst_section "Removal"
    remove_webserver_configs
    remove_glintctl
    restart_webservers_if_present

    case "$REMOVE_MODE" in
        app)
            if [ -d "$INSTALL_DIR" ]; then
                find "$INSTALL_DIR" -mindepth 1 -maxdepth 1 \
                    ! -name config ! -name data \
                    -exec rm -rf {} + 2>/dev/null || true
                uninst_progress "Application files removed (config preserved)"
                uninst_record_removed "Application"
            else
                inst_warn "Install directory already absent: $INSTALL_DIR"
            fi
            ;;
        config)
            if [ -d "$INSTALL_DIR" ]; then
                rm -rf "${INSTALL_DIR}/config" 2>/dev/null || true
                find "$INSTALL_DIR" -mindepth 1 -maxdepth 1 \
                    ! -name data -exec rm -rf {} + 2>/dev/null || true
                uninst_progress "Application and configuration removed"
                uninst_record_removed "Application"
                uninst_record_removed "Configuration"
            else
                inst_warn "Install directory already absent: $INSTALL_DIR"
            fi
            ;;
        full)
            if [ -d "$INSTALL_DIR" ]; then
                if [ -d "${INSTALL_DIR}/data/cache" ]; then
                    uninst_record_removed "Cache"
                fi
                if [ -f "${INSTALL_DIR}/data/glint.log" ]; then
                    uninst_record_removed "Logs"
                fi
                rm -rf "$INSTALL_DIR" 2>/dev/null || true
                uninst_progress "Complete installation removed"
                uninst_record_removed "Application"
                uninst_record_removed "Configuration"
                uninst_record_removed "Logs"
                uninst_record_removed "Cache"
            else
                inst_warn "Install directory already absent: $INSTALL_DIR"
            fi
            ;;
    esac
}

if [ "$(id -u)" -ne 0 ]; then
    if command -v sudo >/dev/null 2>&1; then
        inst_error "Run as root: sudo sh $0"
    elif command -v doas >/dev/null 2>&1; then
        inst_error "Run as root: doas sh $0"
    else
        inst_error "Run as root: su -c 'sh $0'"
    fi
    exit 1
fi

inst_print_uninstall_banner "$GLINT_VERSION"
show_detected_installation

if ! uninst_anything_present; then
    inst_warn "Nothing to uninstall."
    exit 0
fi

choose_removal_mode
preview_removal

if ! confirm_removal; then
    inst_info "Uninstallation cancelled. No changes were made."
    exit 0
fi

perform_removal
uninst_verify_removal || true
uninst_print_removal_summary
inst_info "Thank you for trying Glint Lite."
exit 0