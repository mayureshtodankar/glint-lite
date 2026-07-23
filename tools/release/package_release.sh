#!/bin/sh
# Package Glint Lite release archive into release/ (does not modify source tree).

set -eu

RELEASE_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
RELEASE_ROOT=$(CDPATH= cd -- "${RELEASE_DIR}/../.." && pwd)
# shellcheck disable=SC1091
. "${RELEASE_DIR}/lib/common.sh"
release_lib_init "$RELEASE_DIR"

release_stage_begin "Package Generation"

_ver=$(release_version)
_name="glint-lite-${_ver}"
_stage="${RELEASE_OUT}/.pkg-stage-$$"
_archive="${RELEASE_OUT}/${_name}.tar.gz"
_manifest="${RELEASE_OUT}/manifest.txt"

rm -rf "$_stage"
mkdir -p "${_stage}/${_name}"

_copy_tree() {
    _src=$1
    _dst=$2
    if [ ! -e "$_src" ]; then
        release_fail "Missing package component: ${_src#${RELEASE_ROOT}/}"
        return 1
    fi
    mkdir -p "$(dirname "$_dst")"
    cp -R "$_src" "$_dst"
}

_ok=1
_copy_tree "${RELEASE_ROOT}/runtime" "${_stage}/${_name}/runtime" || _ok=0
_copy_tree "${RELEASE_ROOT}/installer" "${_stage}/${_name}/installer" || _ok=0
_copy_tree "${RELEASE_ROOT}/shared" "${_stage}/${_name}/shared" || _ok=0
_copy_tree "${RELEASE_ROOT}/extras" "${_stage}/${_name}/extras" || _ok=0
_copy_tree "${RELEASE_ROOT}/docs" "${_stage}/${_name}/docs" || _ok=0
_copy_tree "${RELEASE_ROOT}/install.sh" "${_stage}/${_name}/install.sh" || _ok=0
_copy_tree "${RELEASE_ROOT}/LICENSE" "${_stage}/${_name}/LICENSE" || _ok=0
_copy_tree "${RELEASE_ROOT}/README.md" "${_stage}/${_name}/README.md" || _ok=0

if [ -f "${RELEASE_ROOT}/NOTICE" ]; then
    _copy_tree "${RELEASE_ROOT}/NOTICE" "${_stage}/${_name}/NOTICE" || _ok=0
else
    release_fail "NOTICE missing"
    _ok=0
fi

if [ -f "${RELEASE_ROOT}/COPYRIGHT" ]; then
    _copy_tree "${RELEASE_ROOT}/COPYRIGHT" "${_stage}/${_name}/COPYRIGHT" || _ok=0
fi

if [ -f "${RELEASE_ROOT}/CHANGELOG.md" ]; then
    cp "${RELEASE_ROOT}/CHANGELOG.md" "${_stage}/${_name}/CHANGELOG.md"
fi
if [ -f "${RELEASE_ROOT}/uninstall.sh" ]; then
    cp "${RELEASE_ROOT}/uninstall.sh" "${_stage}/${_name}/uninstall.sh"
elif [ -f "${RELEASE_ROOT}/installer/uninstall.sh" ]; then
    # Convenience wrapper at package root pointing users at installer uninstall
    printf '%s\n' '#!/bin/sh' \
        'exec /bin/sh "$(CDPATH= cd -- "$(dirname "$0")" && pwd)/installer/uninstall.sh" "$@"' \
        > "${_stage}/${_name}/uninstall.sh"
    chmod 755 "${_stage}/${_name}/uninstall.sh"
fi

# Strip excluded artifacts from the staged tree (never touch source).
find "$_stage" \( \
    -name '.git' -o -name '.gitignore' -o -name '.DS_Store' \
    -o -name '*.tmp' -o -name '*~' -o -name '*.swp' \
    -o -name '.tmp-*' -o -name 'data' \
\) -prune -o -print >/dev/null 2>&1 || true

find "$_stage" -type d -name '.git' -exec rm -rf {} + 2>/dev/null || true
find "$_stage" -type d -name 'tests' -exec rm -rf {} + 2>/dev/null || true
find "$_stage" -type d -name 'tools' -exec rm -rf {} + 2>/dev/null || true
find "$_stage" -type d -name 'cache' -exec rm -rf {} + 2>/dev/null || true
find "$_stage" -name '*.tmp' -delete 2>/dev/null || true
find "$_stage" -name '.DS_Store' -delete 2>/dev/null || true
# Do not ship developer temp data under runtime/
rm -rf "${_stage}/${_name}/runtime/data" 2>/dev/null || true

if [ "$_ok" -ne 1 ]; then
    rm -rf "$_stage"
    release_stage_end "FAIL" 1
    exit 1
fi

# Deterministic tarball when GNU tar is available.
rm -f "$_archive"
(
    CDPATH= cd -- "$_stage" || exit 1
    if tar --version 2>/dev/null | grep -qi 'gnu tar'; then
        tar --sort=name --owner=0 --group=0 --numeric-owner \
            --mtime='UTC 2026-01-01' -czf "$_archive" "$_name"
    else
        tar -czf "$_archive" "$_name"
    fi
)

# Manifest of package contents
{
    printf 'Glint Lite release package\n'
    printf 'Version: %s\n' "$_ver"
    printf 'Archive: %s\n' "$(basename "$_archive")"
    printf 'Generated: %s\n' "$(release_now)"
    printf '\nContents:\n'
    if tar --version 2>/dev/null | grep -qi 'gnu tar'; then
        tar -tzf "$_archive" | sort
    else
        tar -tzf "$_archive"
    fi
} > "$_manifest"

rm -rf "$_stage"

if [ -f "$_archive" ]; then
    release_pass "Created $(basename "$_archive")"
    release_pass "Created manifest.txt"
    release_stage_end "PASS" 0
    exit 0
fi
release_fail "Archive not created"
release_stage_end "FAIL" 1
exit 1
