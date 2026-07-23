#!/bin/sh
# Glint Lite Internal Release Audit
# Internal developer tool only — not part of the runtime product, installer, or public release.
#
# Usage:
#   sh tools/audit/audit.sh           # full audit (default)
#   sh tools/audit/audit.sh --full
#   sh tools/audit/audit.sh --quick   # fast pre-commit checks
#
# Checks are self-discovered: every executable file in checks/ is run in lexical
# order when its "# audit-modes:" tag includes the selected mode.

AUDIT_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
AUDIT_ROOT=$(CDPATH= cd -- "$AUDIT_DIR/../.." && pwd)
AUDIT_LIB="${AUDIT_DIR}/lib"
AUDIT_MODE="full"

while [ $# -gt 0 ]; do
    case "$1" in
        --quick)
            AUDIT_MODE="quick"
            ;;
        --full)
            AUDIT_MODE="full"
            ;;
        -h|--help)
            printf 'Usage: %s [--quick | --full]\n' "$0"
            printf '\n  --quick   Fast pre-commit checks (structure, syntax, permissions, docs)\n'
            printf '  --full    Complete release audit including tests and benchmarks\n'
            exit 0
            ;;
        *)
            printf 'Unknown option: %s\n' "$1" >&2
            printf 'Run: %s --help\n' "$0" >&2
            exit 2
            ;;
    esac
    shift
done

# shellcheck source=lib/common.sh
. "${AUDIT_LIB}/common.sh"
# shellcheck source=lib/report.sh
. "${AUDIT_LIB}/report.sh"

audit_init
audit_detect_version
audit_collect_metadata

export AUDIT_DIR AUDIT_ROOT AUDIT_RESULTS AUDIT_STATS AUDIT_META AUDIT_TS AUDIT_DATE AUDIT_VERSION AUDIT_MODE

printf '====================================================\n'
printf 'Glint Lite Internal Release Audit\n'
audit_print_metadata_header
printf '====================================================\n'

_checks_dir="${AUDIT_DIR}/checks"
_reports_dir="${AUDIT_DIR}/reports"

if [ ! -d "$_checks_dir" ]; then
    printf 'FAIL  Audit checks directory missing\n' >&2
    exit 2
fi

_check_count=0
while IFS= read -r _check; do
    [ -n "$_check" ] || continue
    [ -f "$_check" ] && [ -x "$_check" ] || continue

    _check_count=$((_check_count + 1))
    _name=$(audit_check_name_from_script "$_check")

    if "$_check"; then
        :
    else
        printf 'WARN  Check script error: %s\n' "$(basename "$_check")" >&2
        printf 'DETAIL|%s|WARN|Check script exited with error\n' "$_name" >> "$AUDIT_RESULTS"
        printf 'CHECK|%s|WARN|\n' "$_name" >> "$AUDIT_RESULTS"
    fi

    _status=$(awk -F'|' -v n="$_name" '$1 == "CHECK" && $2 == n { print $3; exit }' "$AUDIT_RESULTS")
    _status=${_status:-UNKNOWN}
    printf '%s  %s\n' "$(audit_status_pad "$_status")" "$_name"
done <<EOF
$(audit_discover_checks "$_checks_dir" "$AUDIT_MODE")
EOF

if [ "$_check_count" -eq 0 ]; then
    printf 'FAIL  No executable checks found for mode: %s\n' "$AUDIT_MODE" >&2
    printf 'DETAIL|Audit Runner|FAIL|No checks matched mode %s\n' "$AUDIT_MODE" >> "$AUDIT_RESULTS"
    printf 'CHECK|Audit Runner|FAIL|\n' >> "$AUDIT_RESULTS"
    printf 'FAIL   Audit Runner\n'
fi

audit_finalize_metadata
audit_aggregate_results

_txt="${_reports_dir}/audit-${AUDIT_TS}.txt"
_html="${_reports_dir}/audit-${AUDIT_TS}.html"
_json="${_reports_dir}/audit-${AUDIT_TS}.json"

audit_write_text_report "$_txt"
audit_write_html_report "$_html"
audit_write_json_report "$_json"

audit_print_console_summary

printf '\nReports written:\n'
printf '  %s\n' "$_txt"
printf '  %s\n' "$_html"
printf '  %s\n' "$_json"

rm -f "${AUDIT_DIR}/reports/.audit-results-"*.tmp \
    "${AUDIT_DIR}/reports/.audit-stats-"*.tmp \
    "${AUDIT_DIR}/reports/.audit-meta-"*.tmp 2>/dev/null || true

if [ "$AUDIT_FAIL_COUNT" -gt 0 ] 2>/dev/null; then
    exit 2
fi
if [ "$AUDIT_WARN_COUNT" -gt 0 ] 2>/dev/null; then
    exit 1
fi
exit 0
