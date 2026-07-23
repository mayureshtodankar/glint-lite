#!/bin/sh
# Regression: Debian/Ubuntu Apache must use cgid with threaded MPMs and
# treat module enable as requiring a full restart (not reload).

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
INSTALLER_DIR="$ROOT/installer"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/glint-apache-debian-cgi.XXXXXX")
trap 'rm -rf "$TMP"' EXIT

info() { :; }
success() { :; }
warn() { :; }
error() { printf 'ERROR: %s\n' "$*" >&2; }
log_msg() { :; }

# Isolate from host apachectl (macOS ships prefork apachectl).
mkdir -p "$TMP/bin"
cat > "$TMP/bin/apachectl" <<'EOF'
#!/bin/sh
exit 1
EOF
cat > "$TMP/bin/apache2ctl" <<'EOF'
#!/bin/sh
exit 1
EOF
chmod +x "$TMP/bin/apachectl" "$TMP/bin/apache2ctl"
PATH="$TMP/bin:/usr/bin:/bin"
export PATH

# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/web/backends/apache.sh"

_fail=0

# --- apache_debian_cgi_module prefers cgid for event/worker ---
cat > "$TMP/bin/a2query" <<'EOF'
#!/bin/sh
if [ "$1" = "-M" ]; then
    printf '%s\n' "${MOCK_MPM:-event}"
    exit 0
fi
exit 1
EOF
chmod +x "$TMP/bin/a2query"

MOCK_MPM=event
export MOCK_MPM
_mod=$(apache_debian_cgi_module)
if [ "$_mod" = "cgid" ]; then
    printf 'PASS cgi module for mpm_event is cgid\n'
else
    printf 'FAIL expected cgid for event, got %s\n' "$_mod" >&2
    _fail=$((_fail + 1))
fi

MOCK_MPM=worker
export MOCK_MPM
_mod=$(apache_debian_cgi_module)
if [ "$_mod" = "cgid" ]; then
    printf 'PASS cgi module for mpm_worker is cgid\n'
else
    printf 'FAIL expected cgid for worker, got %s\n' "$_mod" >&2
    _fail=$((_fail + 1))
fi

MOCK_MPM=prefork
export MOCK_MPM
_mod=$(apache_debian_cgi_module)
if [ "$_mod" = "cgi" ]; then
    printf 'PASS cgi module for mpm_prefork is cgi\n'
else
    printf 'FAIL expected cgi for prefork, got %s\n' "$_mod" >&2
    _fail=$((_fail + 1))
fi

# --- enable_apache_modules_debian sets APACHE_MODULES_CHANGED ---
MOCK_A2ENMOD_LOG="$TMP/a2enmod.log"
export MOCK_A2ENMOD_LOG
cat > "$TMP/bin/a2enmod" <<'EOF'
#!/bin/sh
printf 'enabled %s\n' "$1" >> "$MOCK_A2ENMOD_LOG"
exit 0
EOF
chmod +x "$TMP/bin/a2enmod"

cat > "$TMP/bin/a2query" <<'EOF'
#!/bin/sh
if [ "$1" = "-M" ]; then
    printf '%s\n' event
    exit 0
fi
# Nothing enabled yet.
exit 1
EOF
chmod +x "$TMP/bin/a2query"

apache_module_loaded() { return 1; }
apache_debian_prepare_cgid_rundir() { return 0; }

: > "$MOCK_A2ENMOD_LOG"
APACHE_MODULES_CHANGED=0
INSTALL_HTTP_AUTH=0
CLI_HTTP_AUTH=0
enable_apache_modules_debian

if [ "${APACHE_MODULES_CHANGED}" -eq 1 ]; then
    printf 'PASS enabling CGI sets APACHE_MODULES_CHANGED\n'
else
    printf 'FAIL APACHE_MODULES_CHANGED not set after enable\n' >&2
    _fail=$((_fail + 1))
fi

if grep -qE 'enabled (cgid|cgi)' "$MOCK_A2ENMOD_LOG"; then
    printf 'PASS a2enmod invoked for CGI module\n'
else
    printf 'FAIL a2enmod was not called for CGI: [%s]\n' \
        "$(cat "$MOCK_A2ENMOD_LOG")" >&2
    _fail=$((_fail + 1))
fi

if grep -q 'enabled rewrite' "$MOCK_A2ENMOD_LOG"; then
    printf 'PASS a2enmod invoked for rewrite\n'
else
    printf 'FAIL rewrite was not enabled: [%s]\n' \
        "$(cat "$MOCK_A2ENMOD_LOG")" >&2
    _fail=$((_fail + 1))
fi

# --- Already-loaded CGI must not flip APACHE_MODULES_CHANGED ---
apache_module_loaded() {
    case "$1" in
        cgi|cgid|rewrite) return 0 ;;
        *) return 1 ;;
    esac
}
APACHE_MODULES_CHANGED=0
: > "$MOCK_A2ENMOD_LOG"
enable_apache_modules_debian
if [ "${APACHE_MODULES_CHANGED}" -eq 0 ] && [ ! -s "$MOCK_A2ENMOD_LOG" ]; then
    printf 'PASS skip a2enmod when CGI already loaded\n'
else
    printf 'FAIL unexpectedly changed modules when already loaded (changed=%s log=%s)\n' \
        "$APACHE_MODULES_CHANGED" "$(cat "$MOCK_A2ENMOD_LOG")" >&2
    _fail=$((_fail + 1))
fi

# --- debian restart helper only runs when modules changed ---
INIT_SYSTEM=systemd
platform_service_restart() {
    printf 'restart %s\n' "$1" >> "$TMP/systemctl.log"
    return 0
}
platform_service_restart_hint() {
    printf 'systemctl restart %s' "$1"
}
: > "$TMP/systemctl.log"
APACHE_MODULES_CHANGED=0
if apache_debian_restart_after_modules; then
    if [ ! -s "$TMP/systemctl.log" ]; then
        printf 'PASS no restart when APACHE_MODULES_CHANGED=0\n'
    else
        printf 'FAIL unexpected systemctl: %s\n' "$(cat "$TMP/systemctl.log")" >&2
        _fail=$((_fail + 1))
    fi
else
    printf 'FAIL restart helper failed with CHANGED=0\n' >&2
    _fail=$((_fail + 1))
fi

APACHE_MODULES_CHANGED=1
if apache_debian_restart_after_modules; then
    if grep -q 'restart apache2' "$TMP/systemctl.log"; then
        printf 'PASS restart apache2 when APACHE_MODULES_CHANGED=1\n'
    else
        printf 'FAIL expected systemctl restart apache2\n' >&2
        _fail=$((_fail + 1))
    fi
    if [ "${APACHE_MODULES_CHANGED}" -eq 0 ]; then
        printf 'PASS APACHE_MODULES_CHANGED cleared after restart\n'
    else
        printf 'FAIL APACHE_MODULES_CHANGED not cleared\n' >&2
        _fail=$((_fail + 1))
    fi
else
    printf 'FAIL restart helper failed with CHANGED=1\n' >&2
    _fail=$((_fail + 1))
fi

# --- reload strategy abstraction ---
apache_is_suse() { return 1; }
APACHE_MODULES_CHANGED=1
_strat=$(apache_backend_reload_strategy)
if [ "$_strat" = "restart" ]; then
    printf 'PASS reload strategy=restart when modules changed\n'
else
    printf 'FAIL expected restart strategy, got %s\n' "$_strat" >&2
    _fail=$((_fail + 1))
fi
APACHE_MODULES_CHANGED=0
_strat=$(apache_backend_reload_strategy)
if [ "$_strat" = "reload" ]; then
    printf 'PASS reload strategy=reload when modules unchanged\n'
else
    printf 'FAIL expected reload strategy, got %s\n' "$_strat" >&2
    _fail=$((_fail + 1))
fi
apache_is_suse() { return 0; }
APACHE_MODULES_CHANGED=0
_strat=$(apache_backend_reload_strategy)
if [ "$_strat" = "restart" ]; then
    printf 'PASS reload strategy=restart on SUSE layout\n'
else
    printf 'FAIL expected SUSE restart strategy, got %s\n' "$_strat" >&2
    _fail=$((_fail + 1))
fi

if [ "$_fail" -ne 0 ]; then
    exit 1
fi
exit 0
