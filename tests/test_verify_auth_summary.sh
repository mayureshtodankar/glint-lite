#!/bin/sh
# Regression: auth SKIPPED / INCOMPLETE must never report Authentication PASS.

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
INSTALLER_DIR="$ROOT/installer"

info() { :; }
success() { :; }
warn() { :; }
error() { :; }
log_msg() { :; }
print_verify() { :; }
print_skip() { :; }
_summary_auth=""
summary_row() {
    if [ "$1" = "Authentication" ]; then
        _summary_auth=$2
    fi
}
section() { :; }
poll_sleep() { :; }

INSTALL_HTTP_AUTH=1
INSTALL_DIR=/opt/glint-lite
SELECTED_WS=lighttpd
AUTH_USERNAME=admin
AUTH_VERIFY_PASSWORD=""
export INSTALL_HTTP_AUTH INSTALL_DIR SELECTED_WS AUTH_USERNAME AUTH_VERIFY_PASSWORD

# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/web/api_endpoints.sh"
# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/workflow/verify.sh"

_fail=0

# --- Skipped auth must not look like PASS ---
GLINT_V_AUTH=0
GLINT_V_AUTH_SKIPPED=0
GLINT_AUTH_BYPASS=0
GLINT_V_AUTH_INCOMPLETE=0
GLINT_VERIFY_FAILED=""
_verify_authentication_skipped_section "CGI execution failed"

if [ "${GLINT_V_AUTH_SKIPPED}" -ne 1 ]; then
    printf 'FAIL expected GLINT_V_AUTH_SKIPPED=1\n' >&2
    _fail=$((_fail + 1))
fi
if [ "${GLINT_V_AUTH}" -eq 0 ]; then
    printf 'FAIL skipped auth must not set GLINT_V_AUTH=0 (false PASS)\n' >&2
    _fail=$((_fail + 1))
else
    printf 'PASS skipped auth does not clear GLINT_V_AUTH\n'
fi

_summary_auth=""
GLINT_V_CONFIG=0
GLINT_V_CONN=0
GLINT_V_UTIL=0
GLINT_CGI_OK=1
GLINT_CGI_STATUS_LABEL="FAIL (503)"
GLINT_V_APP_SKIPPED=1
GLINT_VERIFY_FAIL=1
_verify_print_overall_summary >/dev/null
if [ "$_summary_auth" = "SKIPPED" ]; then
    printf 'PASS summary Authentication=SKIPPED when checks skipped\n'
elif [ "$_summary_auth" = "PASS" ]; then
    printf 'FAIL summary must not show Authentication PASS when skipped (got PASS)\n' >&2
    _fail=$((_fail + 1))
else
    printf 'PASS summary Authentication=%s (not PASS)\n' "$_summary_auth"
fi

# --- Incomplete auth (no password) must not be PASS ---
_http_fetch() {
    GLINT_HTTP_CODE=401
    GLINT_HTTP_BODY='Unauthorized'
    GLINT_HTTP_HEADERS='WWW-Authenticate: Basic realm="Glint Lite"
'
    GLINT_HTTP_CURL_EXIT=0
    GLINT_HTTP_CURL_CMD="curl stub"
    return 0
}

AUTH_VERIFY_PASSWORD=""
GLINT_V_AUTH=1
GLINT_V_AUTH_SKIPPED=0
GLINT_V_AUTH_INCOMPLETE=0
GLINT_AUTH_BYPASS=0
_deadline=$(( $(date +%s) + 5 ))
_verify_authentication_section "http://127.0.0.1" "$_deadline" \
    "html" "json" "auth" || true

if [ "${GLINT_V_AUTH_INCOMPLETE}" -ne 1 ]; then
    printf 'FAIL expected GLINT_V_AUTH_INCOMPLETE=1 without password\n' >&2
    _fail=$((_fail + 1))
else
    printf 'PASS incomplete auth flagged without password\n'
fi

if [ "${GLINT_V_AUTH}" -ne 0 ]; then
    printf 'FAIL incomplete challenge OK must clear GLINT_V_AUTH (got %s)\n' \
        "$GLINT_V_AUTH" >&2
    _fail=$((_fail + 1))
else
    printf 'PASS incomplete auth clears hard auth fail when challenge OK\n'
fi

_summary_auth=""
GLINT_V_CONFIG=0
GLINT_V_CONN=0
GLINT_V_UTIL=0
GLINT_CGI_OK=0
GLINT_CGI_STATUS_LABEL="PASS (401 auth required)"
GLINT_V_APP_SKIPPED=0
GLINT_V_AUTH=0
GLINT_VERIFY_FAIL=0
_verify_print_overall_summary >/dev/null
if [ "$_summary_auth" = "INCOMPLETE" ]; then
    printf 'PASS summary Authentication=INCOMPLETE without credentials\n'
elif [ "$_summary_auth" = "PASS" ]; then
    printf 'FAIL summary must not PASS incomplete auth\n' >&2
    _fail=$((_fail + 1))
else
    printf 'FAIL unexpected auth summary: %s\n' "$_summary_auth" >&2
    _fail=$((_fail + 1))
fi

# --- 401 without WWW-Authenticate is FAIL ---
GLINT_HTTP_CODE=401
GLINT_HTTP_BODY='Unauthorized'
GLINT_HTTP_HEADERS='Content-Type: text/plain
'
GLINT_HTTP_CURL_EXIT=0
if verify_auth_challenge_result; then
    printf 'FAIL 401 without WWW-Authenticate must not pass challenge\n' >&2
    _fail=$((_fail + 1))
else
    printf 'PASS 401 without WWW-Authenticate fails challenge\n'
fi

GLINT_HTTP_CODE=401
GLINT_HTTP_HEADERS='WWW-Authenticate: Basic realm="x"
'
if verify_auth_challenge_result; then
    printf 'PASS 401 with WWW-Authenticate passes challenge\n'
else
    printf 'FAIL 401 with WWW-Authenticate must pass challenge\n' >&2
    _fail=$((_fail + 1))
fi

# --- Auth bypass forces VERIFY_FAIL ---
GLINT_AUTH_BYPASS=0
GLINT_V_AUTH=0
GLINT_VERIFY_FAIL=0
GLINT_HTTP_CODE=200
_verify_print_auth_bypass_failure "Dashboard" "http://127.0.0.1/glint/" "fix" >/dev/null
if [ "${GLINT_AUTH_BYPASS}" -eq 1 ] && [ "${GLINT_VERIFY_FAIL}" -eq 1 ] \
    && [ "${GLINT_V_AUTH}" -eq 1 ]; then
    printf 'PASS auth bypass sets FAIL flags\n'
else
    printf 'FAIL auth bypass flags incomplete (bypass=%s fail=%s auth=%s)\n' \
        "$GLINT_AUTH_BYPASS" "$GLINT_VERIFY_FAIL" "$GLINT_V_AUTH" >&2
    _fail=$((_fail + 1))
fi

if [ "$_fail" -ne 0 ]; then
    exit 1
fi
printf 'OK test_verify_auth_summary.sh\n'
exit 0
