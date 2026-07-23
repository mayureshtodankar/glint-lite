#!/bin/sh
# One-shot: comment missing conf.d includes in Lighttpd modules.conf (EPEL/RHEL).
# Safe on SUSE — only missing files are disabled.
# Usage: sudo sh extras/repair-lighttpd-missing-includes.sh

set -u

BASE="${1:-/etc/lighttpd}"
MODULES="${BASE}/modules.conf"

if [ "$(id -u)" -ne 0 ]; then
    printf 'Run as root: sudo sh %s\n' "$0" >&2
    exit 1
fi

if [ ! -f "$MODULES" ]; then
    printf 'Missing %s\n' "$MODULES" >&2
    exit 1
fi

_backup="${MODULES}.glint-missinc.$(date +%Y%m%d%H%M%S)"
cp -a "$MODULES" "$_backup" 2>/dev/null || cp "$MODULES" "$_backup" || exit 1
printf 'Backup: %s\n' "$_backup"

_tmp=$(mktemp /tmp/glint_missinc.XXXXXX) || exit 1
_changed=0

while IFS= read -r _line || [ -n "$_line" ]; do
    case "$_line" in
        \#*)
            printf '%s\n' "$_line"
            continue
            ;;
    esac
    if printf '%s\n' "$_line" \
        | grep -Eq '^[[:space:]]*include[[:space:]].*conf\.d/[^"/[:space:]]+\.conf'; then
        _base=$(printf '%s\n' "$_line" \
            | sed -n 's/.*conf\.d\/\([^"/[:space:]]*\.conf\).*/\1/p' | head -1)
        _abs=$(printf '%s\n' "$_line" \
            | sed -n 's/.*include[[:space:]]*"\(\/[^"]*conf\.d\/[^"]*\.conf\)".*/\1/p' \
            | head -1)
        if [ -n "$_abs" ]; then
            _path="$_abs"
        else
            _path="${BASE}/conf.d/${_base}"
        fi
        if [ -n "$_path" ] && [ ! -f "$_path" ] && [ ! -L "$_path" ]; then
            printf '# Glint Lite: disabled missing include (%s)\n' \
                "${_base:-$(basename "$_path")}"
            printf '#%s\n' "$_line"
            _changed=1
            continue
        fi
    fi
    printf '%s\n' "$_line"
done < "$MODULES" > "$_tmp"

if [ "$_changed" -eq 1 ]; then
    cat "$_tmp" > "$MODULES" || exit 1
    rm -f "$_tmp"
    if command -v restorecon >/dev/null 2>&1; then
        restorecon -F "$MODULES" 2>/dev/null || true
    fi
    printf 'Disabled missing includes in %s\n' "$MODULES"
else
    rm -f "$_tmp"
    printf 'No missing conf.d includes found\n'
fi

grep -nE 'fastcgi|conf\.d/' "$MODULES" | head -20 || true

if command -v lighttpd >/dev/null 2>&1 && [ -f "${BASE}/lighttpd.conf" ]; then
    printf '\nValidating: lighttpd -tt -f %s/lighttpd.conf\n' "$BASE"
    lighttpd -tt -f "${BASE}/lighttpd.conf" && printf 'OK\n'
fi
