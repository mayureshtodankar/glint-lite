#!/bin/sh
# EPEL: systemd PIDFile drop-in + restore conf if previously forced to /run/lighttpd.pid
# Debian/Ubuntu: never rewrite to state_dir; repair prior damage

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
INSTALLER_DIR="$ROOT/installer"
REPO_ROOT="$ROOT"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/glint-lighttpd-pid.XXXXXX")
trap 'rm -rf "$TMP"' EXIT

info() { :; }
success() { :; }
warn() { :; }
error() { printf 'ERROR: %s\n' "$*" >&2; }
log_msg() { :; }

INSTALL_DIR=/opt/glint-lite
WEB_USER=lighttpd
SELECTED_WS=lighttpd
export INSTALL_DIR WEB_USER SELECTED_WS INSTALLER_DIR REPO_ROOT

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

# Ensure Debian helper is not on PATH during EPEL tests.
mkdir -p "$TMP/bin-empty"
PATH="$TMP/bin-empty:$PATH"
export PATH

BASE="$TMP/etc/lighttpd"
DROPIN_DIR="$TMP/etc/systemd/system/lighttpd.service.d"
DROPIN="$DROPIN_DIR/glint-lite-pid.conf"
mkdir -p "$BASE" "$TMP/usr/lib/systemd/system"

# Simulate prior bad Glint fix + vendor unit mismatch (EPEL)
cat > "$BASE/lighttpd.conf" <<'EOF'
var.state_dir   = "/run/lighttpd"
server.username  = "lighttpd"
server.pid-file = "/run/lighttpd.pid"
# Glint Lite: aligned with systemd PIDFile=/run/lighttpd.pid
server.document-root = "/var/www/lighttpd"
EOF

cat > "$TMP/usr/lib/systemd/system/lighttpd.service" <<'EOF'
[Service]
PIDFile=/run/lighttpd.pid
ExecStart=/usr/sbin/lighttpd -D -f /etc/lighttpd/lighttpd.conf
EOF

assert_true 'EPEL restore conf + write drop-in' \
    lighttpd_align_systemd_pidfile "$BASE/lighttpd.conf" "$DROPIN"

assert_true 'EPEL conf uses state_dir pid again' \
    grep -Fq 'state_dir + "/lighttpd.pid"' "$BASE/lighttpd.conf"
assert_false 'EPEL forced /run/lighttpd.pid removed from conf' \
    grep -Eq '^[[:space:]]*server\.pid-file[[:space:]]*=[[:space:]]*"/run/lighttpd\.pid"' \
        "$BASE/lighttpd.conf"
assert_true 'EPEL drop-in created' [ -f "$DROPIN" ]
assert_true 'EPEL drop-in points at runtime pid' \
    grep -Fq 'PIDFile=/run/lighttpd/lighttpd.pid' "$DROPIN"

assert_true 'EPEL second align succeeds' \
    lighttpd_align_systemd_pidfile "$BASE/lighttpd.conf" "$DROPIN"
assert_true 'EPEL drop-in still present' [ -f "$DROPIN" ]

# --- Debian/Ubuntu: lighty-enable-mod present → do not rewrite stock pid ---
mkdir -p "$TMP/bin-debian"
cat > "$TMP/bin-debian/lighty-enable-mod" <<'EOF'
#!/bin/sh
exit 0
EOF
chmod +x "$TMP/bin-debian/lighty-enable-mod"
PATH="$TMP/bin-debian:$TMP/bin-empty:$PATH"
export PATH

DEB_CONF="$TMP/debian-lighttpd.conf"
DEB_DROPIN="$TMP/debian-dropin/glint-lite-pid.conf"
mkdir -p "$(dirname "$DEB_DROPIN")"
cat > "$DEB_CONF" <<'EOF'
server.modules = ( "mod_access", "mod_alias" )
server.pid-file = "/run/lighttpd.pid"
server.document-root = "/var/www/html"
EOF

assert_true 'Debian align is no-op success' \
    lighttpd_align_systemd_pidfile "$DEB_CONF" "$DEB_DROPIN"
assert_true 'Debian stock pid-file preserved' \
    grep -Eq '^[[:space:]]*server\.pid-file[[:space:]]*=[[:space:]]*"/run/lighttpd\.pid"' \
        "$DEB_CONF"
assert_false 'Debian no state_dir rewrite' \
    grep -Fq 'state_dir' "$DEB_CONF"
assert_false 'Debian no EPEL drop-in created' [ -f "$DEB_DROPIN" ]

# Repair prior Glint damage on Debian
cat > "$DEB_CONF" <<'EOF'
server.modules = ( "mod_access" )
server.pid-file = state_dir + "/lighttpd.pid"
# Glint Lite: pid under /run/lighttpd (writable after setuid)
server.document-root = "/var/www/html"
EOF
mkdir -p "$(dirname "$DEB_DROPIN")"
cat > "$DEB_DROPIN" <<'EOF'
[Service]
PIDFile=/run/lighttpd/lighttpd.pid
EOF

assert_true 'Debian repair prior damage' \
    lighttpd_align_systemd_pidfile "$DEB_CONF" "$DEB_DROPIN"
assert_true 'Debian pid restored to /run/lighttpd.pid' \
    grep -Eq '^[[:space:]]*server\.pid-file[[:space:]]*=[[:space:]]*"/run/lighttpd\.pid"' \
        "$DEB_CONF"
assert_false 'Debian drop-in removed after repair' [ -f "$DEB_DROPIN" ]

# Duplicate auth.conf include (unchanged)
cat > "$BASE/modules.conf" <<'EOF'
server.modules = (
  "mod_access",
  "mod_auth",
  "mod_authn_file",
)
include "conf.d/auth.conf"
EOF

_tmp="$TMP/modules-fixed.conf"
awk '
    /^[[:space:]]*include[[:space:]].*auth\.conf/ {
        if (!done) {
            print "# Glint Lite: disabled auth.conf include (mod_auth already in modules.conf)"
            done = 1
        }
        print "#" $0
        next
    }
    { print }
' "$BASE/modules.conf" > "$_tmp"
assert_false 'auth include no longer active' \
    grep -Eq '^[[:space:]]*include[[:space:]].*auth\.conf' "$_tmp"
assert_true 'auth include commented' \
    grep -Eq '^#[[:space:]]*include[[:space:]].*auth\.conf' "$_tmp"

if [ "$_fail" -ne 0 ]; then
    printf 'FAILED %s assertion(s)\n' "$_fail" >&2
    exit 1
fi
printf 'All lighttpd pidfile tests passed\n'
exit 0
