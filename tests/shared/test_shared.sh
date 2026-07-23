#!/bin/sh
# Shared layer unit tests (Phase P0)

set -e

TEST_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
ROOT=$(CDPATH= cd -- "$TEST_DIR/../.." && pwd)
GLINT_SHARED_ROOT="${ROOT}/shared"

# shellcheck disable=SC1091
. "${GLINT_SHARED_ROOT}/load.sh"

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

assert_nonempty() {
    _label=$1
    _val=$2
    if [ -n "$_val" ]; then
        printf 'PASS %s\n' "$_label"
    else
        printf 'FAIL %s: expected non-empty\n' "$_label" >&2
        _fail=$((_fail + 1))
    fi
}

# --- shell helpers ---

assert_eq "html escape amp" "a&amp;b" "$(shared_html_escape 'a&b')"
assert_eq "json escape quote" 'say \"hi\"' "$(shared_json_escape 'say "hi"')"
assert_eq "format bytes KB" "1 KB" "$(shared_format_bytes 1024)"
assert_eq "format arch x86_64" "x86_64" "$(shared_format_architecture_label x86_64)"

if shared_is_network_address localhost; then
    printf 'FAIL network addr localhost\n' >&2
    _fail=$((_fail + 1))
else
    printf 'PASS network addr localhost\n'
fi
if shared_is_network_address 10.0.0.1; then
    printf 'PASS network addr 10.x\n'
else
    printf 'FAIL network addr 10.x\n' >&2
    _fail=$((_fail + 1))
fi

# --- filesystem ---

if shared_has_proc; then
    printf 'PASS has proc\n'
else
    printf 'SKIP has proc (unavailable in this environment)\n'
fi

_fsdir=$(mktemp -d "${TMPDIR:-/tmp}/glint-shared-fs.XXXXXX")
if shared_mkdir_p "$_fsdir/nested"; then
    printf 'PASS mkdir_p\n'
else
    printf 'FAIL mkdir_p\n' >&2
    _fail=$((_fail + 1))
fi
if shared_atomic_write "$_fsdir/testfile" "hello"; then
    printf 'PASS atomic write\n'
else
    printf 'FAIL atomic write\n' >&2
    _fail=$((_fail + 1))
fi
assert_eq "atomic readback" "hello" "$(cat "$_fsdir/testfile" 2>/dev/null)"
rm -rf "$_fsdir"

# --- platform detection ---

platform_detect_architecture
assert_nonempty "arch set" "$PLATFORM_ARCH"
assert_nonempty "legacy INST_ARCH" "$INST_ARCH"
assert_eq "arch alias sync" "$PLATFORM_ARCH" "$INST_ARCH"

platform_detect_os
assert_nonempty "os id set" "$PLATFORM_OS_ID"
assert_eq "os legacy OS_ID" "$PLATFORM_OS_ID" "$OS_ID"

platform_detect_init_system
assert_nonempty "init backend set" "$PLATFORM_INIT_BACKEND"

platform_detect_package_manager
if [ -n "$PLATFORM_PKG_MANAGER" ]; then
    assert_eq "pkg legacy alias" "$PLATFORM_PKG_MANAGER" "$PKG_MANAGER"
fi

platform_detect_webservers
assert_nonempty "webserver list" "$PLATFORM_WEBSERVER_LIST"

platform_detect_selinux
assert_nonempty "selinux mode string" "$PLATFORM_SELINUX_MODE"

platform_detect_all
assert_nonempty "full detect arch" "$INST_ARCH"
assert_nonempty "full detect kernel" "$INST_KERNEL"
assert_nonempty "full detect commands" "$INST_DETECTED_COMMANDS"

# --- no cross-import guard (static) ---

_shared_imports=$(grep -rE '\. .*\/(runtime|installer/lib/(core|workflow|system|web))/' \
    "${ROOT}/shared" 2>/dev/null || true)
if [ -z "$_shared_imports" ]; then
    printf 'PASS shared no runtime/installer imports\n'
else
    printf 'FAIL shared imports runtime/installer:\n%s\n' "$_shared_imports" >&2
    _fail=$((_fail + 1))
fi

exit "$_fail"
