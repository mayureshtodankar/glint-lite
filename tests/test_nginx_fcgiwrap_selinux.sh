#!/bin/sh
# Nginx + fcgiwrap SELinux helpers: fcontext + companion connectto module

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
INSTALLER_DIR="$ROOT/installer"
REPO_ROOT="$ROOT"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/glint-nginx-fcgi-selinux.XXXXXX")
trap 'rm -rf "$TMP"' EXIT

info() { :; }
success() { :; }
warn() { :; }
error() { printf 'ERROR: %s\n' "$*" >&2; }
log_msg() { printf '%s\n' "$*" >> "$TMP/log"; }

INSTALL_DIR=/opt/glint-lite
WEB_USER=nginx
SELECTED_WS=nginx
export INSTALL_DIR WEB_USER SELECTED_WS INSTALLER_DIR REPO_ROOT

# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/web/backends/nginx.sh"

_fail=0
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

assert_contains() {
    _label=$1
    _needle=$2
    _hay=$3
    case "$_hay" in
        *"$_needle"*) printf 'PASS %s\n' "$_label" ;;
        *)
            printf 'FAIL %s: missing [%s] in [%s]\n' "$_label" "$_needle" "$_hay" >&2
            _fail=$((_fail + 1))
            ;;
    esac
}

# --- Non-SELinux host: helpers are no-ops ---
selinuxenabled() { return 1; }
assert_true 'prepare ok without enforcing' nginx_prepare_fcgiwrap_selinux
assert_true 'connectto policy ok without enforcing' nginx_ensure_fcgiwrap_connectto_policy

# --- Enforcing mock ---
selinuxenabled() { return 0; }

SEMANAGE_ARGS=""
semanage() {
    SEMANAGE_ARGS="$SEMANAGE_ARGS|$*"
    return 0
}
restorecon() {
    printf 'restorecon %s\n' "$*" >> "$TMP/restorecon.log"
    return 0
}
# Force companion install path (no existing allow)
sesearch() { return 1; }
checkmodule() {
    printf 'checkmodule\n' >> "$TMP/build.log"
    # -o <mod>
    _out=""
    while [ "$#" -gt 0 ]; do
        case "$1" in
            -o) _out=$2; shift 2 ;;
            *) shift ;;
        esac
    done
    [ -n "$_out" ] && touch "$_out"
    return 0
}
semodule_package() {
    printf 'semodule_package\n' >> "$TMP/build.log"
    _out=""
    while [ "$#" -gt 0 ]; do
        case "$1" in
            -o) _out=$2; shift 2 ;;
            *) shift ;;
        esac
    done
    [ -n "$_out" ] && touch "$_out"
    return 0
}
semodule() {
    printf 'semodule %s\n' "$*" >> "$TMP/build.log"
    return 0
}

# PATH stubs so command -v finds our tools
mkdir -p "$TMP/bin"
for _t in semanage restorecon sesearch checkmodule semodule_package semodule; do
    cat > "$TMP/bin/$_t" <<EOF
#!/bin/sh
. "$TMP/funcs.sh"
$_t "\$@"
EOF
    chmod +x "$TMP/bin/$_t"
done
# Export function bodies for stubs
cat > "$TMP/funcs.sh" <<'FUNCS'
SEMANAGE_ARGS=${SEMANAGE_ARGS:-}
semanage() { SEMANAGE_ARGS="$SEMANAGE_ARGS|$*"; export SEMANAGE_ARGS; return 0; }
restorecon() { printf 'restorecon %s\n' "$*" >> "${GLINT_TEST_TMP}/restorecon.log"; return 0; }
sesearch() { return 1; }
checkmodule() {
    printf 'checkmodule\n' >> "${GLINT_TEST_TMP}/build.log"
    _out=""
    while [ "$#" -gt 0 ]; do
        case "$1" in -o) _out=$2; shift 2 ;; *) shift ;; esac
    done
    [ -n "$_out" ] && touch "$_out"
    return 0
}
semodule_package() {
    printf 'semodule_package\n' >> "${GLINT_TEST_TMP}/build.log"
    _out=""
    while [ "$#" -gt 0 ]; do
        case "$1" in -o) _out=$2; shift 2 ;; *) shift ;; esac
    done
    [ -n "$_out" ] && touch "$_out"
    return 0
}
semodule() { printf 'semodule %s\n' "$*" >> "${GLINT_TEST_TMP}/build.log"; return 0; }
FUNCS
export GLINT_TEST_TMP="$TMP"
export PATH="$TMP/bin:$PATH"
export SEMANAGE_ARGS=""

# Re-source funcs into this shell too (helpers call tools via PATH)
# shellcheck disable=SC1091
. "$TMP/funcs.sh"

assert_true 'prepare under enforcing' nginx_prepare_fcgiwrap_selinux
# SEMANAGE_ARGS may live in subshells via stubs — check log from restorecon + build
assert_true 'restorecon ran' test -s "$TMP/restorecon.log"
assert_true 'companion module installed' grep -q 'semodule -i' "$TMP/build.log"
assert_contains 'log mentions fcontext' 'httpd_var_run_t' "$(cat "$TMP/log")"

# --- Skip companion when sesearch already allows ---
: > "$TMP/build.log"
unset -f sesearch 2>/dev/null || true
cat > "$TMP/bin/sesearch" <<'EOF'
#!/bin/sh
printf 'allow httpd_t unconfined_service_t:unix_stream_socket connectto;\n'
EOF
chmod +x "$TMP/bin/sesearch"
assert_true 'skip when allow exists' nginx_ensure_fcgiwrap_connectto_policy
assert_true 'no rebuild when allow exists' test ! -s "$TMP/build.log"

if [ "$_fail" -ne 0 ]; then
    printf 'FAILED %s assertion(s)\n' "$_fail" >&2
    exit 1
fi
printf 'All nginx fcgiwrap SELinux tests passed\n'
exit 0
