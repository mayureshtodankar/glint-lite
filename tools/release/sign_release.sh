#!/bin/sh
# Optional GPG detach-sign of the release archive.
# Absence of GPG or signing key → SKIPPED (does not fail release).

set -eu

RELEASE_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
RELEASE_ROOT=$(CDPATH= cd -- "${RELEASE_DIR}/../.." && pwd)
# shellcheck disable=SC1091
. "${RELEASE_DIR}/lib/common.sh"
release_lib_init "$RELEASE_DIR"

release_stage_begin "Release Signing"

_ver=$(release_version)
_archive="${RELEASE_OUT}/glint-lite-${_ver}.tar.gz"
_asc="${_archive}.asc"

if [ ! -f "$_archive" ]; then
    release_fail "Archive missing for signing"
    release_stage_end "FAIL" 1
    exit 1
fi

if ! command -v gpg >/dev/null 2>&1; then
    release_skip "gpg not installed"
    release_stage_end "SKIPPED" 0
    exit 0
fi

if [ -z "${GLINT_RELEASE_GPG_KEY:-}" ]; then
    # Try default secret key; if none, skip.
    if ! gpg --list-secret-keys --with-colons 2>/dev/null | grep -q '^sec:'; then
        release_skip "No GPG secret key configured (set GLINT_RELEASE_GPG_KEY to enable)"
        release_stage_end "SKIPPED" 0
        exit 0
    fi
fi

rm -f "$_asc"
_gpg_args="--batch --yes --detach-sign --armor"
if [ -n "${GLINT_RELEASE_GPG_KEY:-}" ]; then
    _gpg_args="${_gpg_args} --local-user ${GLINT_RELEASE_GPG_KEY}"
fi

# Intentionally do not pass passphrase via CLI; agent/pinentry if required.
# shellcheck disable=SC2086
if gpg $_gpg_args -o "$_asc" "$_archive" 2>/dev/null; then
    release_pass "Signed $(basename "$_asc")"
    release_stage_end "PASS" 0
    exit 0
fi

release_skip "GPG signing unavailable or cancelled"
release_stage_end "SKIPPED" 0
exit 0
