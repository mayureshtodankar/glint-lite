#!/bin/sh
# Matrix smoke: for each supported web server, backend + path + diag APIs load.

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
INSTALLER_DIR="$ROOT/installer"

info() { :; }
success() { :; }
warn() { :; }
error() { printf 'ERROR %s\n' "$*" >&2; }
log_msg() { :; }
section() { :; }

INSTALL_DIR=/opt/glint-lite
INIT_SYSTEM=systemd
OS_ID=linux
PKG_MANAGER=apt
INSTALL_HTTP_AUTH=0
CLI_HTTP_AUTH=0
WEB_USER=www-data
export INSTALL_DIR INIT_SYSTEM OS_ID PKG_MANAGER

# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/system/services.sh"
# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/system/paths.sh"
# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/web/backends/apache.sh"
# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/web/backends/lighttpd.sh"
# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/web/backends/nginx.sh"
# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/web/api_endpoints.sh"
# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/web/webserver.sh"

_fail=0

_check_ws() {
    _ws=$1
    SELECTED_WS=$_ws
    export SELECTED_WS

    printf -- '--- matrix: %s ---\n' "$_ws"

    if ! type backend_enable_modules >/dev/null 2>&1; then
        printf 'FAIL %s missing backend_enable_modules\n' "$_ws" >&2
        _fail=$((_fail + 1))
        return
    fi
    if ! type backend_cgi_diagnostics >/dev/null 2>&1; then
        printf 'FAIL %s missing backend_cgi_diagnostics\n' "$_ws" >&2
        _fail=$((_fail + 1))
        return
    fi
    if ! type backend_collect_diagnostics >/dev/null 2>&1; then
        printf 'FAIL %s missing backend_collect_diagnostics\n' "$_ws" >&2
        _fail=$((_fail + 1))
        return
    fi
    if ! type backend_verify_required_modules >/dev/null 2>&1; then
        printf 'FAIL %s missing backend_verify_required_modules\n' "$_ws" >&2
        _fail=$((_fail + 1))
        return
    fi
    if ! type backend_verify_firewall >/dev/null 2>&1; then
        printf 'FAIL %s missing backend_verify_firewall\n' "$_ws" >&2
        _fail=$((_fail + 1))
        return
    fi

    _cgi=$(paths_selected_cgi_symlink)
    if [ -z "$_cgi" ]; then
        printf 'FAIL %s empty CGI symlink from path registry\n' "$_ws" >&2
        _fail=$((_fail + 1))
        return
    fi

    # Diagnostics must be callable (may print nothing when layout N/A).
    backend_cgi_diagnostics >/dev/null 2>&1 || true
    backend_collect_diagnostics >/dev/null 2>&1 || true
    backend_dry_run_configs >/dev/null 2>&1 || true

    _svc=$(webserver_service_name 2>/dev/null || true)
    printf 'PASS %s cgi=%s svc=%s\n' "$_ws" "$_cgi" "${_svc:-n/a}"
}

for _ws in apache lighttpd nginx; do
    _check_ws "$_ws"
done

# Family layout probes stay inside backends (not shared workflow).
if ! grep -qE 'apache_is_suse|apache_uses_debian_layout' \
    "$INSTALLER_DIR/lib/workflow/verify.sh" 2>/dev/null; then
    printf 'PASS verify.sh has no apache layout probes\n'
else
    printf 'FAIL verify.sh still contains apache layout probes\n' >&2
    _fail=$((_fail + 1))
fi

if [ "$_fail" -ne 0 ]; then
    exit 1
fi
printf 'OK test_installer_matrix_smoke.sh\n'
exit 0
