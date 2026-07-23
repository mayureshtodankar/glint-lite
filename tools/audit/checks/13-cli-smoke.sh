#!/bin/sh
# audit-modes: full
# Check 13: CLI smoke tests — install.sh and glintctl help/version

AUDIT_LIB=$(CDPATH= cd -- "$(dirname "$0")/../lib" && pwd)
# shellcheck source=../lib/common.sh
. "${AUDIT_LIB}/common.sh"

audit_check_begin "CLI Smoke"

_run_cli() {
    _label=$1
    shift
    _out=""
    _rc=0

    _out=$("$@" 2>&1) || _rc=$?
    if [ "$_rc" -eq 0 ]; then
        audit_pass "${_label} exited successfully"
    else
        audit_fail "${_label} failed (exit ${_rc})"
    fi
}

if [ -x "${AUDIT_ROOT}/install.sh" ] || [ -f "${AUDIT_ROOT}/install.sh" ]; then
    _run_cli "install.sh --help" sh "${AUDIT_ROOT}/install.sh" --help
    _run_cli "install.sh --version" sh "${AUDIT_ROOT}/install.sh" --version
else
    audit_fail "install.sh not found"
fi

if [ -f "${AUDIT_ROOT}/uninstall.sh" ]; then
    if sh -n "${AUDIT_ROOT}/uninstall.sh" 2>/dev/null; then
        audit_pass "uninstall.sh syntax valid"
    else
        audit_fail "uninstall.sh syntax error"
    fi
fi

if [ -f "${AUDIT_ROOT}/glintctl" ]; then
    _run_cli "glintctl help" env GLINT_ROOT="$AUDIT_ROOT" sh "${AUDIT_ROOT}/glintctl" help
    if env GLINT_ROOT="$AUDIT_ROOT" sh "${AUDIT_ROOT}/glintctl" --version >/dev/null 2>&1; then
        audit_pass "glintctl --version supported"
    else
        audit_warn "glintctl --version not supported (help OK)"
    fi
else
    audit_fail "glintctl not found"
fi

audit_check_end
