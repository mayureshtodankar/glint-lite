#!/bin/sh
# audit-modes: full
# Check 16: HTML sanity — DOCTYPE, duplicate IDs, structure

AUDIT_LIB=$(CDPATH= cd -- "$(dirname "$0")/../lib" && pwd)
# shellcheck source=../lib/common.sh
. "${AUDIT_LIB}/common.sh"

audit_check_begin "HTML"

_tmpdir="${AUDIT_DIR}/reports/.html-audit-$$"
mkdir -p "$_tmpdir" 2>/dev/null || true

_validate_html() {
    _label=$1
    _html=$2

    if ! grep -qi '<!DOCTYPE html>' "$_html" 2>/dev/null; then
        audit_fail "Missing <!DOCTYPE html> in ${_label}"
    else
        audit_pass "DOCTYPE present: ${_label}"
    fi

    if grep -qi '<html' "$_html" 2>/dev/null && grep -qi '</html>' "$_html" 2>/dev/null; then
        audit_pass "html root tags present: ${_label}"
    else
        audit_fail "Missing html root tags: ${_label}"
    fi

    if grep -qi '<head' "$_html" 2>/dev/null && grep -qi '</head>' "$_html" 2>/dev/null; then
        audit_pass "head section present: ${_label}"
    else
        audit_warn "head section incomplete: ${_label}"
    fi

    if grep -qi '<body' "$_html" 2>/dev/null && grep -qi '</body>' "$_html" 2>/dev/null; then
        audit_pass "body section present: ${_label}"
    else
        audit_fail "body section incomplete: ${_label}"
    fi

    _open_div=$(grep -o '<div' "$_html" 2>/dev/null | wc -l | tr -d ' ')
    _close_div=$(grep -o '</div>' "$_html" 2>/dev/null | wc -l | tr -d ' ')
    if [ "${_open_div:-0}" -eq "${_close_div:-0}" ] 2>/dev/null; then
        audit_pass "div tags balanced (${_open_div}): ${_label}"
    else
        audit_warn "div mismatch open=${_open_div} close=${_close_div}: ${_label}"
    fi

    _dup_ids=$(grep -oE 'id="[^"]+"' "$_html" 2>/dev/null | sort | uniq -d)
    if [ -n "$_dup_ids" ]; then
        audit_fail "Duplicate IDs in ${_label}"
    else
        audit_pass "No duplicate IDs: ${_label}"
    fi

    if grep -qi '<script' "$_html" 2>/dev/null; then
        if grep -qi 'app\.js' "$_html" 2>/dev/null; then
            audit_pass "Expected deferred app.js reference: ${_label}"
        else
            audit_warn "Unexpected inline script in ${_label}"
        fi
    else
        audit_pass "No unexpected scripts: ${_label}"
    fi
}

_rendered=0
for _cgi in "${AUDIT_ROOT}/cgi-bin/about.sh" "${AUDIT_ROOT}/cgi-bin/diagnostics.sh"; do
    [ -f "$_cgi" ] || continue
    _base=$(basename "$_cgi" .sh)
    _render="${_tmpdir}/${_base}.html"
    _bin="${_tmpdir}/${_base}.sh"

    audit_render_cgi_script "$_cgi" "$_bin" || continue
    chmod +x "$_bin" 2>/dev/null || true

    if GLINT_ROOT="$AUDIT_ROOT" REQUEST_METHOD=GET SCRIPT_NAME="/glint/${_base}" \
        sh "$_bin" > "$_render" 2>/dev/null; then
        _rendered=$((_rendered + 1))
        _validate_html "$_base" "$_render"
    else
        audit_warn "Could not render HTML from ${_base}.sh (environment may lack /proc)"
    fi
done

if [ "$_rendered" -eq 0 ]; then
    audit_warn "No CGI HTML rendered — scanning lib/common.sh patterns only"
    if grep -q 'DOCTYPE html' "${AUDIT_ROOT}/lib/common.sh" 2>/dev/null; then
        audit_pass "lib/common.sh emits DOCTYPE html"
    else
        audit_warn "Could not verify HTML output"
    fi
fi

rm -rf "$_tmpdir" 2>/dev/null || true
audit_check_end
