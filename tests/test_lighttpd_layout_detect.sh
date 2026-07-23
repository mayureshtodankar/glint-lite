#!/bin/sh
# Lighttpd layout detection must follow active config, not OS_ID.

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
INSTALLER_DIR="$ROOT/installer"
REPO_ROOT="$ROOT"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/glint-ltpd-layout.XXXXXX")
trap 'rm -rf "$TMP"' EXIT

info() { :; }
success() { :; }
warn() { :; }
error() { printf 'ERROR: %s\n' "$*" >&2; }
log_msg() { :; }

INSTALL_DIR=/opt/glint-lite
WEB_USER=lighttpd
SELECTED_WS=lighttpd
OS_ID=ubuntu
export INSTALL_DIR WEB_USER SELECTED_WS OS_ID INSTALLER_DIR REPO_ROOT

# Ensure Debian tooling is not on PATH for RPM-style cases.
PATH="/usr/bin:/bin"
export PATH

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

# --- safe_mv refuses identical paths ---
_same="$TMP/same.conf"
printf 'x\n' > "$_same"
assert_false 'safe_mv refuses src==dst' lighttpd_safe_mv "$_same" "$_same"

# --- Debian layout: conf-enabled via include_shell ---
_deb="$TMP/debian"
mkdir -p "$_deb/conf-available" "$_deb/conf-enabled"
cat > "$_deb/lighttpd.conf" <<'EOF'
server.document-root = "/var/www/html"
include_shell "/usr/share/lighttpd/include-conf-enabled.pl"
EOF
LIGHTTPD_LAYOUT=""
lighttpd_detect_layout "$_deb/lighttpd.conf"
assert_eq 'debian layout' 'conf-enabled' "$LIGHTTPD_LAYOUT"

# --- Ubuntu absolute conf-enabled ---
_ubu="$TMP/ubuntu"
mkdir -p "$_ubu/conf-enabled"
cat > "$_ubu/lighttpd.conf" <<'EOF'
include "/etc/lighttpd/conf-enabled/*.conf"
EOF
LIGHTTPD_LAYOUT=""
# Force path-based: file has conf-enabled include → conf-enabled even without dirs
lighttpd_detect_layout "$_ubu/lighttpd.conf"
assert_eq 'ubuntu absolute conf-enabled' 'conf-enabled' "$LIGHTTPD_LAYOUT"

# --- openSUSE / SLES: modules.conf + relative include + conflicting conf-enabled ---
# This is the SLES 16 failure mode when conf-enabled shifts include basedir.
_sles="$TMP/sles"
mkdir -p "$_sles/conf.d" "$_sles/conf-enabled"
cat > "$_sles/modules.conf" <<'EOF'
server.modules += (
#  "mod_cgi",
#  "mod_alias",
  "mod_access",
)
#include "conf.d/cgi.conf"
EOF
cat > "$_sles/lighttpd.conf" <<'EOF'
include "modules.conf"
include "conf-enabled/*.conf"
server.document-root = "/srv/www/htdocs"
EOF
# Place a file so conf-enabled glob would match (shifts basedir on real lighttpd).
printf '# placeholder\n' > "$_sles/conf-enabled/zz-empty.conf"

OS_ID=ubuntu
LIGHTTPD_LAYOUT=""
lighttpd_detect_layout "$_sles/lighttpd.conf"
assert_eq 'sles modules-conf wins over OS_ID=ubuntu' 'modules-conf' "$LIGHTTPD_LAYOUT"
assert_eq 'sles modules file' "$_sles/modules.conf" "$LIGHTTPD_MODULES_FILE"

# Disable conf-enabled include must rewrite the real main conf (not tmp==tmp).
assert_true 'disable conf-enabled on sles fixture' \
    lighttpd_disable_conf_enabled_include_suse "$_sles/lighttpd.conf"
assert_false 'conf-enabled glob inactive after disable' \
    lighttpd_conf_includes_conf_enabled_glob "$_sles/lighttpd.conf"
assert_true 'disable marker present' \
    grep -Fq 'Glint Lite: disabled conf-enabled' "$_sles/lighttpd.conf"

# Absolutize relative modules.conf
# Restore a relative include after disable for absolutize test
_sles2="$TMP/sles2"
mkdir -p "$_sles2/conf.d"
printf 'server.modules += ("mod_access")\n' > "$_sles2/modules.conf"
# Copy modules into /etc path expected by absolutize helper — use wrapper via sed on fixture.
# lighttpd_absolutize_modules_conf_include hardcodes /etc/lighttpd/modules.conf existence.
# Test the rewrite logic against a temp copy with a stub that only needs modules.conf present
# at the hardcoded path OR we exercise ensure_conf_enabled_glob_safe path via disable only.
#
# Cover ensure_conf_enabled_glob_safe end-to-end with a writable fake tree by
# temporarily pointing LIGHTTPD_MAIN_CONF and using disable+detect only.

# --- openSUSE without conf-enabled ---
_leap="$TMP/leap"
mkdir -p "$_leap/conf.d"
printf 'server.modules += ("mod_access")\n' > "$_leap/modules.conf"
cat > "$_leap/lighttpd.conf" <<'EOF'
include "modules.conf"
EOF
OS_ID=fedora
LIGHTTPD_LAYOUT=""
lighttpd_detect_layout "$_leap/lighttpd.conf"
assert_eq 'opensuse-like modules-conf' 'modules-conf' "$LIGHTTPD_LAYOUT"

# --- conf.d blanket include ---
_confd="$TMP/confd"
mkdir -p "$_confd/conf.d"
cat > "$_confd/lighttpd.conf" <<'EOF'
server.document-root = "/var/www"
include "conf.d/*.conf"
EOF
LIGHTTPD_LAYOUT=""
lighttpd_detect_layout "$_confd/lighttpd.conf"
assert_eq 'conf.d blanket layout' 'conf.d' "$LIGHTTPD_LAYOUT"

# --- direct server.modules ---
_direct="$TMP/direct"
mkdir -p "$_direct"
cat > "$_direct/lighttpd.conf" <<'EOF'
server.modules = (
  "mod_access",
  "mod_cgi"
)
server.document-root = "/var/www"
EOF
LIGHTTPD_LAYOUT=""
lighttpd_detect_layout "$_direct/lighttpd.conf"
assert_eq 'direct modules layout' 'direct' "$LIGHTTPD_LAYOUT"

# --- needs_suse_module_setup follows layout, not OS ---
OS_ID=sles
LIGHTTPD_LAYOUT=conf-enabled
assert_false 'needs_suse false for conf-enabled even on sles OS' \
    lighttpd_needs_suse_module_setup

LIGHTTPD_LAYOUT=modules-conf
assert_true 'needs_suse true for modules-conf' lighttpd_needs_suse_module_setup

# --- Combined repair: conf-enabled + relative modules.conf ---
_sles3="$TMP/sles3"
mkdir -p "$_sles3/conf.d" "$_sles3/conf-enabled"
printf 'server.modules += ("mod_access")\n' > "$_sles3/modules.conf"
cat > "$_sles3/lighttpd.conf" <<'EOF'
include "modules.conf"
include "conf-enabled/*.conf"
server.document-root = "/srv/www/htdocs"
EOF
printf '# x\n' > "$_sles3/conf-enabled/zz.conf"
assert_true 'repair sles basedir conflict' \
    lighttpd_repair_conf_enabled_modules_basedir "$_sles3/lighttpd.conf"
assert_false 'repair disabled conf-enabled' \
    lighttpd_conf_includes_conf_enabled_glob "$_sles3/lighttpd.conf"
assert_true 'repair kept relative modules.conf' \
    grep -Eq '^[[:space:]]*include[[:space:]]+"modules\.conf"' "$_sles3/lighttpd.conf"
assert_false 'repair removed absolute modules.conf' \
    grep -Eq '^[[:space:]]*include[[:space:]]+".*/modules\.conf"' "$_sles3/lighttpd.conf"
assert_true 'repair marker present' \
    grep -Fq 'layout repair' "$_sles3/lighttpd.conf"

# Revert prior absolute include left by older Glint builds.
_sles4="$TMP/sles4"
mkdir -p "$_sles4/conf.d"
printf 'server.modules += ("mod_access")\n' > "$_sles4/modules.conf"
cat > "$_sles4/lighttpd.conf" <<EOF
include "$_sles4/modules.conf"
server.document-root = "/srv/www/htdocs"
EOF
assert_true 'repair reverts absolute modules include' \
    lighttpd_repair_conf_enabled_modules_basedir "$_sles4/lighttpd.conf"
assert_true 'absolute reverted to relative' \
    grep -Eq '^[[:space:]]*include[[:space:]]+"modules\.conf"' "$_sles4/lighttpd.conf"

# --- Snippet install path: modules-conf → conf.d (no conf-available) ---
_epel="$TMP/epel-snip"
mkdir -p "$_epel/conf.d"
printf 'server.modules += ("mod_access")\n' > "$_epel/modules.conf"
cat > "$_epel/lighttpd.conf" <<'EOF'
include "modules.conf"
server.document-root = "/var/www/lighttpd"
EOF
LIGHTTPD_LAYOUT=""
lighttpd_detect_layout "$_epel/lighttpd.conf"
assert_eq 'epel layout modules-conf' 'modules-conf' "$LIGHTTPD_LAYOUT"
assert_eq 'cgi snippet under conf.d' \
    "/etc/lighttpd/conf.d/${LIGHTTPD_CGI_CONF_NAME}" \
    "$(lighttpd_glint_snippet_path "$LIGHTTPD_CGI_CONF_NAME")"
assert_eq 'app snippet under conf.d' \
    "/etc/lighttpd/conf.d/${LIGHTTPD_CONF_NAME}" \
    "$(lighttpd_glint_snippet_path "$LIGHTTPD_CONF_NAME")"

# Debian conf-enabled → conf-available
LIGHTTPD_LAYOUT=conf-enabled
assert_eq 'debian cgi snippet under conf-available' \
    "/etc/lighttpd/conf-available/${LIGHTTPD_CGI_CONF_NAME}" \
    "$(lighttpd_glint_snippet_path "$LIGHTTPD_CGI_CONF_NAME")"

# Render must not require conf-available (regression: RHEL ENOENT on .render.$$)
_rend_tmp=$(mktemp "$TMP/cgi_render.XXXXXX")
assert_true 'cgi template renders to /tmp without conf-available' \
    render_lighttpd_cgi_template \
        "$INSTALLER_DIR/templates/lighttpd/15-glint-cgi.conf.in" \
        "$_rend_tmp" \
        'cgi.assign = ( ".sh" => "/bin/sh" )' \
        ''
assert_true 'rendered cgi.assign present' \
    grep -Fq 'cgi.assign' "$_rend_tmp"

# App routing checks must find snippets outside conf-available (modules-conf).
_app_fix="$TMP/95-glint-lite.conf"
cat > "$_app_fix" <<'EOF'
url.rewrite-once = (
  "^/glint/?$" => "/cgi-bin/glint/dashboard.sh",
  "^/glint/(.*)$" => "/cgi-bin/glint/$1",
)
EOF
LIGHTTPD_LAYOUT=conf-enabled
LIGHTTPD_CONF_AVAILABLE="$_app_fix"
LIGHTTPD_CONF_ENABLED="/no/such/conf-enabled/95-glint-lite.conf"
assert_true 'rewrites found via available path' lighttpd_rewrites_use_cgi_path
assert_false 'glint not aliased to cgi-bin' lighttpd_glint_cgi_alias_exposed

LIGHTTPD_LAYOUT=modules-conf
LIGHTTPD_CONF_AVAILABLE="/no/such/conf-available/95-glint-lite.conf"
LIGHTTPD_CONF_ENABLED="$_app_fix"
assert_eq 'modules-conf app path' \
    "/etc/lighttpd/conf.d/${LIGHTTPD_CONF_NAME}" \
    "$(lighttpd_glint_snippet_path "$LIGHTTPD_CONF_NAME")"
assert_true 'rewrites found via enabled/fallback path' lighttpd_rewrites_use_cgi_path

if [ "$_fail" -ne 0 ]; then
    exit 1
fi
printf 'OK test_lighttpd_layout_detect.sh\n'
exit 0
