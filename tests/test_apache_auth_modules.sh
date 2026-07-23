#!/bin/sh
# Regression: --auth must include auth_* in SUSE module list;
# CGI HTTP probe must treat 401 as success when auth is enabled.

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
INSTALLER_DIR="$ROOT/installer"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/glint-apache-auth.XXXXXX")
trap 'rm -rf "$TMP"' EXIT

# Stubs
info() { :; }
success() { :; }
warn() { :; }
error() { printf 'ERROR: %s\n' "$*" >&2; }
log_msg() { :; }
apache_collect_diagnostics() { :; }

# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/web/backends/apache.sh"

_fail=0

# --- auth_htpasswd_path prefers /etc for Apache ---
# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/web/auth.sh"
SELECTED_WS=apache
INSTALL_DIR=/opt/glint-lite
_path=$(auth_htpasswd_path)
case "$_path" in
    /etc/apache2/glint-lite.htpasswd|/etc/httpd/glint-lite.htpasswd|/opt/glint-lite/config/htpasswd)
        printf 'PASS apache AuthUserFile path %s\n' "$_path"
        ;;
    *)
        printf 'FAIL unexpected apache AuthUserFile path: %s\n' "$_path" >&2
        _fail=$((_fail + 1))
        ;;
esac
SELECTED_WS=lighttpd
_path=$(auth_htpasswd_path)
if [ -d /etc/lighttpd ]; then
    if [ "$_path" = "/etc/lighttpd/glint-lite.htpasswd" ]; then
        printf 'PASS lighttpd AuthUserFile under /etc/lighttpd\n'
    else
        printf 'FAIL lighttpd AuthUserFile unexpected: %s\n' "$_path" >&2
        _fail=$((_fail + 1))
    fi
elif [ "$_path" = "/opt/glint-lite/config/htpasswd" ]; then
    printf 'PASS lighttpd AuthUserFile falls back to install tree\n'
else
    printf 'FAIL lighttpd AuthUserFile unexpected: %s\n' "$_path" >&2
    _fail=$((_fail + 1))
fi
SELECTED_WS=apache

# --- apache_suse_module_list respects CLI --auth before INSTALL_HTTP_AUTH ---
INSTALL_HTTP_AUTH=0
CLI_HTTP_AUTH=1
_list=$(apache_suse_module_list)
case " $_list " in
    *" auth_basic "*|*" authn_file "*|*" authz_user "*)
        printf 'PASS suse module list includes auth with CLI_HTTP_AUTH\n'
        ;;
    *)
        printf 'FAIL suse module list missing auth modules: %s\n' "$_list" >&2
        _fail=$((_fail + 1))
        ;;
esac

INSTALL_HTTP_AUTH=0
CLI_HTTP_AUTH=0
_list=$(apache_suse_module_list)
case " $_list " in
    *" auth_basic "*)
        printf 'FAIL suse module list has auth without --auth: %s\n' "$_list" >&2
        _fail=$((_fail + 1))
        ;;
    *)
        printf 'PASS suse module list omits auth without --auth\n'
        ;;
esac

INSTALL_HTTP_AUTH=1
CLI_HTTP_AUTH=0
_list=$(apache_suse_module_list)
case " $_list " in
    *" auth_basic "*)
        printf 'PASS suse module list includes auth with INSTALL_HTTP_AUTH\n'
        ;;
    *)
        printf 'FAIL suse module list missing auth with INSTALL_HTTP_AUTH: %s\n' "$_list" >&2
        _fail=$((_fail + 1))
        ;;
esac

# --- Mock curl in workspace (sandbox-safe) ---
mkdir -p "$TMP/bin"
cat > "$TMP/bin/curl" <<'EOF'
#!/bin/sh
_has_auth=0
_prev=""
for _a in "$@"; do
    if [ "$_prev" = "-u" ]; then
        _has_auth=1
    fi
    _prev=$_a
done
# Honor -w '%{http_code}' by printing only the code on stdout
if [ "$_has_auth" -eq 1 ]; then
    printf '200'
else
    printf '401'
fi
exit 0
EOF
chmod +x "$TMP/bin/curl"
PATH="$TMP/bin:$PATH"
export PATH

INSTALL_HTTP_AUTH=1
CLI_HTTP_AUTH=0
AUTH_VERIFY_PASSWORD="secret"
AUTH_USERNAME="admin"
INSTALL_DIR="/opt/glint-lite"
APACHE_CGI_SYMLINK="/srv/www/cgi-bin/glint"
HTTP_VERIFY_TIMEOUT=1

if apache_backend_verify_cgi_http; then
    printf 'PASS CGI verify accepts 401 then 200 with credentials\n'
else
    printf 'FAIL CGI verify with auth should succeed on 401+200\n' >&2
    _fail=$((_fail + 1))
fi

# Unauthenticated 200 with auth enabled must fail (bypass)
cat > "$TMP/bin/curl" <<'EOF'
#!/bin/sh
printf '200'
exit 0
EOF
AUTH_VERIFY_PASSWORD=""
if apache_backend_verify_cgi_http; then
    printf 'FAIL CGI verify should reject auth bypass (200 without creds)\n' >&2
    _fail=$((_fail + 1))
else
    printf 'PASS CGI verify rejects auth bypass\n'
fi

if [ "$_fail" -ne 0 ]; then
    exit 1
fi
exit 0
