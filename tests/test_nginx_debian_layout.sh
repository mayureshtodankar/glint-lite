#!/bin/sh
# Debian/Ubuntu nginx: inject into loaded default_server, not sites-available alone.

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
INSTALLER_DIR="$ROOT/installer"
REPO_ROOT="$ROOT"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/glint-nginx-debian.XXXXXX")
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
# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/web/backends/nginx.sh"

_fail=0

assert_true() {
    _label=$1
    shift
    if "$@"; then
        printf 'PASS %s\n' "$_label"
    else
        printf 'FAIL %s\n' "$_label" >&2
        _fail=$((_fail + 1))
    fi
}

assert_false() {
    _label=$1
    shift
    if "$@"; then
        printf 'FAIL %s\n' "$_label" >&2
        _fail=$((_fail + 1))
    else
        printf 'PASS %s\n' "$_label"
    fi
}

# --- default_server detection ---
_def="$TMP/default-server.conf"
cat > "$_def" <<'EOF'
server {
	listen 80 default_server;
	listen [::]:80 default_server;
	server_name _;
	location / { try_files $uri =404; }
}
EOF
assert_true 'detects listen 80 default_server' nginx_site_is_http_default "$_def"

_ssl="$TMP/ssl-only.conf"
cat > "$_ssl" <<'EOF'
server {
	listen 443 ssl default_server;
	server_name _;
}
EOF
assert_false 'ignores ssl-only default_server' nginx_site_is_http_default "$_ssl"

_plain="$TMP/plain80.conf"
cat > "$_plain" <<'EOF'
server {
	listen 80;
	server_name example.com;
}
EOF
assert_false 'plain listen 80 is not default' nginx_site_is_http_default "$_plain"

# --- Inject into Ubuntu-style default (active server, commented example) ---
_ubuntu="$TMP/ubuntu-default.conf"
cat > "$_ubuntu" <<'EOF'
server {
	listen 80 default_server;
	listen [::]:80 default_server;
	root /var/www/html;
	location / {
		try_files $uri $uri/ =404;
	}
	#location ~ /\.ht {
	#	deny all;
	#}
}

#server {
#	listen 80;
#	server_name example.com;
#	location / {
#		try_files $uri $uri/ =404;
#	}
#}
EOF
_out="$TMP/ubuntu-injected.conf"
assert_true 'inject into ubuntu default' nginx_write_site_with_include "$_ubuntu" "$_out"
assert_true 'include directive present' grep -Fq "$NGINX_INCLUDE_DIRECTIVE" "$_out"
assert_true 'glint marker present' grep -Fq 'Glint Lite (managed by install.sh)' "$_out"
# Include must sit inside the first (active) server block — before its closing brace,
# and before the commented #server example.
_line=$(grep -n 'include /etc/nginx/snippets/glint-lite.conf;' "$_out" | head -1 | cut -d: -f1)
_commented=$(grep -n '^#server {' "$_out" | head -1 | cut -d: -f1)
assert_true 'include before commented server example' \
    test "$_line" -lt "$_commented"

# --- No server block → inject must not invent an include ---
_empty="$TMP/empty.conf"
printf '# just a comment\n' > "$_empty"
_empty_out="$TMP/empty-out.conf"
nginx_write_site_with_include "$_empty" "$_empty_out"
assert_false 'no include without server block' \
    grep -Fq "$NGINX_INCLUDE_DIRECTIVE" "$_empty_out"

# --- Symlink resolve keeps editable real path ---
_real="$TMP/sites-available/default"
_link="$TMP/sites-enabled/default"
mkdir -p "$TMP/sites-available" "$TMP/sites-enabled"
printf 'server { listen 80 default_server; }\n' > "$_real"
ln -sf "$_real" "$_link"
assert_true 'resolve symlink to real file' \
    test "$(nginx_resolve_conf_path "$_link")" = "$_real"

if [ "$_fail" -ne 0 ]; then
    printf 'FAILED %s assertion(s)\n' "$_fail" >&2
    exit 1
fi
printf 'OK test_nginx_debian_layout.sh\n'
exit 0
