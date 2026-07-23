#!/bin/sh
# Regression: RHEL httpd auth modules get LoadModule via conf.modules.d
# (a2enmod is not available). Must not run on Debian/SUSE layouts.

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
INSTALLER_DIR="$ROOT/installer"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/glint-rhel-auth.XXXXXX")
trap 'rm -rf "$TMP"' EXIT

info() { printf 'INFO %s\n' "$*"; }
success() { :; }
warn() { :; }
error() { printf 'ERROR %s\n' "$*" >&2; }
log_msg() { :; }

mkdir -p "$TMP/httpd/conf.modules.d" "$TMP/httpd/modules" \
    "$TMP/usr/lib64/httpd/modules"
for _m in auth_basic authn_file authz_user; do
    touch "$TMP/usr/lib64/httpd/modules/mod_${_m}.so"
    ln -sfn "$TMP/usr/lib64/httpd/modules/mod_${_m}.so" \
        "$TMP/httpd/modules/mod_${_m}.so"
done

OS_ID=rhel
SELECTED_WS=apache
INSTALL_HTTP_AUTH=1
HTTPD_ROOT="$TMP/httpd"
HTTPD_MODULES_D="$TMP/httpd/conf.modules.d"
HTTPD_AUTH_MODULES_CONF="$TMP/httpd/conf.modules.d/15-glint-auth.conf"
export OS_ID SELECTED_WS INSTALL_HTTP_AUTH
export HTTPD_ROOT HTTPD_MODULES_D HTTPD_AUTH_MODULES_CONF

# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/web/backends/apache.sh"

_fail=0

# Force RHEL path; modules report as not loaded so enablement runs.
apache_uses_rhel_httpd() { return 0; }
apache_uses_debian_layout() { return 1; }
apache_is_suse() { return 1; }
apache_module_loaded() { return 1; }

# --- Case 1: uncomment commented vendor LoadModule lines ---
cat > "$HTTPD_MODULES_D/00-base.conf" <<'EOF'
#LoadModule auth_basic_module modules/mod_auth_basic.so
#LoadModule authn_file_module modules/mod_authn_file.so
#LoadModule authz_user_module modules/mod_authz_user.so
LoadModule mpm_event_module modules/mod_mpm_event.so
EOF

if ! apache_rhel_ensure_auth_loadmodules; then
    printf 'FAIL ensure auth loadmodules (uncomment case)\n' >&2
    _fail=$((_fail + 1))
fi

for _m in auth_basic authn_file authz_user; do
    if grep -Eq "^[[:space:]]*LoadModule[[:space:]]+${_m}_module[[:space:]]" \
        "$HTTPD_MODULES_D/00-base.conf"; then
        printf 'PASS uncommented %s\n' "$_m"
    else
        printf 'FAIL %s still commented in 00-base.conf\n' "$_m" >&2
        _fail=$((_fail + 1))
    fi
done

if [ -f "$HTTPD_AUTH_MODULES_CONF" ]; then
    printf 'FAIL snippet should not be needed when uncomment works\n' >&2
    _fail=$((_fail + 1))
else
    printf 'PASS no snippet when vendor lines uncommented\n'
fi

# --- Case 2: write snippet when vendor has no auth LoadModule lines ---
rm -f "$HTTPD_AUTH_MODULES_CONF"
cat > "$HTTPD_MODULES_D/00-base.conf" <<'EOF'
LoadModule mpm_event_module modules/mod_mpm_event.so
EOF

if ! apache_rhel_ensure_auth_loadmodules; then
    printf 'FAIL ensure auth loadmodules (snippet case)\n' >&2
    _fail=$((_fail + 1))
fi

if [ -f "$HTTPD_AUTH_MODULES_CONF" ] \
    && grep -Fq 'LoadModule auth_basic_module' "$HTTPD_AUTH_MODULES_CONF" \
    && grep -Fq 'LoadModule authn_file_module' "$HTTPD_AUTH_MODULES_CONF" \
    && grep -Fq 'LoadModule authz_user_module' "$HTTPD_AUTH_MODULES_CONF"; then
    printf 'PASS wrote 15-glint-auth.conf snippet\n'
else
    printf 'FAIL incomplete 15-glint-auth.conf\n' >&2
    _fail=$((_fail + 1))
fi

# --- Guards: Debian / SUSE must not use RHEL path ---
apache_uses_rhel_httpd() { return 1; }
_before=$(ls "$HTTPD_MODULES_D" | wc -l | tr -d ' ')
apache_rhel_ensure_auth_loadmodules || true
_after=$(ls "$HTTPD_MODULES_D" | wc -l | tr -d ' ')
if [ "$_before" = "$_after" ]; then
    printf 'PASS RHEL ensure is no-op when apache_uses_rhel_httpd is false\n'
else
    printf 'FAIL RHEL ensure modified files when disabled\n' >&2
    _fail=$((_fail + 1))
fi

if [ "$_fail" -ne 0 ]; then
    exit 1
fi
printf 'OK test_apache_rhel_auth_modules.sh\n'
exit 0
