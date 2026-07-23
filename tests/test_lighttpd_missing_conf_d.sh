#!/bin/sh
# EPEL/RHEL: disable active includes of missing conf.d snippets (e.g. fastcgi.conf)

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
INSTALLER_DIR="$ROOT/installer"
REPO_ROOT="$ROOT"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/glint-lighttpd-missinc.XXXXXX")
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

BASE="$TMP/etc/lighttpd"
mkdir -p "$BASE/conf.d"

# Present snippet must stay active; missing fastcgi must be commented.
cat > "$BASE/conf.d/cgi.conf" <<'EOF'
cgi.assign = ( ".sh" => "/bin/sh" )
EOF

cat > "$BASE/modules.conf" <<'EOF'
server.modules += (
  "mod_access",
)

## plain old CGI (mod_cgi)
include "conf.d/cgi.conf"

## FastCGI (package not installed on minimal EPEL lighttpd)
include conf_dir + "/conf.d/fastcgi.conf"

## already commented — leave alone
#include "conf.d/status.conf"
EOF

cat > "$BASE/lighttpd.conf" <<'EOF'
include "modules.conf"
include "conf.d/missing-from-main.conf"
EOF

assert_true 'disable missing conf.d includes' \
    lighttpd_disable_missing_conf_d_includes "$BASE"

assert_true 'cgi include still active' \
    grep -Eq '^[[:space:]]*include[[:space:]].*conf\.d/cgi\.conf' "$BASE/modules.conf"
assert_false 'fastcgi include no longer active' \
    grep -Eq '^[[:space:]]*include[[:space:]].*fastcgi\.conf' "$BASE/modules.conf"
assert_true 'fastcgi include commented' \
    grep -Eq '^[[:space:]]*#.*include.*fastcgi\.conf' "$BASE/modules.conf"
assert_true 'glint marker for fastcgi' \
    grep -Fq 'disabled missing include (fastcgi.conf)' "$BASE/modules.conf"
assert_true 'pre-commented status include unchanged' \
    grep -Eq '^#include "conf\.d/status\.conf"' "$BASE/modules.conf"

assert_false 'missing main include no longer active' \
    grep -Eq '^[[:space:]]*include[[:space:]].*missing-from-main\.conf' \
        "$BASE/lighttpd.conf"
assert_true 'missing main include commented' \
    grep -Eq '^[[:space:]]*#.*include.*missing-from-main\.conf' \
        "$BASE/lighttpd.conf"

# Idempotent
assert_true 'second pass is no-op success' \
    lighttpd_disable_missing_conf_d_includes "$BASE"
assert_true 'cgi still active after second pass' \
    grep -Eq '^[[:space:]]*include[[:space:]].*conf\.d/cgi\.conf' "$BASE/modules.conf"
_fcgi_count=$(grep -c 'disabled missing include (fastcgi.conf)' "$BASE/modules.conf" || true)
assert_true 'fastcgi marker not duplicated' \
    [ "$_fcgi_count" -eq 1 ]

# Absolute path form used by some EPEL builds (error reports full path).
cat > "$BASE/modules.conf" <<'EOF'
server.modules += (
  "mod_access",
)
include "conf.d/cgi.conf"
include "/etc/lighttpd/conf.d/fastcgi.conf"
EOF
# Existence check must use the absolute path from the include line when present,
# not only base_dir/conf.d/basename (base_dir may be a test fixture tree).
assert_true 'disable absolute missing fastcgi include' \
    lighttpd_disable_missing_conf_d_includes "$BASE"
assert_false 'absolute fastcgi include no longer active' \
    grep -Eq '^[[:space:]]*include[[:space:]]+"/etc/lighttpd/conf\.d/fastcgi\.conf"' \
        "$BASE/modules.conf"
assert_true 'absolute fastcgi include commented' \
    grep -Eq '^[[:space:]]*#.*include.*fastcgi\.conf' "$BASE/modules.conf"
assert_true 'cgi still active after absolute disable' \
    grep -Eq '^[[:space:]]*include[[:space:]].*conf\.d/cgi\.conf' "$BASE/modules.conf"

exit "$_fail"
