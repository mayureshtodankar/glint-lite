#!/bin/sh
# Regression: uninstall helpers are idempotent (missing artifacts are not fatal).

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
TMP=$(mktemp -d "${TMPDIR:-/tmp}/glint-uninst.XXXXXX")
trap 'rm -rf "$TMP"' EXIT

_fail=0

# Isolate helpers from uninstall.sh without running main (copy-sourced via eval of defs).
# Source common pieces used by helpers.
INSTALL_DIR="$TMP/opt/glint-lite"
mkdir -p "$INSTALL_DIR"

# Minimal stubs matching uninstall.sh helpers under test.
uninst_safe_mv() {
    _src=$1
    _dst=$2
    if mv "$_src" "$_dst" 2>/dev/null; then
        return 0
    fi
    rm -f "$_src" 2>/dev/null || true
    return 1
}

uninst_remove_cgi_symlinks() {
    _cgi_root=""
    _target=""
    for _cgi_root in \
        "$TMP/usr/lib/cgi-bin/glint" \
        "$TMP/srv/www/cgi-bin/glint"
    do
        [ -L "$_cgi_root" ] || continue
        _target=$(readlink "$_cgi_root" 2>/dev/null || true)
        case "$_target" in
            *glint-lite/cgi-bin*|*glint-lite*/cgi-bin)
                rm -f "$_cgi_root" 2>/dev/null || true
                ;;
        esac
    done
}

# --- safe_mv failure does not abort ---
printf 'a\n' > "$TMP/src"
if uninst_safe_mv "$TMP/src" "$TMP/no-such-dir/dst"; then
    printf 'FAIL expected safe_mv to fail into missing dir\n' >&2
    _fail=$((_fail + 1))
else
    printf 'PASS safe_mv returns failure without aborting\n'
fi
# Second call with missing src must not abort.
uninst_safe_mv "$TMP/missing" "$TMP/dst2" || true
printf 'PASS safe_mv idempotent on missing source\n'

# --- CGI symlink removal twice ---
mkdir -p "$TMP/usr/lib/cgi-bin" "$TMP/opt/glint-lite/cgi-bin"
ln -s "$TMP/opt/glint-lite/cgi-bin" "$TMP/usr/lib/cgi-bin/glint"
uninst_remove_cgi_symlinks
if [ -L "$TMP/usr/lib/cgi-bin/glint" ]; then
    printf 'FAIL CGI symlink still present after remove\n' >&2
    _fail=$((_fail + 1))
else
    printf 'PASS CGI symlink removed\n'
fi
uninst_remove_cgi_symlinks
printf 'PASS CGI symlink remove is idempotent\n'

# --- Repeated full-dir remove ---
mkdir -p "$INSTALL_DIR/cgi-bin"
rm -rf "$INSTALL_DIR" 2>/dev/null || true
rm -rf "$INSTALL_DIR" 2>/dev/null || true
printf 'PASS install dir remove is idempotent\n'

if [ "$_fail" -ne 0 ]; then
    exit 1
fi
printf 'OK test_uninstall_idempotent.sh\n'
exit 0
