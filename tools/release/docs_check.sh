#!/bin/sh
# Documentation audit for release eligibility.

set -eu

RELEASE_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
RELEASE_ROOT=$(CDPATH= cd -- "${RELEASE_DIR}/../.." && pwd)
# shellcheck disable=SC1091
. "${RELEASE_DIR}/lib/common.sh"
release_lib_init "$RELEASE_DIR"

release_stage_begin "Documentation Audit"
_fail=0
_warn=0
_ver=$(release_version)

_require() {
    _path=$1
    if [ -f "${RELEASE_ROOT}/${_path}" ]; then
        release_pass "$_path"
    else
        release_fail "Missing required document: ${_path}"
        _fail=$((_fail + 1))
    fi
}

_require "README.md"
_require "LICENSE"
_require "NOTICE"
_require "COPYRIGHT"
_require "CHANGELOG.md"
_require "docs/ARCHITECTURE.md"
_require "docs/ROADMAP.md"
_require "docs/RUNTIME.md"
_require "docs/INSTALLER.md"
_require "docs/BACKENDS.md"
_require "docs/SECURITY.md"
_require "docs/TESTING.md"
_require "docs/RUNTIME_CONTRACTS.md"
_require "docs/SELINUX_RUNTIME_VALIDATION.md"

_broken=0
for _doc in $(find "${RELEASE_ROOT}" -type f -name '*.md' ! -path "${RELEASE_ROOT}/.git/*" | sort); do
    [ -f "$_doc" ] || continue
    _dir=$(dirname "$_doc")
    while IFS= read -r _link; do
        [ -n "$_link" ] || continue
        case "$_link" in
            http://*|https://*|mailto:*) continue ;;
            '#'*) continue ;;
        esac
        _target=$(printf '%s' "${_dir}/${_link}" | sed 's/#.*//')
        if [ ! -e "$_target" ]; then
            release_warn "Broken link in ${_doc#${RELEASE_ROOT}/}: ${_link}"
            _broken=$((_broken + 1))
            _warn=$((_warn + 1))
        fi
    done <<EOF
$(grep -oE '\[[^]]+\]\([^)]+\)' "$_doc" 2>/dev/null \
    | sed -e 's/.*](//' -e 's/)$//' || true)
EOF
done
if [ "$_broken" -eq 0 ]; then
    release_pass "No broken relative markdown links detected"
fi

if [ -n "$_ver" ] && [ "$_ver" != "unknown" ]; then
    if grep -E '^\*\*Version:\*\*' "${RELEASE_ROOT}/docs/ARCHITECTURE.md" 2>/dev/null \
        | grep -vq "$_ver"; then
        release_warn "ARCHITECTURE.md version may be stale (expected ${_ver})"
        _warn=$((_warn + 1))
    fi
fi

if [ "$_fail" -gt 0 ]; then
    release_stage_end "FAIL" 1
    exit 1
fi
release_stage_end "PASS" 0
exit 0
