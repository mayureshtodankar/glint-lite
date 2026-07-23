#!/bin/sh
# lighty-enable-mod exit 2 (already enabled) must not be treated as failure

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
INSTALLER_DIR="$ROOT/installer"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/glint-lighty-rc.XXXXXX")
trap 'rm -rf "$TMP"' EXIT

info() { :; }
success() { :; }
warn() { :; }
error() { printf 'ERROR: %s\n' "$*" >&2; }
log_msg() { :; }
print_verify() { :; }

INSTALL_DIR=/opt/glint-lite
WEB_USER=www-data
SELECTED_WS=lighttpd
INSTALL_HTTP_AUTH=0
export INSTALL_DIR WEB_USER SELECTED_WS INSTALL_HTTP_AUTH INSTALLER_DIR

mkdir -p "$TMP/bin" "$TMP/etc/lighttpd/conf-available" "$TMP/etc/lighttpd/conf-enabled"
cat > "$TMP/bin/lighty-enable-mod" <<'EOF'
#!/bin/sh
# Simulate Debian: already enabled → exit 2
printf 'already enabled\n'
printf 'Run "service lighttpd force-reload" to enable changes\n'
exit 2
EOF
chmod +x "$TMP/bin/lighty-enable-mod"
PATH="$TMP/bin:$PATH"
export PATH

# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/web/backends/lighttpd.sh"

# Stub detection: pretend module is loaded after enable attempt
lighttpd_mod_loaded() { return 0; }
lighttpd_mod_binary_available() { return 0; }
lighttpd_needs_suse_module_setup() { return 1; }
lighttpd_conf_available_for_mod() {
    printf '%s/etc/lighttpd/conf-available/10-%s.conf' "$TMP" "$1"
}
lighttpd_mod_enable_symlink() { return 0; }
lighttpd_add_server_module() { return 1; }

if enable_lighttpd_mod cgi; then
    printf 'PASS lighty-enable-mod exit 2 treated as success\n'
else
    printf 'FAIL lighty-enable-mod exit 2 treated as failure\n' >&2
    exit 1
fi
exit 0
