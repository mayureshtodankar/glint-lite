#!/bin/sh
# License verification for release.

set -eu

RELEASE_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
RELEASE_ROOT=$(CDPATH= cd -- "${RELEASE_DIR}/../.." && pwd)
# shellcheck disable=SC1091
. "${RELEASE_DIR}/lib/common.sh"
release_lib_init "$RELEASE_DIR"

release_stage_begin "License Verification"
_fail=0

if [ -f "${RELEASE_ROOT}/LICENSE" ]; then
    if grep -qi 'GNU AFFERO GENERAL PUBLIC LICENSE' "${RELEASE_ROOT}/LICENSE" \
        && grep -qi 'Version 3' "${RELEASE_ROOT}/LICENSE"; then
        release_pass "LICENSE present (GNU AGPL v3)"
    else
        release_fail "LICENSE present but not recognized as GNU AGPL v3"
        _fail=$((_fail + 1))
    fi
    if grep -qi 'Copyright' "${RELEASE_ROOT}/LICENSE"; then
        release_pass "Copyright notice in LICENSE"
    else
        release_warn "No Copyright line in LICENSE"
    fi
    if [ -f "${RELEASE_ROOT}/NOTICE" ] \
        && grep -qi 'AGPL' "${RELEASE_ROOT}/NOTICE"; then
        release_pass "NOTICE declares AGPL"
    elif [ -f "${RELEASE_ROOT}/NOTICE" ]; then
        release_warn "NOTICE present but does not mention AGPL"
    fi
else
    release_fail "LICENSE missing"
    _fail=$((_fail + 1))
fi

if [ -f "${RELEASE_ROOT}/NOTICE" ]; then
    release_pass "NOTICE present"
else
    release_fail "NOTICE missing (required in release package)"
    _fail=$((_fail + 1))
fi

if [ -f "${RELEASE_ROOT}/COPYRIGHT" ] && [ -s "${RELEASE_ROOT}/COPYRIGHT" ]; then
    release_pass "COPYRIGHT present (non-empty)"
else
    release_fail "COPYRIGHT missing or empty"
    _fail=$((_fail + 1))
fi

# Third-party acknowledgements (best-effort)
if [ -f "${RELEASE_ROOT}/NOTICE" ] || [ -f "${RELEASE_ROOT}/docs/SECURITY.md" ]; then
    release_pass "Third-party / security docs available for acknowledgements"
fi

if [ "$_fail" -gt 0 ]; then
    release_stage_end "FAIL" 1
    exit 1
fi
release_stage_end "PASS" 0
exit 0
