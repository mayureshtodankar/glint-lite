#!/bin/sh
# Glint Lite release orchestrator — deterministic release validation gate.
#
# Usage:
#   sh tools/release.sh
#   sh tools/release/release.sh
#   make release
#
# Does not modify runtime/, installer/, or shared/ source.
# Writes artifacts only under release/.

set -eu

RELEASE_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
RELEASE_ROOT=$(CDPATH= cd -- "${RELEASE_DIR}/../.." && pwd)
# shellcheck disable=SC1091
. "${RELEASE_DIR}/lib/common.sh"
release_lib_init "$RELEASE_DIR"

export RELEASE_ROOT RELEASE_DIR RELEASE_OUT RELEASE_LOG RELEASE_STAGE_RESULTS

_ver=$(release_version)
_start=$(release_epoch)
_failed_stage=""
_overall=0

# Fresh stage log for this run
: > "$RELEASE_STAGE_RESULTS"
{
    printf 'Glint Lite Release Validation\n'
    printf 'Version: %s\n' "$_ver"
    printf 'Root: %s\n' "$RELEASE_ROOT"
    printf 'Started: %s\n' "$(release_now)"
    printf '\n'
} > "$RELEASE_LOG"

printf '=================================\n'
printf 'Glint Lite Release Validation\n'
printf 'Version  %s\n' "$_ver"
printf '=================================\n'

_run_stage() {
    _label=$1
    _script=$2
    _mandatory=${3:-1}
    _rc=0

    if [ ! -f "$_script" ]; then
        release_stage_begin "$_label"
        release_fail "Stage script missing: ${_script}"
        release_stage_end "FAIL" 2
        _failed_stage=$_label
        _overall=1
        return 1
    fi

    if sh "$_script"; then
        return 0
    fi
    _rc=$?
    if [ "$_mandatory" -eq 0 ]; then
        # Script should self-report SKIPPED; treat non-zero as fail only if mandatory
        return 0
    fi
    _failed_stage=$_label
    _overall=1
    return 1
}

# Abort after first mandatory failure? Spec: if any mandatory fails, release fails.
# Continue remaining non-packaging stages for visibility, but skip package if prior fail.
_gate_ok=1

_run_or_gate() {
    _label=$1
    _script=$2
    if ! _run_stage "$_label" "$_script" 1; then
        _gate_ok=0
    fi
}

_run_or_gate "Architecture Audit" "${RELEASE_DIR}/audit.sh"
_run_or_gate "Static Audit" "${RELEASE_DIR}/static_audit.sh"
_run_or_gate "POSIX Validation" "${RELEASE_DIR}/posix_check.sh"
_run_or_gate "ShellCheck" "${RELEASE_DIR}/shellcheck.sh"

# Runtime tests
release_stage_begin "Runtime Tests"
if [ -x "${RELEASE_ROOT}/tests/run_tests.sh" ] || [ -f "${RELEASE_ROOT}/tests/run_tests.sh" ]; then
    if sh "${RELEASE_ROOT}/tests/run_tests.sh"; then
        release_pass "tests/run_tests.sh"
        release_stage_end "PASS" 0
    else
        release_fail "tests/run_tests.sh"
        release_stage_end "FAIL" 1
        _gate_ok=0
        _failed_stage="Runtime Tests"
        _overall=1
    fi
else
    release_fail "tests/run_tests.sh missing"
    release_stage_end "FAIL" 1
    _gate_ok=0
    _failed_stage="Runtime Tests"
    _overall=1
fi

# Installer tests (unit/fixture suite under tests/ — subset focused on installer)
release_stage_begin "Installer Tests"
_inst_fail=0
for _t in \
    "${RELEASE_ROOT}/tests/test_installer_matrix_smoke.sh" \
    "${RELEASE_ROOT}/tests/test_installer_api_audit.sh" \
    "${RELEASE_ROOT}/tests/test_backend_compliance.sh" \
    "${RELEASE_ROOT}/tests/test_uninstall_idempotent.sh" \
    "${RELEASE_ROOT}/tests/test_path_registry.sh" \
    "${RELEASE_ROOT}/tests/test_platform_services.sh"
do
    [ -f "$_t" ] || continue
    if sh "$_t"; then
        release_pass "$(basename "$_t")"
    else
        release_fail "$(basename "$_t")"
        _inst_fail=$((_inst_fail + 1))
    fi
done
if [ "$_inst_fail" -gt 0 ]; then
    release_stage_end "FAIL" 1
    _gate_ok=0
    _failed_stage="Installer Tests"
    _overall=1
else
    release_stage_end "PASS" 0
fi

# Integration
release_stage_begin "Integration Tests"
if [ -f "${RELEASE_ROOT}/tests/integration/run_tests.sh" ]; then
    if sh "${RELEASE_ROOT}/tests/integration/run_tests.sh"; then
        release_pass "integration suite"
        release_stage_end "PASS" 0
    else
        # Structure/smoke failures are real fails; missing distro VMs are reported by suite
        release_fail "integration suite"
        release_stage_end "FAIL" 1
        _gate_ok=0
        _failed_stage="Integration Tests"
        _overall=1
    fi
else
    release_skip "No integration runner (unsupported in this checkout)"
    release_stage_end "SKIPPED" 0
fi

_run_or_gate "Documentation Audit" "${RELEASE_DIR}/docs_check.sh"
_run_or_gate "Version Consistency" "${RELEASE_DIR}/version_check.sh"
_run_or_gate "License Verification" "${RELEASE_DIR}/license_check.sh"

if [ "$_gate_ok" -eq 1 ]; then
    _run_or_gate "Package Generation" "${RELEASE_DIR}/package_release.sh"
    _run_or_gate "Fingerprint Generation" "${RELEASE_DIR}/fingerprint.sh"
    # Signing is optional — never fails the release
    sh "${RELEASE_DIR}/sign_release.sh" || true
else
    release_stage_begin "Package Generation"
    release_skip "Skipped due to earlier failure (${_failed_stage})"
    release_stage_end "SKIPPED" 0
    release_stage_begin "Fingerprint Generation"
    release_skip "Skipped due to earlier failure"
    release_stage_end "SKIPPED" 0
    release_stage_begin "Release Signing"
    release_skip "Skipped due to earlier failure"
    release_stage_end "SKIPPED" 0
fi

_end=$(release_epoch)
_dur=$((_end - _start))
if [ "$_dur" -lt 0 ] 2>/dev/null; then
    _dur=0
fi

# Summary table
_status_of() {
    _name=$1
    _line=$(awk -F'|' -v n="$_name" '$1 == n { print $2; exit }' "$RELEASE_STAGE_RESULTS")
    printf '%s' "${_line:-UNKNOWN}"
}

printf '\n=================================\n'
printf 'Glint Lite Release Validation\n'
printf '=================================\n'
printf '\n'
printf '%-18s %s\n' "Architecture" "$(_status_of "Architecture Audit")"
printf '%-18s %s\n' "Static" "$(_status_of "Static Audit")"
printf '%-18s %s\n' "POSIX" "$(_status_of "POSIX Validation")"
printf '%-18s %s\n' "ShellCheck" "$(_status_of "ShellCheck")"
printf '%-18s %s\n' "Runtime Tests" "$(_status_of "Runtime Tests")"
printf '%-18s %s\n' "Installer Tests" "$(_status_of "Installer Tests")"
printf '%-18s %s\n' "Integration" "$(_status_of "Integration Tests")"
printf '%-18s %s\n' "Documentation" "$(_status_of "Documentation Audit")"
printf '%-18s %s\n' "Version" "$(_status_of "Version Consistency")"
printf '%-18s %s\n' "License" "$(_status_of "License Verification")"
printf '%-18s %s\n' "Packaging" "$(_status_of "Package Generation")"
printf '%-18s %s\n' "Fingerprint" "$(_status_of "Fingerprint Generation")"
printf '%-18s %s\n' "Signing" "$(_status_of "Release Signing")"
printf '\n=================================\n'
printf 'RESULT\n'
if [ "$_overall" -eq 0 ] && [ "$_gate_ok" -eq 1 ]; then
    printf 'READY FOR RELEASE\n'
else
    printf 'NOT READY FOR RELEASE\n'
    if [ -n "$_failed_stage" ]; then
        printf 'Failed stage: %s\n' "$_failed_stage"
    fi
fi
printf '\nVersion\n'
printf '%s\n' "$_ver"
printf 'Duration: %ss\n' "$_dur"
printf 'Artifacts: %s\n' "$RELEASE_OUT"
printf '=================================\n'

release_log "RESULT overall=${_overall} gate=${_gate_ok} failed=${_failed_stage} duration=${_dur}s"

exit "$_overall"
