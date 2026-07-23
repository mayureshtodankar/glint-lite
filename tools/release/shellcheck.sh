#!/bin/sh
# ShellCheck gate for release. Critical (error-severity) issues fail.
# Missing ShellCheck → SKIPPED (does not fail release).

set -eu

RELEASE_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
RELEASE_ROOT=$(CDPATH= cd -- "${RELEASE_DIR}/../.." && pwd)
# shellcheck disable=SC1091
. "${RELEASE_DIR}/lib/common.sh"
release_lib_init "$RELEASE_DIR"

release_stage_begin "ShellCheck"

if ! command -v shellcheck >/dev/null 2>&1; then
    release_skip "ShellCheck not installed"
    release_stage_end "SKIPPED" 0
    exit 0
fi

release_pass "ShellCheck found: $(command -v shellcheck)"

_fail=0
_checked=0
_excludes="SC1090,SC1091,SC2034,SC2086,SC2155,SC2004,SC2016,SC2148"

# Focus on public entrypoints + shared libs for error-severity gate.
_targets=""
for _path in \
    "${RELEASE_ROOT}/install.sh" \
    "${RELEASE_ROOT}/runtime/glintctl" \
    "${RELEASE_ROOT}/runtime/lib/bootstrap"/*.sh \
    "${RELEASE_ROOT}/runtime/lib/maintenance"/*.sh \
    "${RELEASE_ROOT}/shared"/*.sh \
    "${RELEASE_ROOT}/tools/release"/*.sh \
    "${RELEASE_ROOT}/tools/release/lib"/*.sh
do
    [ -f "$_path" ] || continue
    _targets="${_targets} ${_path}"
done

for _file in $_targets; do
    [ -f "$_file" ] || continue
    _checked=$((_checked + 1))
    _rel=${_file#${RELEASE_ROOT}/}
    # -S error: only error severity fails the release
    if shellcheck -x -S error -e "$_excludes" "$_file" >/dev/null 2>&1; then
        release_pass "$_rel"
    else
        _line=$(shellcheck -x -S error -e "$_excludes" "$_file" 2>&1 | head -n 2 | tr '\n' ' ')
        release_fail "${_rel}: ${_line}"
        _fail=$((_fail + 1))
    fi
done

release_pass "Checked ${_checked} entrypoint/script(s) at error severity"

if [ "$_fail" -gt 0 ]; then
    release_stage_end "FAIL" 1
    exit 1
fi
release_stage_end "PASS" 0
exit 0
