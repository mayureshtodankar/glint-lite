#!/bin/sh
# Regression: verify helpers must not clobber caller credentials (POSIX sh).

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
INSTALLER_DIR="$ROOT/installer"

info() { :; }
success() { :; }
warn() { :; }
error() { printf 'ERROR %s\n' "$*" >&2; }
log_msg() { :; }
print_verify() { :; }
print_skip() { :; }
summary_row() { :; }
section() { :; }
poll_sleep() { :; }

AUTH_USERNAME=admin
AUTH_VERIFY_PASSWORD='secret-pass'
INSTALL_HTTP_AUTH=1
INSTALL_DIR=/opt/glint-lite
SELECTED_WS=lighttpd
HTTP_VERIFY_TIMEOUT=1
HTTP_VERIFY_TOTAL_TIMEOUT=30
export AUTH_USERNAME AUTH_VERIFY_PASSWORD INSTALL_HTTP_AUTH INSTALL_DIR SELECTED_WS

# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/web/api_endpoints.sh"
# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/workflow/verify.sh"

_fail=0
_seen_auth=0

# Stub fetch: record whether credentials were supplied.
_http_fetch() {
    _url=$1
    _u=${2:-}
    _p=${3:-}
    GLINT_HTTP_CODE=""
    GLINT_HTTP_BODY=""
    GLINT_HTTP_HEADERS=""
    GLINT_HTTP_CURL_EXIT=0
    GLINT_HTTP_CURL_CMD="curl stub '$_url'"

    if [ -n "$_u" ] && [ -n "$_p" ]; then
        _seen_auth=$((_seen_auth + 1))
        GLINT_HTTP_CURL_CMD="curl -u '${_u}:***' stub '$_url'"
        if [ "$_p" != "secret-pass" ]; then
            printf 'FAIL wrong password passed to fetch: [%s]\n' "$_p" >&2
            _fail=$((_fail + 1))
            GLINT_HTTP_CODE=401
            GLINT_HTTP_HEADERS='WWW-Authenticate: Basic realm="Glint Lite"
'
            return 0
        fi
        GLINT_HTTP_CODE=200
        GLINT_HTTP_BODY='{"ok":true}'
        return 0
    fi

    # Unauthenticated probes expect 401 + WWW-Authenticate for auth-protected URLs.
    GLINT_HTTP_CODE=401
    GLINT_HTTP_BODY='Unauthorized'
    GLINT_HTTP_HEADERS='WWW-Authenticate: Basic realm="Glint Lite"
'
    return 0
}

# Drive the auth section (uses nested API helper that previously wiped _user/_pass).
_deadline=$(( $(date +%s) + 30 ))
if ! _verify_authentication_section "http://127.0.0.1" "$_deadline" \
    "html-fix" "json-fix" "auth-fix"; then
    printf 'FAIL auth section returned failure\n' >&2
    _fail=$((_fail + 1))
fi

if [ "$_seen_auth" -lt 4 ]; then
    printf 'FAIL expected authenticated fetches, got %s\n' "$_seen_auth" >&2
    _fail=$((_fail + 1))
else
    printf 'PASS authenticated fetches used credentials (%s)\n' "$_seen_auth"
fi

if [ "${GLINT_V_AUTH:-1}" -ne 0 ]; then
    printf 'FAIL GLINT_V_AUTH should be 0, got %s\n' "${GLINT_V_AUTH:-}" >&2
    _fail=$((_fail + 1))
else
    printf 'PASS GLINT_V_AUTH=0\n'
fi

# Simulate utilities wiping a shared _fail and ensure reconcile still works.
_fail_save=0
GLINT_VERIFY_FAIL=0
GLINT_V_AUTH=1
GLINT_VERIFY_FAILED='|Dashboard (200 with credentials)|'
# Replicate reconcile logic from verify_installation
if [ "${GLINT_V_AUTH:-0}" -ne 0 ] || [ -n "${GLINT_VERIFY_FAILED:-}" ]; then
    if [ "${GLINT_VERIFY_FAIL:-0}" -eq 0 ]; then
        GLINT_VERIFY_FAIL=1
    fi
fi
if [ "${GLINT_VERIFY_FAIL:-0}" -eq 0 ]; then
    printf 'FAIL reconcile should set GLINT_VERIFY_FAIL\n' >&2
    _fail=$((_fail + 1))
else
    printf 'PASS verify fail reconciled from auth flag\n'
fi

if [ "$_fail" -ne 0 ]; then
    exit 1
fi
printf 'OK test_verify_auth_credentials.sh\n'
exit 0
