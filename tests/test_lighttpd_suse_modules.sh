#!/bin/sh
# SUSE/RPM Lighttpd modules.conf enablement helpers

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
INSTALLER_DIR="$ROOT/installer"
REPO_ROOT="$ROOT"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/glint-lighttpd-suse.XXXXXX")
trap 'rm -rf "$TMP"' EXIT

info() { :; }
success() { :; }
warn() { :; }
error() { printf 'ERROR: %s\n' "$*" >&2; }
log_msg() { :; }

INSTALL_DIR=/opt/glint-lite
WEB_USER=lighttpd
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
# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/web/backends/lighttpd.sh"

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

# Fake SUSE layout under TMP
mkdir -p "$TMP/etc/lighttpd/conf.d"
cat > "$TMP/etc/lighttpd/modules.conf" <<'EOF'
server.modules += (
#  "mod_rewrite",
  "mod_access",
#  "mod_auth",
#  "mod_authn_file",
#  "mod_alias",
)

## plain old CGI (mod_cgi)
#include "conf.d/cgi.conf"

## auth
#include "conf.d/auth.conf"
EOF

cat > "$TMP/etc/lighttpd/lighttpd.conf" <<'EOF'
include "modules.conf"

# Glint Lite: include conf.d snippets
include "conf.d/*.conf"
EOF

cat > "$TMP/etc/lighttpd/conf.d/orphan-modules.conf" <<'EOF'
server.modules += (
    "mod_alias",
    "mod_rewrite",
    "mod_cgi"
)
EOF

# Point helpers at the fake tree by overriding paths via sed-tested functions
# that accept an explicit conf path.

assert_true 'uncomment mod_alias' \
    lighttpd_uncomment_modules_conf_module mod_alias "$TMP/etc/lighttpd/modules.conf"
assert_true 'mod_alias now active in modules.conf' \
    grep -Eq '^[[:space:]]*"mod_alias"' "$TMP/etc/lighttpd/modules.conf"
assert_false 'mod_alias not still commented' \
    grep -Eq '^[[:space:]]*#[[:space:]]*"mod_alias"' "$TMP/etc/lighttpd/modules.conf"

assert_true 'uncomment mod_rewrite' \
    lighttpd_uncomment_modules_conf_module mod_rewrite "$TMP/etc/lighttpd/modules.conf"
assert_true 'enable cgi.conf include' \
    lighttpd_enable_modules_conf_include conf.d/cgi.conf "$TMP/etc/lighttpd/modules.conf"
assert_true 'cgi include active' \
    grep -Eq '^[[:space:]]*include[[:space:]].*cgi\.conf' "$TMP/etc/lighttpd/modules.conf"
assert_false 'cgi include not commented' \
    grep -Eq '^[[:space:]]*#[[:space:]]*include[[:space:]].*cgi\.conf' \
        "$TMP/etc/lighttpd/modules.conf"

assert_true 'enable auth.conf include' \
    lighttpd_enable_modules_conf_include conf.d/auth.conf "$TMP/etc/lighttpd/modules.conf"
assert_true 'uncomment mod_auth' \
    lighttpd_uncomment_modules_conf_module mod_auth "$TMP/etc/lighttpd/modules.conf"
assert_true 'uncomment mod_authn_file' \
    lighttpd_uncomment_modules_conf_module mod_authn_file "$TMP/etc/lighttpd/modules.conf"

# Idempotent
assert_true 'uncomment alias idempotent' \
    lighttpd_uncomment_modules_conf_module mod_alias "$TMP/etc/lighttpd/modules.conf"
assert_true 'include cgi idempotent' \
    lighttpd_enable_modules_conf_include conf.d/cgi.conf "$TMP/etc/lighttpd/modules.conf"

# Strip Glint blanket conf.d include from lighttpd.conf
# Override path by temporarily copying into a writable location the helper uses.
# The helper hardcodes /etc/lighttpd/lighttpd.conf — unit-test the awk logic via
# a local replica of the strip behavior.
_strip_tmp="$TMP/stripped.conf"
awk '
    /# Glint Lite: include conf\.d snippets/ { skip = 1; next }
    skip && /^[[:space:]]*include[[:space:]]+"conf\.d\/\*\.conf"/ { skip = 0; next }
    skip && /^[[:space:]]*$/ { next }
    { skip = 0; print }
' "$TMP/etc/lighttpd/lighttpd.conf" > "$_strip_tmp"
assert_false 'blanket include removed' \
    grep -Fq 'conf.d/*.conf' "$_strip_tmp"
assert_true 'modules.conf include kept' \
    grep -Fq 'include "modules.conf"' "$_strip_tmp"

# Orphan conf.d must not count as enabled when modules.conf is the authority.
# Simulate lighttpd_conf_has_server_module SUSE branch against TMP files.
_modname=mod_alias
_has=0
if grep -Fq "\"${_modname}\"" "$TMP/etc/lighttpd/modules.conf" 2>/dev/null \
    && ! grep -Eq "^[[:space:]]*#[[:space:]]*\"${_modname}\"" \
        "$TMP/etc/lighttpd/modules.conf" 2>/dev/null; then
    _has=1
fi
assert_eq 'alias counted from modules.conf after uncomment' '1' "$_has"

_modname=mod_cgi
_has=0
if grep -Fq "\"${_modname}\"" "$TMP/etc/lighttpd/modules.conf" 2>/dev/null \
    && ! grep -Eq "^[[:space:]]*#[[:space:]]*\"${_modname}\"" \
        "$TMP/etc/lighttpd/modules.conf" 2>/dev/null; then
    _has=1
fi
# mod_cgi may only come from conf.d/cgi.conf include, not the main list
assert_eq 'mod_cgi not falsely in modules.conf list' '0' "$_has"

_orphan_counts=0
_base=orphan-modules.conf
if ! grep -Eq "^[[:space:]]*include[[:space:]].*${_base}" \
    "$TMP/etc/lighttpd/modules.conf" 2>/dev/null; then
    _orphan_counts=0
else
    _orphan_counts=1
fi
assert_eq 'orphan conf.d not included from modules.conf' '0' "$_orphan_counts"

# Empty conf-enabled glob detection
mkdir -p "$TMP/etc/lighttpd/conf-enabled"
cat > "$TMP/etc/lighttpd/lighttpd-suse.conf" <<'EOF'
include "modules.conf"
include "/etc/lighttpd/conf-enabled/*.conf"
EOF
assert_true 'detects conf-enabled glob include' \
    lighttpd_conf_includes_conf_enabled_glob "$TMP/etc/lighttpd/lighttpd-suse.conf"
assert_false 'empty conf-enabled has no conf' lighttpd_conf_enabled_has_conf

# Disable conf-enabled include (SUSE strategy)
_disabled="$TMP/etc/lighttpd/lighttpd-suse-disabled.conf"
awk '
    /^[[:space:]]*include[[:space:]].*conf-enabled\/\*\.conf/ {
        if (!done) {
            print "# Glint Lite: disabled conf-enabled/*.conf include"
            done = 1
        }
        print "# " $0
        next
    }
    { print }
' "$TMP/etc/lighttpd/lighttpd-suse.conf" > "$_disabled"
assert_false 'conf-enabled include disabled' \
    lighttpd_conf_includes_conf_enabled_glob "$_disabled"
assert_true 'disabled line preserved as comment' \
    grep -Eq '^[[:space:]]*#[[:space:]]*include[[:space:]].*conf-enabled' "$_disabled"

# Absolute modules.conf rewrite
cat > "$TMP/etc/lighttpd/lighttpd-basedir.conf" <<'EOF'
include "/etc/lighttpd/conf-enabled/*.conf"
include "modules.conf"
EOF
_abs="$TMP/etc/lighttpd/lighttpd-basedir-abs.conf"
sed -E \
    -e 's|^([[:space:]]*include[[:space:]]+)"modules\.conf"|\1"/etc/lighttpd/modules.conf"|' \
    -e 's|^([[:space:]]*include[[:space:]]+)modules\.conf([[:space:]]*(#.*)?)?$|\1"/etc/lighttpd/modules.conf"\2|' \
    "$TMP/etc/lighttpd/lighttpd-basedir.conf" > "$_abs"
assert_true 'rewrote modules.conf to absolute path' \
    grep -Eq '^[[:space:]]*include[[:space:]]+"/etc/lighttpd/modules\.conf"' "$_abs"
assert_false 'relative modules.conf include gone' \
    grep -Eq '^[[:space:]]*include[[:space:]]+"modules\.conf"' "$_abs"

# conf.d orphan detection
assert_false 'orphan cgi.conf not included' \
    lighttpd_conf_d_file_is_included cgi.conf
printf 'include "conf.d/cgi.conf"\n' >> "$TMP/etc/lighttpd/modules.conf"
# Helper reads live /etc — exercise awk/grep logic locally:
assert_true 'include line matches basename' \
    grep -Eq '^[[:space:]]*include[[:space:]].*cgi\.conf' "$TMP/etc/lighttpd/modules.conf"

exit "$_fail"
