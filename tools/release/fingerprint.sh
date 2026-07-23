#!/bin/sh
# Generate SHA256SUMS and SHA512SUMS for release archives.

set -eu

RELEASE_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
RELEASE_ROOT=$(CDPATH= cd -- "${RELEASE_DIR}/../.." && pwd)
# shellcheck disable=SC1091
. "${RELEASE_DIR}/lib/common.sh"
release_lib_init "$RELEASE_DIR"

release_stage_begin "Fingerprint Generation"

_ver=$(release_version)
_archive="${RELEASE_OUT}/glint-lite-${_ver}.tar.gz"

if [ ! -f "$_archive" ]; then
    release_fail "Archive missing: ${_archive}"
    release_stage_end "FAIL" 1
    exit 1
fi

_sha256="${RELEASE_OUT}/SHA256SUMS"
_sha512="${RELEASE_OUT}/SHA512SUMS"

_hash_one() {
    _algo=$1
    _file=$2
    _base=$(basename "$_file")
    if command -v "${_algo}sum" >/dev/null 2>&1; then
        # Deterministic: hash then print "HASH  basename"
        _h=$("${_algo}sum" "$_file" | awk '{ print $1 }')
        printf '%s  %s\n' "$_h" "$_base"
        return 0
    fi
    if command -v openssl >/dev/null 2>&1; then
        _h=$(openssl dgst -"${_algo}" "$_file" 2>/dev/null | awk '{ print $NF }')
        printf '%s  %s\n' "$_h" "$_base"
        return 0
    fi
    return 1
}

if ! _hash_one sha256 "$_archive" > "$_sha256"; then
    release_fail "Unable to compute SHA-256 (need sha256sum or openssl)"
    release_stage_end "FAIL" 1
    exit 1
fi
release_pass "SHA256SUMS"

if ! _hash_one sha512 "$_archive" > "$_sha512"; then
    release_fail "Unable to compute SHA-512"
    release_stage_end "FAIL" 1
    exit 1
fi
release_pass "SHA512SUMS"

release_stage_end "PASS" 0
exit 0
