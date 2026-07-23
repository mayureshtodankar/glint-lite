#!/bin/sh
# POSIX shell compatibility scan for release eligibility.
# Detects Bash-only constructs. Avoids false positives on [[:class:]],
# awk function definitions, and JavaScript snippets.

set -eu

RELEASE_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
RELEASE_ROOT=$(CDPATH= cd -- "${RELEASE_DIR}/../.." && pwd)
# shellcheck disable=SC1091
. "${RELEASE_DIR}/lib/common.sh"
release_lib_init "$RELEASE_DIR"

release_stage_begin "POSIX Validation"

_rc_file=$(mktemp "${RELEASE_OUT}/posixXXXXXX")
: > "$_rc_file"

_scan_file() {
    _file=$1
    _rel=${_file#${RELEASE_ROOT}/}

    if ! sh -n "$_file" 2>/dev/null; then
        _err=$(sh -n "$_file" 2>&1 | head -n 1)
        release_fail "sh -n: ${_rel} — ${_err}"
        printf 'x' >> "$_rc_file"
        return
    fi

    # Bash [[ ]] — exclude character classes [[:space:]] and quoted patterns.
    _hit=$(grep -n '\[\[' "$_file" 2>/dev/null \
        | grep -v '\[\[:' \
        | grep -vE '^[0-9]+:[[:space:]]*#' \
        | grep -v "Bash double-bracket" \
        | grep -v 'grep -oE' \
        | grep -v "\\\\\\[\\[" \
        | head -n 1 || true)
    if [ -n "$_hit" ]; then
        # Ignore lines that are only documenting the token
        case "$_hit" in
            *'release_fail'*|*'printf'*) ;;
            *)
                release_fail "Bash double-bracket: ${_rel}:${_hit}"
                printf 'x' >> "$_rc_file"
                return
                ;;
        esac
    fi

    # Bash `function name {` / `function name()` — not awk `function name(args)`.
    _hit=$(grep -nE '^[[:space:]]*function[[:space:]]+[A-Za-z_][A-Za-z0-9_]*[[:space:]]*(\(\)|\{)' \
        "$_file" 2>/dev/null | grep -vE '^[0-9]+:[[:space:]]*#' | head -n 1 || true)
    if [ -n "$_hit" ]; then
        release_fail "Bash function keyword: ${_rel}:${_hit}"
        printf 'x' >> "$_rc_file"
        return
    fi

    # Process substitution: >( and <( — not <script>(function...
    _hit=$(grep -nE '\bmapfile\b|\breadarray\b|\$\{[A-Za-z_][A-Za-z0-9_]*\^\^|\$\{[A-Za-z_][A-Za-z0-9_]*,,|^[[:space:]]*declare[[:space:]]' \
        "$_file" 2>/dev/null | grep -vE '^[0-9]+:[[:space:]]*#' | head -n 1 || true)
    if [ -z "$_hit" ]; then
        _hit=$(grep -nE '(^|[^A-Za-z0-9_])>\(' "$_file" 2>/dev/null \
            | grep -vE '^[0-9]+:[[:space:]]*#' \
            | grep -v 'grep -n' \
            | head -n 1 || true)
    fi
    if [ -z "$_hit" ]; then
        _hit=$(grep -nE '(^|[^A-Za-z0-9_])<\(' "$_file" 2>/dev/null \
            | grep -vE '^[0-9]+:[[:space:]]*#' \
            | grep -v 'grep -n' \
            | head -n 1 || true)
    fi
    if [ -n "$_hit" ]; then
        release_fail "Bash-ism: ${_rel}:${_hit}"
        printf 'x' >> "$_rc_file"
    fi
}

for _tree in \
    "${RELEASE_ROOT}/runtime" \
    "${RELEASE_ROOT}/installer" \
    "${RELEASE_ROOT}/shared" \
    "${RELEASE_ROOT}/tools/release" \
    "${RELEASE_ROOT}/tests"
do
    [ -d "$_tree" ] || continue
    find "$_tree" -type f \( -name '*.sh' -o -name 'glintctl' \) 2>/dev/null \
    | while IFS= read -r _file; do
        [ -f "$_file" ] || continue
        _scan_file "$_file"
    done
done

for _file in "${RELEASE_ROOT}/install.sh" "${RELEASE_ROOT}/tools/release.sh"; do
    [ -f "$_file" ] || continue
    _scan_file "$_file"
done

_fail_count=$(wc -c < "$_rc_file" 2>/dev/null | tr -d ' ')
rm -f "$_rc_file"

if command -v dash >/dev/null 2>&1; then
    release_pass "dash available for optional validation"
else
    release_warn "dash not installed (optional)"
fi

if [ "${_fail_count:-0}" -gt 0 ] 2>/dev/null; then
    release_stage_end "FAIL" 1
    exit 1
fi
release_pass "POSIX sh -n and bash-ism scan clean"
release_stage_end "PASS" 0
exit 0
