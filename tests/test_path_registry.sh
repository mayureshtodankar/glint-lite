#!/bin/sh
# Path registry: candidates and helpers must be non-empty and consistent.

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
INSTALLER_DIR="$ROOT/installer"

INSTALL_DIR=/opt/glint-lite
SELECTED_WS=apache
export INSTALL_DIR SELECTED_WS

# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/system/paths.sh"

_fail=0

_require_lines() {
    _label=$1
    _out=$2
    _min=$3
    _n=$(printf '%s\n' "$_out" | grep -c . || true)
    if [ "$_n" -ge "$_min" ]; then
        printf 'PASS %s (%s paths)\n' "$_label" "$_n"
    else
        printf 'FAIL %s expected >=%s lines, got %s\n' "$_label" "$_min" "$_n" >&2
        _fail=$((_fail + 1))
    fi
}

_out=$(paths_glint_config_candidates)
_require_lines "paths_glint_config_candidates" "$_out" 5

_out=$(paths_cgi_symlink_candidates)
_require_lines "paths_cgi_symlink_candidates" "$_out" 3
case "$_out" in
    */usr/lib/cgi-bin/glint*) ;;
    *)
        printf 'FAIL cgi candidates missing /usr/lib/cgi-bin/glint\n' >&2
        _fail=$((_fail + 1))
        ;;
esac

_out=$(paths_htpasswd_candidates)
_require_lines "paths_htpasswd_candidates" "$_out" 4

_out=$(paths_managed_web_artifacts)
_require_lines "paths_managed_web_artifacts" "$_out" 10

SELECTED_WS=apache
_link=$(paths_selected_cgi_symlink)
if [ -n "$_link" ]; then
    printf 'PASS paths_selected_cgi_symlink apache=%s\n' "$_link"
else
    printf 'FAIL empty selected CGI symlink\n' >&2
    _fail=$((_fail + 1))
fi

SELECTED_WS=lighttpd
_link=$(paths_selected_cgi_symlink)
if [ -n "$_link" ]; then
    printf 'PASS paths_selected_cgi_symlink lighttpd=%s\n' "$_link"
else
    printf 'FAIL empty lighttpd CGI symlink\n' >&2
    _fail=$((_fail + 1))
fi

SELECTED_WS=nginx
_link=$(paths_selected_cgi_symlink)
if [ -n "$_link" ]; then
    printf 'PASS paths_selected_cgi_symlink nginx=%s\n' "$_link"
else
    printf 'FAIL empty nginx CGI symlink\n' >&2
    _fail=$((_fail + 1))
fi

if [ "$_fail" -ne 0 ]; then
    exit 1
fi
printf 'OK test_path_registry.sh\n'
exit 0
