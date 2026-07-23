#!/bin/sh
# audit-modes: quick,full
# Check 10: Documentation — README, LICENSE, CHANGELOG, version consistency

AUDIT_LIB=$(CDPATH= cd -- "$(dirname "$0")/../lib" && pwd)
# shellcheck source=../lib/common.sh
. "${AUDIT_LIB}/common.sh"

audit_check_begin "Documentation"

_docs="README.md LICENSE CHANGELOG.md"
for _doc in $_docs; do
    if [ -f "${AUDIT_ROOT}/${_doc}" ]; then
        _size=$(wc -c < "${AUDIT_ROOT}/${_doc}" 2>/dev/null | tr -d ' ')
        if [ "${_size:-0}" -gt 0 ] 2>/dev/null; then
            audit_pass "${_doc} present (${_size} bytes)"
        else
            audit_warn "${_doc} is empty"
        fi
    else
        audit_fail "Missing ${_doc}"
    fi
done

_extract_version() {
    _file=$1
    _pattern=$2
    grep "$_pattern" "$_file" 2>/dev/null | head -n 1 \
        | sed 's/.*"\([0-9][0-9.]*\)".*/\1/;s/.*\([0-9][0-9.]*\).*/\1/'
}

_ver_common=""
_ver_install=""
_ver_readme=""
_ver_changelog=""
_ver_glintctl=""

[ -r "${AUDIT_ROOT}/lib/common.sh" ] && \
    _ver_common=$(grep '^GLINT_VERSION=' "${AUDIT_ROOT}/lib/common.sh" 2>/dev/null \
        | sed 's/^GLINT_VERSION=//;s/"//g;s/'"'"'//g' | head -n 1)

[ -r "${AUDIT_ROOT}/install.sh" ] && \
    _ver_install=$(grep '^GLINT_VERSION=' "${AUDIT_ROOT}/install.sh" 2>/dev/null \
        | sed 's/^GLINT_VERSION=//;s/"//g;s/'"'"'//g' | head -n 1)

[ -r "${AUDIT_ROOT}/README.md" ] && \
    _ver_readme=$(grep -E 'Version:|^\*\*Version' "${AUDIT_ROOT}/README.md" 2>/dev/null \
        | head -n 1 | sed 's/.*\([0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*\).*/\1/')

[ -r "${AUDIT_ROOT}/CHANGELOG.md" ] && \
    _ver_changelog=$(grep -E '^\#\# \[[0-9]' "${AUDIT_ROOT}/CHANGELOG.md" 2>/dev/null \
        | head -n 1 | sed 's/.*\[\([^]]*\)\].*/\1/')

[ -r "${AUDIT_ROOT}/glintctl" ] && \
    _ver_glintctl=$(grep 'GLINT_VERSION=' "${AUDIT_ROOT}/glintctl" 2>/dev/null \
        | head -n 1 | sed 's/.*GLINT_VERSION=//;s/"//g;s/'"'"'//g' | sed 's/ .*//')

_ref="${_ver_common:-${_ver_install:-unknown}}"
audit_stat "Version (lib/common.sh)" "${_ver_common:-n/a}"
audit_stat "Version (install.sh)" "${_ver_install:-n/a}"
audit_stat "Version (README.md)" "${_ver_readme:-n/a}"
audit_stat "Version (CHANGELOG.md)" "${_ver_changelog:-n/a}"

_mismatch=0
for _v in "$_ver_install" "$_ver_readme" "$_ver_changelog"; do
    [ -n "$_v" ] || continue
    if [ "$_v" != "$_ref" ]; then
        audit_warn "Version mismatch: expected ${_ref}, found ${_v}"
        _mismatch=$((_mismatch + 1))
    fi
done

if [ "$_mismatch" -eq 0 ] && [ "$_ref" != "unknown" ]; then
    audit_pass "Version ${_ref} is consistent across documentation"
fi

if grep -qi 'GNU AFFERO GENERAL PUBLIC LICENSE' "${AUDIT_ROOT}/LICENSE" 2>/dev/null; then
    audit_pass "LICENSE appears to declare GNU AGPL v3"
else
    audit_warn "LICENSE may not declare GNU AGPL v3"
fi

if grep -qi 'monitoring' "${AUDIT_ROOT}/README.md" 2>/dev/null; then
    audit_pass "README describes monitoring focus"
else
    audit_warn "README may lack monitoring product description"
fi

audit_check_end
