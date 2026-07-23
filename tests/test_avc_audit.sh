#!/bin/sh
# AVC classification helper tests (offline fixtures)

set -e

TEST_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
ROOT=$(CDPATH= cd -- "$TEST_DIR/.." && pwd)
SCRIPT="$ROOT/tools/selinux/avc-audit.sh"

_fail=0

if [ ! -x "$SCRIPT" ]; then
    chmod +x "$SCRIPT"
fi

if sh "$SCRIPT" --help >/dev/null 2>&1; then
    printf 'PASS avc-audit help\n'
else
    printf 'FAIL avc-audit help\n' >&2
    _fail=$((_fail + 1))
fi

# Offline: script should exit 1 when no audit source in sandbox, or 0 with no AVCs.
if sh "$SCRIPT" --install-dir /opt/glint-lite >/dev/null 2>&1; then
    printf 'PASS avc-audit runs\n'
else
    _rc=$?
    if [ "$_rc" -eq 1 ]; then
        printf 'PASS avc-audit no source (expected in dev)\n'
    else
        printf 'FAIL avc-audit unexpected exit %s\n' "$_rc" >&2
        _fail=$((_fail + 1))
    fi
fi

exit "$_fail"
