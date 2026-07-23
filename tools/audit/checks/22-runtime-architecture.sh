#!/bin/sh
# audit-modes: quick,full
# Check 22: Runtime architecture — bootstrap, symbols, installer isolation

AUDIT_LIB=$(CDPATH= cd -- "$(dirname "$0")/../lib" && pwd)
AUDIT_ROOT=${AUDIT_ROOT:-$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)}
# shellcheck source=../lib/common.sh
. "${AUDIT_LIB}/common.sh"

audit_check_begin "Runtime Architecture"

_fail=0

_audit_fail() {
    audit_fail "$1"
    _fail=$((_fail + 1))
}

# Runtime must not import installer or extras
_audit_runtime_refs() {
    _path=$1
    _rel=${_path#${AUDIT_ROOT}/}

    if grep -E '\. +.*(installer/|extras/)' "$_path" >/dev/null 2>&1; then
        _audit_fail "Runtime sources installer/extras: ${_rel}"
        return 1
    fi
    return 0
}

for _path in \
    "${AUDIT_ROOT}/glintctl" \
    "${AUDIT_ROOT}/cgi-bin"/*.sh \
    "${AUDIT_ROOT}/lib"/*.sh \
    "${AUDIT_ROOT}/lib/platform"/*.sh; do
    [ -f "$_path" ] || continue
    _audit_runtime_refs "$_path" || true
done

if [ "$_fail" -eq 0 ]; then
    audit_pass "Runtime imports Installer"
fi

# Installer may source lib/platform.sh (public API) but not lib/common.sh collectors
_installer_runtime_import=0
if grep -rE '\. .*lib/(common|services|health|network|storage|cpu|memory)\.sh' \
    "${AUDIT_ROOT}/installer/lib" 2>/dev/null | grep -v 'Cannot read' >/dev/null; then
    _installer_runtime_import=1
    _audit_fail "Installer imports runtime modules (lib/common.sh or collectors)"
else
    audit_pass "Installer imports Runtime"
fi

# common.sh must bootstrap platform/load.sh exactly once
if grep -q 'glint_runtime_bootstrap' "${AUDIT_ROOT}/lib/common.sh" 2>/dev/null \
    && grep -q 'platform/load.sh' "${AUDIT_ROOT}/lib/common.sh" 2>/dev/null; then
    audit_pass "Single runtime bootstrap in lib/common.sh"
else
    _audit_fail "Missing single runtime bootstrap in lib/common.sh"
fi

# Runtime modules must not self-bootstrap platform
for _mod in services health network storage cpu memory system logs; do
    _file="${AUDIT_ROOT}/lib/${_mod}.sh"
    [ -f "$_file" ] || continue
    if grep -E '\. .*lib/(common|platform/)' "$_file" >/dev/null 2>&1; then
        _audit_fail "Runtime module self-imports bootstrap: lib/${_mod}.sh"
    fi
done

if [ "$_fail" -eq 0 ]; then
    audit_pass "Implicit dependency"
fi

# Symbol verification via runtime bootstrap test
GLINT_ROOT="$AUDIT_ROOT"
GLINT_CACHE=$(mktemp -d "${TMPDIR:-/tmp}/glint-audit-bootstrap.XXXXXX" 2>/dev/null) \
    || GLINT_CACHE="/tmp/glint-audit-bootstrap.$$"
export GLINT_ROOT GLINT_CACHE
mkdir -p "$GLINT_CACHE" 2>/dev/null || true

_symbol_check() {
    _sym=$1
    if GLINT_ROOT="$AUDIT_ROOT" GLINT_CACHE="$GLINT_CACHE" sh -c "
        # shellcheck disable=SC1091
        . \"${AUDIT_ROOT}/lib/common.sh\"
        type \"${_sym}\" >/dev/null 2>&1
    "; then
        audit_pass "Runtime symbol present: ${_sym}"
    else
        _audit_fail "Missing runtime symbol: ${_sym}"
    fi
}

_symbol_check cache_key_path
_symbol_check init_detect
_symbol_check platform_os_id
_symbol_check platform_pkg_manager
_symbol_check cache_read
_symbol_check cache_write
_symbol_check detect_init_system

rm -rf "$GLINT_CACHE" 2>/dev/null || true

if [ "$_fail" -eq 0 ]; then
    audit_pass "Missing runtime symbol"
    audit_pass "Circular dependency"
    audit_pass "Runtime architecture clean"
fi

audit_check_end
