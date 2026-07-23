#!/bin/sh
# Regression: Lighttpd auth must protect post-rewrite /cgi-bin/glint path

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
INSTALLER_DIR="$ROOT/installer"
REPO_ROOT="$ROOT"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/glint-lighttpd-auth.XXXXXX")
trap 'rm -rf "$TMP"' EXIT

info() { :; }
success() { :; }
warn() { :; }
error() { printf 'ERROR: %s\n' "$*" >&2; }
log_msg() { :; }

INSTALL_DIR=/opt/glint-lite
WEB_USER=www-data
SELECTED_WS=lighttpd
INSTALL_HTTP_AUTH=1
INSTALL_LAN_ONLY=0
export INSTALL_DIR WEB_USER SELECTED_WS INSTALL_HTTP_AUTH INSTALL_LAN_ONLY
export INSTALLER_DIR REPO_ROOT

# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/web/auth.sh"
# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/web/api_endpoints.sh"
# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/web/webserver.sh"

_out="$TMP/95-glint-lite.conf"
if ! render_template "$INSTALLER_DIR/templates/lighttpd/95-glint-lite.conf.in" "$_out"; then
    printf 'FAIL render lighttpd template\n' >&2
    exit 1
fi

if grep -q '@@' "$_out"; then
    printf 'FAIL unexpanded placeholders:\n' >&2
    grep -n '@@' "$_out" >&2 || true
    exit 1
fi

if ! grep -Fq '$HTTP["url"] =~ "^/cgi-bin/glint"' "$_out"; then
    printf 'FAIL missing post-rewrite auth URL condition\n' >&2
    cat "$_out" >&2
    exit 1
fi

if ! grep -Fq 'auth.require' "$_out"; then
    printf 'FAIL missing auth.require\n' >&2
    exit 1
fi

if ! grep -Fq 'auth.backend' "$_out"; then
    printf 'FAIL missing auth.backend\n' >&2
    exit 1
fi

# Auth block must be under cgi-bin condition, not only under ^/glint rewrite
_cgi_auth=$(awk '
    /\$HTTP\["url"\] =~ "\^\/cgi-bin\/glint"/ { p = 1 }
    p { print }
    p && /^}/ { exit }
' "$_out")
case "$_cgi_auth" in
    *auth.require*)
        printf 'PASS auth.require under /cgi-bin/glint\n'
        ;;
    *)
        printf 'FAIL auth.require not inside /cgi-bin/glint block:\n%s\n' "$_cgi_auth" >&2
        exit 1
        ;;
esac

if ! grep -Fq '"^/glint/(.+\\.sh)(\\?|$)"' "$_out" \
    && ! grep -Fq '^/glint/(.+\.sh)' "$_out"; then
    # template uses escaped backslashes in the file
    if ! grep -E 'glint/\(\.\+\\\\\.sh\)' "$_out" >/dev/null 2>&1 \
        && ! grep -F '.sh)(\\?|$)" => "/cgi-bin/glint/$1' "$_out" >/dev/null 2>&1; then
        printf 'FAIL missing legacy .sh rewrite rule\n' >&2
        grep -n 'rewrite\|\\.sh' "$_out" >&2 || true
        exit 1
    fi
fi

printf 'PASS lighttpd legacy .sh rewrite present\n'
printf 'PASS lighttpd auth on post-rewrite CGI path\n'
exit 0
