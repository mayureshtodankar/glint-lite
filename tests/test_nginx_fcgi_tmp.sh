#!/bin/sh
# Regression: nginx_adjust_fcgiwrap_socket must not destroy the snippet path

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
INSTALLER_DIR="$ROOT/installer"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/glint-nginx-fcgi.XXXXXX")
trap 'rm -rf "$TMP"' EXIT

info() { :; }
success() { :; }
warn() { :; }
error() { printf 'ERROR: %s\n' "$*" >&2; }
log_msg() { :; }

# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/web/backends/nginx.sh"

detect_fcgiwrap_socket() {
    printf '/run/fcgiwrap/fcgiwrap.sock'
}

_snippet_render="$TMP/glint-snippet.render.XXXX"
cat > "$_snippet_render" <<'EOF'
location /glint/ {
    fastcgi_pass unix:/var/run/fcgiwrap.socket;
}
EOF

_before=$(cat "$_snippet_render")
if ! nginx_adjust_fcgiwrap_socket "$_snippet_render"; then
    printf 'FAIL nginx_adjust_fcgiwrap_socket returned error\n' >&2
    exit 1
fi

if [ ! -f "$_snippet_render" ]; then
    printf 'FAIL snippet path missing after adjust: %s\n' "$_snippet_render" >&2
    ls -la "$TMP" >&2 || true
    exit 1
fi

if ! grep -Fq 'unix:/run/fcgiwrap/fcgiwrap.sock' "$_snippet_render"; then
    printf 'FAIL socket path not rewritten in %s\n' "$_snippet_render" >&2
    cat "$_snippet_render" >&2
    exit 1
fi

# Must not leave a .fcgi.$$ sidecar naming pattern
_leftover=$(find "$TMP" -name '*.fcgi.*' 2>/dev/null | head -1 || true)
if [ -n "$_leftover" ]; then
    printf 'FAIL leftover .fcgi sidecar: %s\n' "$_leftover" >&2
    exit 1
fi

# Caller path variable must still name an existing file (simulate install_config)
if [ ! -s "$_snippet_render" ]; then
    printf 'FAIL snippet empty after adjust\n' >&2
    exit 1
fi

# Ensure content actually changed
_after=$(cat "$_snippet_render")
if [ "$_before" = "$_after" ]; then
    printf 'FAIL snippet content unchanged\n' >&2
    exit 1
fi

printf 'PASS nginx_adjust_fcgiwrap_socket preserves snippet path\n'
printf 'PASS fcgiwrap socket rewritten without .fcgi sidecar\n'
exit 0
