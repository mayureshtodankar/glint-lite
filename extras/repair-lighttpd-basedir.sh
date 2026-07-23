#!/bin/sh
# One-shot repair for SLES/openSUSE Lighttpd basedir + SELinux label failures.
#
# Fixes:
#   1) conf-enabled/*.conf shifting include basedir → modules.conf not found
#   2) absolute modules.conf / unlabeled configs → Permission denied under SELinux
#
# Usage: sudo sh extras/repair-lighttpd-basedir.sh

set -u

CONF="${LIGHTTPD_MAIN_CONF:-/etc/lighttpd/lighttpd.conf}"
MODULES="${LIGHTTPD_MODULES_FILE:-/etc/lighttpd/modules.conf}"

if [ "$(id -u)" -ne 0 ]; then
    printf 'Run as root: sudo sh %s\n' "$0" >&2
    exit 1
fi

if [ ! -f "$CONF" ]; then
    printf 'Missing %s\n' "$CONF" >&2
    exit 1
fi

_backup="${CONF}.glint-basedir-repair.$(date +%Y%m%d%H%M%S)"
cp -a "$CONF" "$_backup" || cp "$CONF" "$_backup" || exit 1
printf 'Backup: %s\n' "$_backup"

_tmp=$(mktemp /tmp/glint_ltpd_basedir_repair.XXXXXX) || exit 1

awk '
    /^[[:space:]]*include[[:space:]].*conf-enabled/ {
        if (!ce_done) {
            print "# Glint Lite: disabled conf-enabled include (basedir repair)"
            print "# Keep relative include \"modules.conf\""
            ce_done = 1
        }
        print "# " $0
        next
    }
    /^[[:space:]]*include[[:space:]]+"\/etc\/lighttpd\/modules\.conf"/ {
        print "include \"modules.conf\""
        next
    }
    /^[[:space:]]*include[[:space:]]+".*\/modules\.conf"/ {
        print "include \"modules.conf\""
        next
    }
    { print }
' "$CONF" > "$_tmp" || {
    rm -f "$_tmp"
    exit 1
}

if [ "$_tmp" = "$CONF" ]; then
    printf 'Refusing identical temp/dest paths\n' >&2
    rm -f "$_tmp"
    exit 1
fi
cat "$_tmp" > "$CONF" || {
    rm -f "$_tmp"
    exit 1
}
rm -f "$_tmp"

# Restore SELinux labels (cat> clears them).
if command -v restorecon >/dev/null 2>&1; then
    restorecon -F "$CONF" 2>/dev/null || true
    if [ -f "$MODULES" ]; then
        restorecon -F "$MODULES" 2>/dev/null || true
    fi
    # Common Glint-touched paths on modules-conf layouts.
    restorecon -F /etc/lighttpd/conf.d 2>/dev/null || true
    printf 'Restored SELinux contexts on Lighttpd config files\n'
fi

printf 'Updated %s\n' "$CONF"
printf '--- relevant lines ---\n'
grep -nE 'modules\.conf|conf-enabled' "$CONF" | head -20 || true

if command -v lighttpd >/dev/null 2>&1; then
    printf '\nValidating: lighttpd -tt -f %s\n' "$CONF"
    if lighttpd -tt -f "$CONF"; then
        printf 'OK: lighttpd configuration validates\n'
        if command -v systemctl >/dev/null 2>&1; then
            systemctl reset-failed lighttpd 2>/dev/null || true
            if systemctl restart lighttpd; then
                printf 'OK: lighttpd.service restarted\n'
            else
                printf 'WARN: lighttpd.service restart failed — check journalctl -xeu lighttpd\n' >&2
                exit 1
            fi
        fi
        exit 0
    fi
    printf 'FAIL: lighttpd -tt still rejects config\n' >&2
    exit 1
fi

printf 'lighttpd binary not found; skipped -tt\n'
exit 0
