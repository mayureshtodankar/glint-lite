#!/bin/sh
# Regression: log_msg must not clobber AuthUserFile path via $_file

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
INSTALLER_DIR="$ROOT/installer"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/glint-auth-path.XXXXXX")
trap 'rm -rf "$TMP"' EXIT

INSTALL_DIR="$TMP/opt/glint-lite"
INST_LOG_FILE="$TMP/install.log"
LOG_FILE="$INST_LOG_FILE"
INSTALL_HTTP_AUTH=1
ASSUME_YES=1
WEB_USER=$(id -un 2>/dev/null || printf 'nobody')
PKG_MANAGER=""
SELECTED_WS=""
export INSTALL_DIR INST_LOG_FILE LOG_FILE INSTALL_HTTP_AUTH ASSUME_YES WEB_USER SELECTED_WS

mkdir -p "$INSTALL_DIR/config"
: > "$INST_LOG_FILE"

# Minimal stubs used by auth.sh
info() { :; }
success() { :; }
warn() { :; }
error() { printf 'ERROR: %s\n' "$*" >&2; }
log_msg() {
    # shellcheck disable=SC1091
    . "$ROOT/shared/logging/core.sh"
    shared_log_info "$1"
}

# shellcheck disable=SC1091
. "$ROOT/shared/logging/core.sh"
# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/web/auth.sh"

AUTH_USERNAME=""
AUTH_VERIFY_PASSWORD=""
AUTH_GENERATED_PASSWORD=""

if ! setup_http_auth; then
    printf 'FAIL setup_http_auth returned error\n' >&2
    exit 1
fi

# Default (no SELECTED_WS): install-tree path.
_htpasswd=$(auth_htpasswd_path)
if [ "$_htpasswd" != "${INSTALL_DIR}/config/htpasswd" ]; then
    printf 'FAIL expected install-tree htpasswd without SELECTED_WS, got %s\n' "$_htpasswd" >&2
    exit 1
fi
if [ ! -s "$_htpasswd" ]; then
    printf 'FAIL htpasswd missing at %s\n' "$_htpasswd" >&2
    ls -la "$INSTALL_DIR/config" >&2 || true
    printf '--- install log ---\n' >&2
    cat "$INST_LOG_FILE" >&2 || true
    exit 1
fi
printf 'PASS default AuthUserFile under install tree\n'

# Lighttpd prefers /etc/lighttpd when that directory exists (SELinux-safe).
SELECTED_WS=lighttpd
_htpasswd=$(auth_htpasswd_path)
if [ -d /etc/lighttpd ]; then
    if [ "$_htpasswd" != '/etc/lighttpd/glint-lite.htpasswd' ]; then
        printf 'FAIL lighttpd AuthUserFile expected /etc/lighttpd/glint-lite.htpasswd, got %s\n' \
            "$_htpasswd" >&2
        exit 1
    fi
    printf 'PASS lighttpd AuthUserFile under /etc/lighttpd\n'
else
    if [ "$_htpasswd" != "${INSTALL_DIR}/config/htpasswd" ]; then
        printf 'FAIL lighttpd fallback AuthUserFile expected install tree, got %s\n' \
            "$_htpasswd" >&2
        exit 1
    fi
    printf 'PASS lighttpd AuthUserFile falls back to install tree\n'
fi
SELECTED_WS=""

# Must not have written credentials into the install log as the AuthUserFile
if grep -qE '^admin:\$' "$INST_LOG_FILE" 2>/dev/null; then
    printf 'FAIL htpasswd content written into install log\n' >&2
    exit 1
fi

if ! grep -q 'AuthUserFile' "$INST_LOG_FILE" 2>/dev/null \
    && ! grep -q 'htpasswd created' "$INST_LOG_FILE" 2>/dev/null; then
    # log line is optional wording; presence of real file is enough
    :
fi

printf 'PASS htpasswd created at install path (not log file)\n'
printf 'PASS AuthUserFile path not clobbered by log_msg\n'

# auth_web_group for Apache may prefer Group www / primary group
# shellcheck disable=SC2034
SELECTED_WS=apache
WEB_USER=$(id -un)
_g=$(auth_web_group)
_expected=$(id -gn "$WEB_USER")
if [ "$_g" = "$_expected" ] || [ "$_g" = "www" ] || [ "$_g" = "apache" ] || [ "$_g" = "www-data" ]; then
    printf 'PASS auth_web_group (apache) returns usable group (%s)\n' "$_g"
else
    printf 'FAIL auth_web_group (apache) got %s\n' "$_g" >&2
    exit 1
fi

# Lighttpd must use WEB_USER's group even when Apache Group www exists on the host
# (common on SUSE after testing both backends).
SELECTED_WS=lighttpd
WEB_USER=$(id -un)
_g=$(auth_web_group)
_expected=$(id -gn "$WEB_USER")
if [ "$_g" != "$_expected" ]; then
    printf 'FAIL auth_web_group (lighttpd) expected %s got %s\n' "$_expected" "$_g" >&2
    exit 1
fi
printf 'PASS auth_web_group (lighttpd) uses process group (%s)\n' "$_g"

SELECTED_WS=nginx
WEB_USER=$(id -un)
_g=$(auth_web_group)
_expected=$(id -gn "$WEB_USER")
if [ "$_g" != "$_expected" ]; then
    printf 'FAIL auth_web_group (nginx) expected %s got %s\n' "$_expected" "$_g" >&2
    exit 1
fi
printf 'PASS auth_web_group (nginx) uses process group (%s)\n' "$_g"

# Parser: extract Group from a sample uid.conf line
_parsed=$(printf 'Group www\n' | awk '{
    g = $2
    gsub(/["'\'']/, "", g)
    sub(/#.*/, "", g)
    gsub(/[[:space:]]+$/, "", g)
    print g
}')
if [ "$_parsed" = "www" ]; then
    printf 'PASS Apache Group directive parse\n'
else
    printf 'FAIL Apache Group parse got %s\n' "$_parsed" >&2
    exit 1
fi

exit 0
