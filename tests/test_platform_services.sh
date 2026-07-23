#!/bin/sh
# Unit tests for platform_service_* init normalization and dispatch.

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
TMP=$(mktemp -d "${TMPDIR:-/tmp}/glint-svc.XXXXXX")
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/bin"
PATH="$TMP/bin:/usr/bin:/bin"
export PATH

# shellcheck disable=SC1091
. "$ROOT/installer/lib/system/services.sh"

_fail=0

# --- init normalization ---
INIT_SYSTEM=OpenRC
if [ "$(platform_service_init)" = "openrc" ]; then
    printf 'PASS OpenRC normalizes to openrc\n'
else
    printf 'FAIL OpenRC normalize got %s\n' "$(platform_service_init)" >&2
    _fail=$((_fail + 1))
fi

INIT_SYSTEM=systemd
if [ "$(platform_service_init)" = "systemd" ]; then
    printf 'PASS systemd init\n'
else
    printf 'FAIL systemd init\n' >&2
    _fail=$((_fail + 1))
fi

INIT_SYSTEM=SysV
if [ "$(platform_service_init)" = "sysv" ]; then
    printf 'PASS SysV normalizes to sysv\n'
else
    printf 'FAIL SysV normalize got %s\n' "$(platform_service_init)" >&2
    _fail=$((_fail + 1))
fi

# --- dispatch uses stubs ---
: > "$TMP/calls"
cat > "$TMP/bin/systemctl" <<EOF
#!/bin/sh
printf '%s\n' "\$*" >> "$TMP/calls"
# Force enable path to actually call enable (is-enabled → not enabled).
case "\$1" in
    is-enabled) exit 1 ;;
    is-active) exit 0 ;;
esac
exit 0
EOF
chmod +x "$TMP/bin/systemctl"

INIT_SYSTEM=systemd
platform_service_restart apache2
platform_service_reload nginx
platform_service_enable lighttpd
platform_service_start httpd
platform_service_stop httpd
platform_service_daemon_reload
platform_service_reset_failed lighttpd

if grep -q 'restart apache2' "$TMP/calls" \
    && grep -q 'reload nginx' "$TMP/calls" \
    && grep -q 'enable lighttpd' "$TMP/calls" \
    && grep -q 'start httpd' "$TMP/calls" \
    && grep -q 'stop httpd' "$TMP/calls" \
    && grep -q 'daemon-reload' "$TMP/calls" \
    && grep -q 'reset-failed lighttpd' "$TMP/calls"; then
    printf 'PASS systemd dispatch covers restart/reload/enable/start/stop/daemon/reset\n'
else
    printf 'FAIL systemd dispatch incomplete:\n%s\n' "$(cat "$TMP/calls")" >&2
    _fail=$((_fail + 1))
fi

# --- openrc dispatch ---
: > "$TMP/calls"
cat > "$TMP/bin/rc-service" <<EOF
#!/bin/sh
printf 'rc-service %s\n' "\$*" >> "$TMP/calls"
exit 0
EOF
cat > "$TMP/bin/rc-update" <<EOF
#!/bin/sh
printf 'rc-update %s\n' "\$*" >> "$TMP/calls"
exit 0
EOF
chmod +x "$TMP/bin/rc-service" "$TMP/bin/rc-update"
# Prefer openrc path even if systemctl stub exists
INIT_SYSTEM=openrc
platform_service_restart lighttpd
platform_service_enable nginx
if grep -q 'rc-service lighttpd restart' "$TMP/calls" \
    && grep -q 'rc-update add nginx' "$TMP/calls"; then
    printf 'PASS openrc dispatch\n'
else
    printf 'FAIL openrc dispatch:\n%s\n' "$(cat "$TMP/calls")" >&2
    _fail=$((_fail + 1))
fi

# --- hints ---
INIT_SYSTEM=systemd
_h=$(platform_service_restart_hint apache2)
case "$_h" in
    'systemctl restart apache2') printf 'PASS restart hint systemd\n' ;;
    *) printf 'FAIL restart hint: %s\n' "$_h" >&2; _fail=$((_fail + 1)) ;;
esac
INIT_SYSTEM=openrc
_h=$(platform_service_restart_hint nginx)
case "$_h" in
    'rc-service nginx restart') printf 'PASS restart hint openrc\n' ;;
    *) printf 'FAIL restart hint openrc: %s\n' "$_h" >&2; _fail=$((_fail + 1)) ;;
esac

# --- caller _svc must not be clobbered (nginx+fcgiwrap Ubuntu bug) ---
INIT_SYSTEM=systemd
_svc=nginx
platform_service_restart fcgiwrap.socket
platform_service_start fcgiwrap.socket
platform_service_enable fcgiwrap
platform_service_reload fcgiwrap.socket || true
if [ "$_svc" = "nginx" ]; then
    printf 'PASS platform_service_* preserves caller _svc\n'
else
    printf 'FAIL caller _svc clobbered to [%s]\n' "$_svc" >&2
    _fail=$((_fail + 1))
fi

if [ "$_fail" -ne 0 ]; then
    exit 1
fi
printf 'OK test_platform_services.sh\n'
exit 0
