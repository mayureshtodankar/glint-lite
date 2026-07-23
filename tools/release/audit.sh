#!/bin/sh
# Architecture audit for release eligibility (read-only).

set -eu

RELEASE_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
RELEASE_ROOT=$(CDPATH= cd -- "${RELEASE_DIR}/../.." && pwd)
# shellcheck disable=SC1091
. "${RELEASE_DIR}/lib/common.sh"
release_lib_init "$RELEASE_DIR"

_fail=0

release_stage_begin "Architecture Audit"

if [ -f "${RELEASE_ROOT}/docs/RUNTIME_CONTRACTS.md" ]; then
    if grep -Eqi 'Status:[[:space:]]*Frozen|immutable' \
        "${RELEASE_ROOT}/docs/RUNTIME_CONTRACTS.md"; then
        release_pass "Runtime Contracts frozen document present"
    else
        release_fail "RUNTIME_CONTRACTS.md missing Frozen status"
        _fail=$((_fail + 1))
    fi
else
    release_fail "docs/RUNTIME_CONTRACTS.md missing"
    _fail=$((_fail + 1))
fi

if [ -d "${RELEASE_ROOT}/shared" ] && [ -f "${RELEASE_ROOT}/shared/load.sh" ]; then
    release_pass "Shared layer present"
else
    release_fail "shared/ layer missing or incomplete"
    _fail=$((_fail + 1))
fi

_rt_bad=0
if [ -d "${RELEASE_ROOT}/runtime" ]; then
    while IFS= read -r _hit; do
        [ -n "$_hit" ] || continue
        release_fail "Runtime sources installer/extras: ${_hit}"
        _rt_bad=$((_rt_bad + 1))
        _fail=$((_fail + 1))
    done <<EOF
$(grep -rInE '\.[[:space:]]+["'\'']?[^"'\'']*(installer/|extras/)' \
    "${RELEASE_ROOT}/runtime" 2>/dev/null \
    | grep -v 'Binary' | head -n 20 || true)
EOF
fi
if [ "$_rt_bad" -eq 0 ]; then
    release_pass "Runtime does not import installer/extras"
fi

_inst_bad=0
if [ -d "${RELEASE_ROOT}/installer" ]; then
    while IFS= read -r _hit; do
        [ -n "$_hit" ] || continue
        release_fail "Installer imports runtime collectors: ${_hit}"
        _inst_bad=$((_inst_bad + 1))
        _fail=$((_fail + 1))
    done <<EOF
$(grep -rInE '\.[[:space:]]+.*(runtime/lib/(common|collectors|cpu|memory|storage|network|services|health)\.sh)' \
    "${RELEASE_ROOT}/installer" 2>/dev/null \
    | grep -v 'Binary' | head -n 20 || true)
EOF
fi
if [ "$_inst_bad" -eq 0 ]; then
    release_pass "Installer does not import runtime collectors"
fi

if [ -d "${RELEASE_ROOT}/installer/lib/web/backends" ]; then
    release_pass "Web backend isolation directory present"
else
    release_fail "installer/lib/web/backends missing"
    _fail=$((_fail + 1))
fi

# Duplicate public API names across runtime collectors (soft warn via existing audit).
if [ -x "${RELEASE_ROOT}/tools/audit/checks/14-duplicate-functions.sh" ]; then
    if AUDIT_ROOT="$RELEASE_ROOT" AUDIT_DIR="${RELEASE_ROOT}/tools/audit" \
        sh "${RELEASE_ROOT}/tools/audit/checks/14-duplicate-functions.sh" \
        >/dev/null 2>&1; then
        release_pass "Duplicate function audit"
    else
        release_warn "Duplicate function audit reported issues"
    fi
fi

if [ "$_fail" -gt 0 ]; then
    release_stage_end "FAIL" 1
    exit 1
fi
release_stage_end "PASS" 0
exit 0
