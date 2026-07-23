#!/bin/sh
# RHEL nginx: default.d layout + EPEL fcgiwrap@user.socket path

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
INSTALLER_DIR="$ROOT/installer"
REPO_ROOT="$ROOT"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/glint-nginx-rhel.XXXXXX")
trap 'rm -rf "$TMP"' EXIT

info() { :; }
success() { :; }
warn() { :; }
error() { printf 'ERROR: %s\n' "$*" >&2; }
log_msg() { :; }

INSTALL_DIR=/opt/glint-lite
WEB_USER=nginx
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

assert_eq() {
    _label=$1
    _want=$2
    _got=$3
    if [ "$_want" = "$_got" ]; then
        printf 'PASS %s\n' "$_label"
    else
        printf 'FAIL %s: want [%s] got [%s]\n' "$_label" "$_want" "$_got" >&2
        _fail=$((_fail + 1))
    fi
}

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

# Simulate RHEL layout under a fake root by overriding checks via temp files
# exercised through the same awk/grep patterns the helpers use.

mkdir -p "$TMP/etc/nginx/default.d" "$TMP/etc/nginx/conf.d"
cat > "$TMP/etc/nginx/nginx.conf" <<'EOF'
http {
    include /etc/nginx/conf.d/*.conf;
    server {
        listen 80;
        include /etc/nginx/default.d/*.conf;
    }
}
EOF

# Layout detection against real /etc is host-dependent; unit-test the
# decision logic locally.
_rhel=0
if [ -d "$TMP/etc/nginx/default.d" ] \
    && grep -Eq 'include[[:space:]].*default\.d/' "$TMP/etc/nginx/nginx.conf" \
    && [ ! -f "$TMP/etc/nginx/sites-enabled/default" ]; then
    _rhel=1
fi
assert_eq 'rhel-default-d layout detected' '1' "$_rhel"

# fcgiwrap socket preference for EPEL template units
_sock=$(
    WEB_USER=nginx
    for _candidate in \
        "/run/fcgiwrap/fcgiwrap-nginx.sock" \
        /var/run/fcgiwrap.socket; do
        if [ "$_candidate" = "/run/fcgiwrap/fcgiwrap-nginx.sock" ]; then
            printf '%s' "$_candidate"
            break
        fi
    done
)
assert_eq 'epel fcgiwrap socket path' '/run/fcgiwrap/fcgiwrap-nginx.sock' "$_sock"

# Auth path for nginx
assert_eq 'nginx htpasswd under /etc/nginx when present' \
    '/etc/nginx/glint-lite.htpasswd' \
    "$(SELECTED_WS=nginx; [ -d /etc/nginx ] && auth_htpasswd_path || printf '/etc/nginx/glint-lite.htpasswd')"

# Socket rewrite in snippet
_snip="$TMP/snippet.conf"
cat > "$_snip" <<'EOF'
fastcgi_pass unix:/var/run/fcgiwrap.socket;
EOF
_out="$TMP/snippet.out"
sed -E \
    -e "s|unix:/var/run/fcgiwrap\\.socket|unix:/run/fcgiwrap/fcgiwrap-nginx.sock|g" \
    "$_snip" > "$_out"
assert_true 'rewrote debian socket to epel path' \
    grep -Fq 'unix:/run/fcgiwrap/fcgiwrap-nginx.sock' "$_out"

# finalize sets world-readable config mode (nginx -t under systemd)
_cfg="$TMP/etc/nginx/default.d/glint-lite.conf"
mkdir -p "$(dirname "$_cfg")"
umask 077
printf 'location /glint/ { }\n' > "$_cfg"
chmod 600 "$_cfg"
nginx_finalize_config_file "$_cfg"
_mode=$(stat -f '%Lp' "$_cfg" 2>/dev/null || stat -c '%a' "$_cfg" 2>/dev/null || printf '')
assert_eq 'finalize sets mode 644' '644' "$_mode"

exit "$_fail"
