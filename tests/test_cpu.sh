#!/bin/sh
# CPU /proc/stat parser regression tests

set -e

TEST_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
ROOT=$(CDPATH= cd -- "$TEST_DIR/.." && pwd)
FIXTURES="$TEST_DIR/fixtures"

GLINT_ROOT="$ROOT/runtime"
GLINT_CACHE=$(mktemp -d "${TMPDIR:-/tmp}/glint-cpu-test.XXXXXX")
export GLINT_ROOT GLINT_CACHE
mkdir -p "$GLINT_CACHE"

# shellcheck disable=SC1091
. "$ROOT/runtime/lib/common.sh"
glint_init
# shellcheck disable=SC1091
. "$ROOT/runtime/lib/cpu.sh"

_fail=0

assert_eq() {
    _label=$1
    _want=$2
    _got=$3
    if [ "$_want" != "$_got" ]; then
        printf 'FAIL %s: want %s got %s\n' "$_label" "$_want" "$_got" >&2
        _fail=$((_fail + 1))
    else
        printf 'PASS %s\n' "$_label"
    fi
}

_read_pair() {
    _file=$1
    _line=$(_read_cpu_stat_from_file "$_file")
    _total=${_line%% *}
    _idle=${_line#* }
    printf '%s %s' "$_total" "$_idle"
}

IFS=' ' read -r _p_total _p_idle <<EOF
$(_read_pair "$FIXTURES/proc_stat_sample1.txt")
EOF
IFS=' ' read -r _c_total _c_idle <<EOF
$(_read_pair "$FIXTURES/proc_stat_sample2.txt")
EOF

_usage=$(_calc_cpu_usage "$_p_total" "$_p_idle" "$_c_total" "$_c_idle")
_dt=$((_c_total - _p_total))
_di=$((_c_idle - _p_idle))
_want=$(( (_dt - _di) * 100 / _dt ))
assert_eq "cpu usage from fixtures" "$_want" "$_usage"

_first=$(_calc_cpu_usage 0 0 "$_c_total" "$_c_idle")
# With prev=0,0 and curr from sample2 - should not assume 100%
if [ "$_first" -eq 100 ] 2>/dev/null; then
    printf 'FAIL first sample must not return 100%%\n' >&2
    _fail=$((_fail + 1))
else
    printf 'PASS first sample not 100%%\n'
fi

_neg=$(_normalize_cpu_usage "-5")
assert_eq "negative clamp" "0" "$_neg"

_over=$(_normalize_cpu_usage "150")
assert_eq "upper clamp" "100" "$_over"

rm -rf "$GLINT_CACHE"
exit "$_fail"
