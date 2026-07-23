#!/bin/sh
# Installer API audit: forbid raw platform calls outside allowlisted layers.
#
# Allowlist (platform/backend implementation homes):
#   installer/lib/system/
#   installer/lib/web/backends/
#   extras/selinux/
#
# Any match elsewhere under installer/ (or root install/uninstall wrappers)
# is an architectural violation.

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
_fail=0

# Match executable-style invocations, not English prose ("HTTP service is open").
_scan_file() {
    _file=$1
    _hits=""

    _hits=$(grep -nE \
        -e '(^|[[:space:]])(apt-get|apt)[[:space:]]' \
        -e '(^|[[:space:]])(dnf|yum|apk|pacman|zypper)[[:space:]]' \
        -e '(^|[[:space:]])systemctl[[:space:]]' \
        -e '(^|[[:space:]])service[[:space:]]+[A-Za-z0-9@_.-]+[[:space:]]+(start|stop|restart|reload|status)' \
        -e '(^|[[:space:]])(rc-service|chkconfig|update-rc\.d)[[:space:]]' \
        -e '(^|[[:space:]])(a2enmod|a2dismod)[[:space:]]' \
        -e '(^|[[:space:]])(restorecon|semanage|semodule)[[:space:]]' \
        "$_file" 2>/dev/null \
        | grep -vE '^[[:space:]]*#' \
        | grep -vE 'platform_service_.*_hint' \
        | grep -vE '(info|warn|error|log_msg|printf)[[:space:]]' \
        || true)

    if [ -n "$_hits" ]; then
        printf 'FAIL %s\n' "$_file" >&2
        printf '%s\n' "$_hits" | sed 's/^/    /' >&2
        _fail=$((_fail + 1))
    fi
}

_is_allowlisted() {
    _path=$1
    case "$_path" in
        */installer/lib/system/*) return 0 ;;
        */installer/lib/web/backends/*) return 0 ;;
        */extras/selinux/*) return 0 ;;
        *) return 1 ;;
    esac
}

while IFS= read -r _f; do
    [ -n "$_f" ] || continue
    if _is_allowlisted "$_f"; then
        continue
    fi
    _scan_file "$_f"
done <<EOF
$(find "$ROOT/installer" -type f \( -name '*.sh' -o -name '*.in' \) 2>/dev/null | sort)
EOF

for _f in "$ROOT/install.sh" "$ROOT/uninstall.sh"; do
    [ -f "$_f" ] || continue
    _scan_file "$_f"
done

if [ "$_fail" -ne 0 ]; then
    printf '\nInstaller API audit FAILED (%s file(s))\n' "$_fail" >&2
    printf 'Move raw package/service/module/SELinux calls into:\n' >&2
    printf '  installer/lib/system/  or  installer/lib/web/backends/  or  extras/selinux/\n' >&2
    exit 1
fi

printf 'PASS installer API audit (no forbidden calls outside allowlist)\n'
exit 0
