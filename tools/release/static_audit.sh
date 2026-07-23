#!/bin/sh
# Static audit: markers, dangerous permissions, platform-call leakage.

set -eu

RELEASE_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
RELEASE_ROOT=$(CDPATH= cd -- "${RELEASE_DIR}/../.." && pwd)
# shellcheck disable=SC1091
. "${RELEASE_DIR}/lib/common.sh"
release_lib_init "$RELEASE_DIR"

release_stage_begin "Static Audit"
_fail=0

# TODO/FIXME/XXX — not env vars like DEBUG=/GLINT_DEBUG
_todo_hits=0
while IFS= read -r _hit; do
    [ -n "$_hit" ] || continue
    _rel=${_hit#${RELEASE_ROOT}/}
    case "$_rel" in
        tests/*|tools/*|docs/*|CHANGELOG.md) continue ;;
    esac
    release_fail "Marker in production: ${_rel}"
    _todo_hits=$((_todo_hits + 1))
    _fail=$((_fail + 1))
done <<EOF
$(grep -rInE '(^|[^A-Za-z0-9_])(TODO|FIXME)([^A-Za-z0-9_]|$)|(^|[^A-Za-z0-9_])XXX([^A-Za-z0-9_]|$)|echo[[:space:]]+"debug"|printf[[:space:]]+"debug"|echo[[:space:]]+'\''debug'\''' \
    "${RELEASE_ROOT}/runtime" "${RELEASE_ROOT}/installer" "${RELEASE_ROOT}/shared" \
    "${RELEASE_ROOT}/install.sh" 2>/dev/null \
    | grep -v 'Binary' | head -n 40 || true)
EOF
if [ "$_todo_hits" -eq 0 ]; then
    release_pass "No TODO/FIXME/debug markers in production paths"
fi

_chmod_hits=0
while IFS= read -r _hit; do
    [ -n "$_hit" ] || continue
    _rel=${_hit#${RELEASE_ROOT}/}
    case "$_rel" in
        tests/*|tools/*) continue ;;
    esac
    release_fail "Dangerous permissions: ${_rel}"
    _chmod_hits=$((_chmod_hits + 1))
    _fail=$((_fail + 1))
done <<EOF
$(grep -rInE 'chmod[[:space:]]+777\b|chmod[[:space:]]+-R[[:space:]]+777\b' \
    "${RELEASE_ROOT}/runtime" "${RELEASE_ROOT}/installer" "${RELEASE_ROOT}/shared" \
    "${RELEASE_ROOT}/extras" 2>/dev/null | grep -v Binary | head -n 20 || true)
EOF
if [ "$_chmod_hits" -eq 0 ]; then
    release_pass "No chmod 777 in product paths"
fi

# Platform tools — ignore comments; allow maintenance + security + platform paths.
_plat_hits=0
while IFS= read -r _file; do
    [ -f "$_file" ] || continue
    _rel=${_file#${RELEASE_ROOT}/}
    release_platform_path_ok "$_rel" && continue
    case "$_rel" in
        runtime/lib/maintenance/*) continue ;;
    esac
    # Non-comment lines only
    _line=$(grep -nE '(^|[^A-Za-z0-9_])(apt-get|dnf|yum|apk|pacman|zypper|systemctl|chkconfig|a2enmod|a2enconf|restorecon|setenforce)([^A-Za-z0-9_]|$)' \
        "$_file" 2>/dev/null | grep -vE '^[0-9]+:[[:space:]]*#' | head -n 1 || true)
    if [ -n "$_line" ]; then
        release_fail "Platform call outside abstraction: ${_rel} (${_line})"
        _plat_hits=$((_plat_hits + 1))
        _fail=$((_fail + 1))
    fi
done <<EOF
$(find "${RELEASE_ROOT}/runtime" "${RELEASE_ROOT}/installer" "${RELEASE_ROOT}/shared" \
    -type f -name '*.sh' 2>/dev/null)
EOF
if [ "$_plat_hits" -eq 0 ]; then
    release_pass "No prohibited platform calls outside abstractions"
fi

if [ "$_fail" -gt 0 ]; then
    release_stage_end "FAIL" 1
    exit 1
fi
release_stage_end "PASS" 0
exit 0
