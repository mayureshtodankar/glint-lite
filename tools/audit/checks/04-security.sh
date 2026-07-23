#!/bin/sh
# audit-modes: quick,full
# Check 04: Security — scan for risky patterns in production source

AUDIT_LIB=$(CDPATH= cd -- "$(dirname "$0")/../lib" && pwd)
# shellcheck source=../lib/common.sh
. "${AUDIT_LIB}/common.sh"

audit_check_begin "Security"

_scan_paths="cgi-bin lib static config scripts tests glintctl uninstall.sh"

_comment_patterns='TODO|FIXME|XXX|DEBUG'
_risk_patterns='set -x|^eval |chmod 777|curl \| sh|wget \| sh'

_findings=0

_scan_file() {
    _file=$1
    _rel=${_file#${AUDIT_ROOT}/}

    _comment_hits=$(grep -nE "$_comment_patterns" "$_file" 2>/dev/null | head -n 3)
    if [ -n "$_comment_hits" ]; then
        _findings=$((_findings + 1))
        audit_warn "Marker comment in ${_rel}"
    fi

    _risk_hits=$(grep -nE "$_risk_patterns" "$_file" 2>/dev/null | head -n 3)
    if [ -n "$_risk_hits" ]; then
        _findings=$((_findings + 1))
        audit_fail "Risky pattern in ${_rel}"
    fi

    if grep -q '`' "$_file" 2>/dev/null; then
        audit_warn "Backticks found: ${_rel}"
        _findings=$((_findings + 1))
    fi
}

for _path in $_scan_paths; do
    _full="${AUDIT_ROOT}/${_path}"
    if [ -f "$_full" ]; then
        _scan_file "$_full"
    elif [ -d "$_full" ]; then
        find "$_full" -type f \( -name '*.sh' -o -name '*.conf' -o -name '*.in' -o -name '*.js' \) 2>/dev/null \
            | while IFS= read -r _f; do
            _scan_file "$_f"
        done
    fi
done

# Scan install.sh separately (large file — single pass)
_install="${AUDIT_ROOT}/install.sh"
if [ -f "$_install" ]; then
    if grep -qE "$_comment_patterns" "$_install" 2>/dev/null; then
        audit_warn "Marker comment in install.sh"
        _findings=$((_findings + 1))
    fi
    if grep -qE "$_risk_patterns" "$_install" 2>/dev/null; then
        audit_fail "Risky pattern in install.sh"
        _findings=$((_findings + 1))
    fi
fi

audit_stat "Security findings" "$_findings"

if [ "$_findings" -eq 0 ]; then
    audit_pass "No security concerns detected in pattern scan"
fi

audit_check_end
