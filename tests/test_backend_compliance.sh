#!/bin/sh
# Backend compliance: every web server backend exports the shared interface.

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
INSTALLER_DIR="$ROOT/installer"

info() { :; }
success() { :; }
warn() { :; }
error() { printf 'ERROR %s\n' "$*" >&2; }
log_msg() { :; }

# Minimal stubs so backends can source without full installer context.
INSTALL_DIR=/opt/glint-lite
SELECTED_WS=apache
INIT_SYSTEM=systemd
OS_ID=linux
PKG_MANAGER=apt
INSTALL_HTTP_AUTH=0
CLI_HTTP_AUTH=0
WEB_USER=www-data
export INSTALL_DIR SELECTED_WS INIT_SYSTEM OS_ID PKG_MANAGER

# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/system/services.sh"
# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/web/backends/apache.sh"
# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/web/backends/lighttpd.sh"
# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/web/backends/nginx.sh"

_fail=0

# Required per-backend symbols (v1.0 shared contract).
# Shared workflow dispatches through these (or thin wrappers around them).
_require_fn() {
    _name=$1
    if type "$_name" >/dev/null 2>&1; then
        printf 'PASS %s\n' "$_name"
    else
        printf 'FAIL missing backend function: %s\n' "$_name" >&2
        _fail=$((_fail + 1))
    fi
}

# Apache
for _fn in \
    apache_backend_enable_modules \
    apache_backend_reload_strategy \
    apache_backend_configure_firewall \
    apache_backend_enable_service \
    apache_service_unit \
    apache_detect_web_user \
    apache_backend_dry_run_configs \
    apache_backend_verify_firewall \
    apache_http_status_hints \
    apache_cgi_diagnostics \
    configure_apache \
    apache_ensure_auth_modules \
    apache_verify_required_modules \
    apache_collect_diagnostics
do
    _require_fn "$_fn"
done

# Lighttpd
for _fn in \
    configure_lighttpd \
    enable_lighttpd_modules \
    lighttpd_validate_config \
    lighttpd_require_modules_loaded \
    lighttpd_detect_layout \
    lighttpd_safe_mv \
    lighttpd_cgi_diagnostics \
    lighttpd_collect_diagnostics
do
    _require_fn "$_fn"
done

# Nginx
for _fn in \
    configure_nginx \
    detect_fcgiwrap_socket \
    nginx_cgi_diagnostics \
    nginx_collect_diagnostics
do
    _require_fn "$_fn"
done

# Shared dispatcher surface (workflow must call these, not backends directly).
# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/web/api_endpoints.sh"
# Provide minimal webserver helpers used at source time
SELECTED_WS=lighttpd
# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/web/webserver.sh" 2>/dev/null || true

# Path registry
# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/system/paths.sh"

for _fn in \
    backend_enable_modules \
    backend_ensure_auth \
    backend_configure \
    backend_configure_firewall \
    backend_enable_service \
    backend_reload \
    backend_collect_diagnostics \
    backend_cgi_diagnostics \
    backend_verify_required_modules \
    backend_verify_firewall \
    backend_http_status_hints \
    backend_dry_run_configs \
    path_registry_init \
    paths_glint_config_candidates \
    paths_cgi_symlink_candidates \
    paths_htpasswd_candidates \
    paths_selected_cgi_symlink \
    paths_managed_web_artifacts \
    paths_any_integration_present \
    platform_service_restart \
    platform_service_reload \
    platform_service_enable \
    platform_service_disable \
    platform_service_start \
    platform_service_stop \
    platform_service_is_active \
    platform_service_status \
    platform_service_reload_or_restart
do
    _require_fn "$_fn"
done

if [ "$_fail" -ne 0 ]; then
    exit 1
fi
printf 'OK test_backend_compliance.sh\n'
exit 0
