#!/bin/sh
# UI consistency regression — header/footer/nav/theme and shared runtime fields.

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
GLINT_ROOT="$ROOT/runtime"
GLINT_DATA=$(mktemp -d "${TMPDIR:-/tmp}/glint-ui-test.XXXXXX")
GLINT_CACHE="${GLINT_DATA}/cache"
export GLINT_ROOT GLINT_DATA GLINT_CACHE
mkdir -p "$GLINT_CACHE"

_fail=0

assert_contains() {
    _label=$1
    _needle=$2
    _hay=$3
    case "$_hay" in
        *"$_needle"*) printf 'PASS %s\n' "$_label" ;;
        *)
            printf 'FAIL %s: missing [%s]\n' "$_label" "$_needle" >&2
            _fail=$((_fail + 1))
            ;;
    esac
}

assert_absent() {
    _label=$1
    _needle=$2
    _hay=$3
    case "$_hay" in
        *"$_needle"*)
            printf 'FAIL %s: unexpectedly found [%s]\n' "$_label" "$_needle" >&2
            _fail=$((_fail + 1))
            ;;
        *) printf 'PASS %s\n' "$_label" ;;
    esac
}

assert_eq() {
    _label=$1
    _want=$2
    _got=$3
    if [ "$_want" = "$_got" ]; then
        printf 'PASS %s\n' "$_label"
    else
        printf 'FAIL %s: want [%s] got [%s]\n' "$_label" "$_want" "$_got" >&2
        _fail=$((_fail + 1))
    fi
}

# shellcheck disable=SC1091
. "$GLINT_ROOT/lib/common.sh"
# shellcheck disable=SC1091
. "$GLINT_ROOT/lib/collectors/system/load.sh"
# shellcheck disable=SC1091
. "$GLINT_ROOT/lib/collectors/cpu/load.sh"
glint_init

_about=$(render_ui_about_page 2>/dev/null)
_diag=$(render_ui_diagnostics_page 0 2>/dev/null)

printf '== shared chrome ==\n'
for _page in about diag; do
    eval "_html=\$_${_page}"
    assert_contains "${_page} site header" 'class="site-header"' "$_html"
    assert_contains "${_page} site footer" 'class="site-footer"' "$_html"
    assert_contains "${_page} theme toggle" 'class="theme-segment"' "$_html"
    assert_contains "${_page} nav dashboard" 'href="./"' "$_html"
    assert_contains "${_page} nav diagnostics" 'href="diagnostics"' "$_html"
    assert_contains "${_page} nav about" 'href="about"' "$_html"
    assert_contains "${_page} favicon svg" 'favicon.svg' "$_html"
    assert_contains "${_page} favicon ico" 'favicon.ico' "$_html"
done

printf '== runtime field consistency ==\n'
_sec_name=$(runtime_security_field name)
_sec_status=$(runtime_security_field status)
_shell=$(_about_shell_runtime)
_ws=$(_about_web_server_label)
_ver=${GLINT_VERSION:-unknown}

assert_contains 'about framework matches state' "<dd>${_sec_name}</dd>" "$_about"
assert_contains 'about status matches state' "<dd>${_sec_status}</dd>" "$_about"
assert_contains 'diag framework matches state' "<dd>${_sec_name}</dd>" "$_diag"
assert_contains 'diag status matches state' "<dd>${_sec_status}</dd>" "$_diag"
assert_contains 'about shell runtime' "$_shell" "$_about"
assert_contains 'diag shell runtime' "$_shell" "$_diag"
assert_contains 'about web server' "$_ws" "$_about"
assert_contains 'diag web server' "$_ws" "$_diag"
assert_contains 'about version' "$_ver" "$_about"
assert_contains 'diag version' "$_ver" "$_diag"
assert_absent 'about no nologin shell' 'nologin' "$_about"
assert_absent 'diag no nologin shell' 'nologin' "$_diag"

printf '== about polish ==\n'
assert_contains 'about short website label' 'mayureshtodankar.com/glint' "$_about"
assert_absent 'about no raw https website text' '>https://mayureshtodankar.com/glint<' "$_about"
assert_contains 'about posix shell label' 'POSIX Shell' "$_about"
assert_contains 'about hero logo' 'hero-logo' "$_about"

printf '== diagnostics polish ==\n'
assert_contains 'diag performance cached tag' 'metric-tag">cached' "$_diag"
assert_absent 'diag no inline (cached) suffix' '(cached)' "$_diag"
assert_contains 'diag advanced labelled' 'Advanced Diagnostics' "$_diag"
# Cache ages must not be raw multi-thousand second dumps when numeric age exists
case "$_diag" in
    *[0-9][0-9][0-9][0-9]s*)
        # Allow n/a; fail only obvious raw large second strings in Cache card region
        _cache_block=$(printf '%s' "$_diag" | awk '/id="diag-cache"/,/<\/section>/')
        case "$_cache_block" in
            *[0-9][0-9][0-9][0-9]s*)
                printf 'FAIL diag cache still shows large raw seconds\n' >&2
                _fail=$((_fail + 1))
                ;;
            *) printf 'PASS diag cache ages humanized or n/a\n' ;;
        esac
        ;;
    *) printf 'PASS diag cache ages humanized or n/a\n' ;;
esac

printf '== format_cache_age helper ==\n'
# Direct unit checks via temporary cache files
_now=$(date +%s)
printf '%s\npayload\n' "$((_now - 30))" > "${GLINT_CACHE}/ui_age_sec"
printf '%s\npayload\n' "$((_now - 125))" > "${GLINT_CACHE}/ui_age_min"
printf '%s\npayload\n' "$((_now - 16809))" > "${GLINT_CACHE}/ui_age_hour"
assert_eq 'age 30s' '30s' "$(_format_cache_age ui_age_sec)"
assert_eq 'age 125s' '2m 5s' "$(_format_cache_age ui_age_min)"
assert_eq 'age 16809s' '4h 40m' "$(_format_cache_age ui_age_hour)"

rm -rf "$GLINT_DATA"

if [ "$_fail" -ne 0 ]; then
    printf 'FAILED %s UI consistency checks\n' "$_fail" >&2
    exit 1
fi
printf 'All UI consistency checks passed\n'
exit 0
