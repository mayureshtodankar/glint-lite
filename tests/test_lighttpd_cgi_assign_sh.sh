#!/bin/sh
# Regression: Lighttpd must map .sh via cgi.assign (SUSE stock often omits it).

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
INSTALLER_DIR="$ROOT/installer"
REPO_ROOT="$ROOT"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/glint-lighttpd-cgi-sh.XXXXXX")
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

# SUSE-like stock: .pl/.cgi only
_stock="$TMP/cgi-stock.conf"
cat > "$_stock" <<'EOF'
cgi.assign = (
  ".pl"  => "/usr/bin/perl",
  ".cgi" => "/usr/bin/perl",
)
EOF

assert_false 'stock cgi.assign has no .sh' lighttpd_cgi_assign_has_sh "$_stock"
assert_false 'handler from stock fails' lighttpd_cgi_handler_from_source "$_stock"

_glint="$TMP/cgi-glint.conf"
cat > "$_glint" <<'EOF'
cgi.assign += (
    ".sh" => "/bin/sh"
)
EOF

assert_true 'glint cgi.assign has .sh' lighttpd_cgi_assign_has_sh "$_glint"
assert_eq 'handler is /bin/sh' '/bin/sh' \
    "$(lighttpd_cgi_handler_from_source "$_glint")"

# Ubuntu/Debian: "" => "" executes all CGI under /cgi-bin/ (covers .sh)
_binall="$TMP/cgi-binary-all.conf"
cat > "$_binall" <<'EOF'
$HTTP["url"] =^ "/cgi-bin/" {
    cgi.assign = ( "" => "" )
}
EOF
assert_true 'binary-all covers shell scripts' \
    lighttpd_cgi_assign_covers_shell_scripts "$_binall"
assert_true 'binary-all detected' lighttpd_cgi_assign_is_binary_all "$_binall"
assert_false 'binary-all is not .sh mapping' lighttpd_cgi_assign_has_sh "$_binall"

# EPEL mime.conf false positive: mimetype.assign ".sh" => "application/x-sh"
_mime="$TMP/mime.conf"
cat > "$_mime" <<'EOF'
mimetype.assign = (
	".sh" => "application/x-sh",
	".html" => "text/html",
)
EOF
assert_false 'mime.conf is not cgi.assign' lighttpd_cgi_assign_has_sh "$_mime"
assert_false 'mime handler extraction fails' lighttpd_cgi_handler_from_source "$_mime"
assert_false 'application/x-sh is not a valid CGI handler' \
    lighttpd_cgi_handler_is_valid "application/x-sh"
assert_true '/bin/sh is a valid CGI handler' \
    lighttpd_cgi_handler_is_valid "/bin/sh"

_replace=$(build_cgi_assign_block replace)
_append=$(build_cgi_assign_block append)

case "$_replace" in
    *'cgi.assign = ('*|*'".sh" => "/bin/sh"'*)
        printf 'PASS replace assign block\n'
        ;;
    *)
        printf 'FAIL replace assign block:\n%s\n' "$_replace" >&2
        _fail=$((_fail + 1))
        ;;
esac

case "$_append" in
    *'cgi.assign += ('*|*'".sh" => "/bin/sh"'*)
        printf 'PASS append assign block\n'
        ;;
    *)
        printf 'FAIL append assign block:\n%s\n' "$_append" >&2
        _fail=$((_fail + 1))
        ;;
esac

if [ "$_fail" -ne 0 ]; then
    exit 1
fi
printf 'OK test_lighttpd_cgi_assign_sh.sh\n'
exit 0
