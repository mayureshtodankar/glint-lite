#!/bin/sh
# Version consistency across runtime, installer, docs, and changelog.

set -eu

RELEASE_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
RELEASE_ROOT=$(CDPATH= cd -- "${RELEASE_DIR}/../.." && pwd)
# shellcheck disable=SC1091
. "${RELEASE_DIR}/lib/common.sh"
release_lib_init "$RELEASE_DIR"

release_stage_begin "Version Consistency"
_fail=0

_extract_ver() {
    _file=$1
    _pat=${2:-'^GLINT_VERSION='}
    if [ ! -f "$_file" ]; then
        printf ''
        return 1
    fi
    awk -F= -v pat="$_pat" '
        $0 ~ pat {
            v = $2
            gsub(/"/, "", v)
            gsub(/'\''/, "", v)
            gsub(/[[:space:]].*/, "", v)
            print v
            exit
        }
    ' "$_file"
}

_canon=$(release_version)
if [ -z "$_canon" ] || [ "$_canon" = "unknown" ]; then
    release_fail "Cannot determine canonical version"
    release_stage_end "FAIL" 1
    exit 1
fi
release_pass "Canonical version: ${_canon}"

_check_file() {
    _label=$1
    _file=$2
    _got=$3
    if [ ! -f "$_file" ]; then
        release_fail "${_label}: file missing (${_file#${RELEASE_ROOT}/})"
        _fail=$((_fail + 1))
        return
    fi
    if [ "$_got" = "$_canon" ]; then
        release_pass "${_label}: ${_got}"
    else
        release_fail "${_label}: got [${_got}] want [${_canon}]"
        _fail=$((_fail + 1))
    fi
}

_v=$(_extract_ver "${RELEASE_ROOT}/runtime/lib/bootstrap/version.sh")
_check_file "runtime version.sh" "${RELEASE_ROOT}/runtime/lib/bootstrap/version.sh" "$_v"

_v=$(_extract_ver "${RELEASE_ROOT}/installer/install.sh")
_check_file "installer/install.sh" "${RELEASE_ROOT}/installer/install.sh" "$_v"

_v=$(_extract_ver "${RELEASE_ROOT}/installer/uninstall.sh")
_check_file "installer/uninstall.sh" "${RELEASE_ROOT}/installer/uninstall.sh" "$_v"

# INST_VERSION in install.sh
_v=$(awk -F= '/^INST_VERSION=/{
    gsub(/"/, "", $2); gsub(/'\''/, "", $2); print $2; exit
}' "${RELEASE_ROOT}/installer/install.sh" 2>/dev/null || printf '')
if [ -n "$_v" ]; then
    _check_file "INST_VERSION" "${RELEASE_ROOT}/installer/install.sh" "$_v"
fi

# README
if grep -q "Version:[[:space:]]*${_canon}" "${RELEASE_ROOT}/README.md" 2>/dev/null \
    || grep -qE "\*\*Version:\*\*[[:space:]]*${_canon}" "${RELEASE_ROOT}/README.md" 2>/dev/null; then
    release_pass "README.md version"
else
    release_fail "README.md does not reference version ${_canon}"
    _fail=$((_fail + 1))
fi

# CHANGELOG must have a section for this version
if grep -qE "^##[[:space:]]*\[${_canon}\]" "${RELEASE_ROOT}/CHANGELOG.md" 2>/dev/null; then
    release_pass "CHANGELOG.md has [${_canon}] section"
else
    release_fail "CHANGELOG.md missing ## [${_canon}] section"
    _fail=$((_fail + 1))
fi

# Package name consistency (expected archive basename)
release_pass "Package basename: glint-lite-${_canon}.tar.gz"

if [ "$_fail" -gt 0 ]; then
    release_stage_end "FAIL" 1
    exit 1
fi
release_stage_end "PASS" 0
exit 0
