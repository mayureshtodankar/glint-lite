#!/bin/sh
# Regression: nginx snippet must fully expand placeholders (no nested @@ left)

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
INSTALLER_DIR="$ROOT/installer"
REPO_ROOT="$ROOT"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/glint-nginx-render.XXXXXX")
trap 'rm -rf "$TMP"' EXIT

info() { :; }
success() { :; }
warn() { :; }
error() { printf 'ERROR: %s\n' "$*" >&2; }
log_msg() { :; }

INSTALL_DIR=/opt/glint-lite
WEB_USER=www-data
SELECTED_WS=nginx
INSTALL_HTTP_AUTH=0
INSTALL_LAN_ONLY=0
export INSTALL_DIR WEB_USER SELECTED_WS INSTALL_HTTP_AUTH INSTALL_LAN_ONLY
export INSTALLER_DIR REPO_ROOT

# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/web/auth.sh"
# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/web/api_endpoints.sh"
# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/web/webserver.sh"

_out="$TMP/glint-lite.conf"
if ! render_template "$INSTALLER_DIR/templates/nginx/glint-lite.conf.in" "$_out"; then
    printf 'FAIL render_template (no auth)\n' >&2
    exit 1
fi

if grep -q '@@' "$_out"; then
    printf 'FAIL unexpanded placeholders remain:\n' >&2
    grep -n '@@' "$_out" >&2 || true
    exit 1
fi

if ! grep -q 'SCRIPT_FILENAME /opt/glint-lite/cgi-bin/api/health.sh' "$_out"; then
    printf 'FAIL missing expanded API health SCRIPT_FILENAME\n' >&2
    cat "$_out" >&2
    exit 1
fi

if ! grep -q 'location = /glint/api/health' "$_out"; then
    printf 'FAIL missing API health location\n' >&2
    exit 1
fi

# Brace balance
_depth=$(awk '
BEGIN { d = 0 }
{
    n = split($0, a, "")
    for (i = 1; i <= n; i++) {
        if (a[i] == "{") d++
        if (a[i] == "}") d--
        if (d < 0) { print "neg"; exit }
    }
}
END { print d }
' "$_out")
if [ "$_depth" != "0" ]; then
    printf 'FAIL brace depth=%s\n' "$_depth" >&2
    exit 1
fi

printf 'PASS nginx render no auth (no @@ left)\n'

INSTALL_HTTP_AUTH=1
_out2="$TMP/glint-lite-auth.conf"
if ! render_template "$INSTALLER_DIR/templates/nginx/glint-lite.conf.in" "$_out2"; then
    printf 'FAIL render_template (with auth)\n' >&2
    exit 1
fi

if grep -q '@@' "$_out2"; then
    printf 'FAIL unexpanded placeholders with auth:\n' >&2
    grep -n '@@' "$_out2" >&2 || true
    exit 1
fi

if ! grep -q 'auth_basic' "$_out2"; then
    printf 'FAIL auth_basic missing with INSTALL_HTTP_AUTH=1\n' >&2
    exit 1
fi

if ! grep -q 'auth_basic_user_file' "$_out2"; then
    printf 'FAIL auth_basic_user_file missing\n' >&2
    exit 1
fi

_depth=$(awk '
BEGIN { d = 0 }
{
    n = split($0, a, "")
    for (i = 1; i <= n; i++) {
        if (a[i] == "{") d++
        if (a[i] == "}") d--
        if (d < 0) { print "neg"; exit }
    }
}
END { print d }
' "$_out2")
if [ "$_depth" != "0" ]; then
    printf 'FAIL auth brace depth=%s\n' "$_depth" >&2
    exit 1
fi

printf 'PASS nginx render with auth (no @@ left)\n'
exit 0
