#!/bin/sh
# systemd show parser regression tests

set -e

TEST_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
ROOT=$(CDPATH= cd -- "$TEST_DIR/.." && pwd)
FIXTURES="$TEST_DIR/fixtures"

GLINT_ROOT="$ROOT/runtime"
GLINT_CACHE=$(mktemp -d "${TMPDIR:-/tmp}/glint-svc-test.XXXXXX")
export GLINT_ROOT GLINT_CACHE
mkdir -p "$GLINT_CACHE"

# shellcheck disable=SC1091
. "$ROOT/runtime/lib/common.sh"
glint_init
# shellcheck disable=SC1091
. "$ROOT/runtime/lib/services.sh"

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

_map_from_fixture() {
    _id=$1
    awk -F'|' -v u="$_id" '$1 == u { print $2 "|" $3 "|" $4; exit }' <<EOF
$(_parse_systemd_show < "$FIXTURES/systemctl_show_sample.txt")
EOF
}

_check_unit() {
    _unit=$1
    _want=$2
    _props=$(_map_from_fixture "$_unit")
    _load=${_props%%|*}
    _rest=${_props#*|}
    _active=${_rest%%|*}
    _file=${_rest#*|}
    _got=$(_classify_service_state "$_load" "$_active" "$_file")
    assert_eq "$_unit" "$_want" "$_got"
}

_check_unit "nginx.service" "running"
_check_unit "ssh.service" "running"
_check_unit "minidlna.service" "stopped"
_check_unit "apache2.service" "stopped"
_check_unit "glint-fcgi.service" "failed"
_check_unit "systemd-timesyncd.service" "masked"
_check_unit "rsyslog.service" "static"
_check_unit "missing.service" "missing"

_units=$(systemd_parse_list_units < "$FIXTURES/systemctl_list_units_sample.txt")
assert_eq "list-units unit count" "8" "$(printf '%s\n' "$_units" | sed '/^$/d' | wc -l | tr -d ' ')"
assert_eq "list-units first unit" "httpd" "$(printf '%s\n' "$_units" | sed -n '1p')"

GLINT_INIT_SYSTEM=systemd
export GLINT_INIT_SYSTEM
GLINT_SVC_DETECTED=""
export GLINT_SVC_DETECTED

_detected=$(_collect_running_services "$(systemd_parse_list_units < "$FIXTURES/systemctl_list_units_sample.txt")")
assert_eq "systemd running service filter" "$(printf '%s\n' chronyd httpd NetworkManager nginx rsyslog sshd | sort | tr '\n' ' ' | sed 's/ $//')" "$(printf '%s\n' "$_detected" | sort | tr '\n' ' ' | sed 's/ $//')"

_rhel_detected=$(_collect_running_services "$(systemd_parse_list_units < "$FIXTURES/systemctl_list_units_rhel10.txt")")
assert_eq "rhel10 running service count" "34" "$(printf '%s\n' "$_rhel_detected" | sed '/^$/d' | wc -l | tr -d ' ')"
assert_eq "rhel10 includes httpd" "httpd" "$(printf '%s\n' "$_rhel_detected" | grep -x httpd || true)"
assert_eq "rhel10 includes sshd" "sshd" "$(printf '%s\n' "$_rhel_detected" | grep -x sshd || true)"
assert_eq "rhel10 excludes journald" "" "$(printf '%s\n' "$_rhel_detected" | grep -x systemd-journald || true)"

GLINT_SYSTEMD_INDEX=$(_parse_systemd_show < "$FIXTURES/systemctl_show_sample.txt")
export GLINT_SYSTEMD_INDEX

# If list-units is empty (common in constrained CGI contexts), discovery falls
# back to systemd show cache and still emits active services.
init_list_running_units() { return 0; }
MONITOR_SERVICES=""
export MONITOR_SERVICES
AUTO_DETECT_SERVICES=1
export AUTO_DETECT_SERVICES
_discover_fb=$(_services_discover)
assert_eq "systemd show fallback includes nginx" "nginx" "$(printf '%s\n' "$_discover_fb" | grep -x nginx || true)"
assert_eq "systemd show fallback includes ssh" "ssh" "$(printf '%s\n' "$_discover_fb" | grep -x ssh || true)"
assert_eq "systemd show fallback excludes journald" "" "$(printf '%s\n' "$_discover_fb" | grep -x systemd-journald || true)"
# Restore init dispatch function for remaining tests.
# shellcheck disable=SC1091
. "$ROOT/runtime/lib/platform/init.sh"

GLINT_SERVICE_DATA="nginx|running
ssh|running
minidlna|stopped
apache2|stopped
glint-fcgi|failed
rsyslog|static
systemd-timesyncd|masked"

_summary=$(get_service_summary)
assert_eq "service summary counts" "2|2|1" "$_summary"

# Accessors must not collect; only collect_services populates runtime state
GLINT_SERVICE_DATA=""
GLINT_SVC_DETECTED=""
GLINT_SERVICES_COLLECTED=0
get_services_data >/dev/null
assert_eq "get_services_data does not collect" "" "${GLINT_SERVICE_DATA:-}"
assert_eq "get_services_json without collect is empty" "0" \
    "$(get_services_json | grep -o '"name"' | wc -l | tr -d ' ')"
MONITOR_SERVICES="nginx,ssh,minidlna"
export MONITOR_SERVICES
collect_services
assert_eq "collect before json" "3" \
    "$(get_services_json | grep -o '"name"' | wc -l | tr -d ' ')"

# Cache pipeline: collect_services is the single producer for both caches
MONITOR_SERVICES="nginx,ssh,minidlna"
export MONITOR_SERVICES
GLINT_SERVICE_DATA=""
GLINT_SVC_DETECTED=""
collect_services 1
assert_eq "collect writes svc_detected" "3" "$(_services_cache_count svc_detected)"
assert_eq "collect writes svc_status_data" "3" "$(_services_cache_count svc_status_data)"
assert_eq "collect populates memory" "3" "$(_services_line_count "${GLINT_SERVICE_DATA:-}")"

GLINT_SERVICE_DATA=""
GLINT_SVC_DETECTED=""
cache_delete svc_detected
cache_delete svc_status_data
collect_services
assert_eq "collect rebuilds missing caches" "3" "$(_services_cache_count svc_detected)"
assert_eq "collect rebuilds status cache" "3" "$(_services_cache_count svc_status_data)"

# Stale empty svc_status_data: collect_services rebuilds from svc_detected mismatch
_sig=$(_services_list_signature "$(printf '%s' "$MONITOR_SERVICES" | tr ',' '\n')")
cache_write svc_detected "$(printf '%s' "$MONITOR_SERVICES" | tr ',' '\n')" 30 "${COLLECTOR_VERSION:-1}"
cache_write_sig svc_detected "$_sig"
cache_write svc_status_data "" 30 "${COLLECTOR_VERSION:-1}"
cache_write_sig svc_status_data "$_sig"
GLINT_SERVICE_DATA=""
GLINT_SVC_DETECTED=""
collect_services
assert_eq "collect rebuilds stale empty status" "3" "$(_services_line_count "${GLINT_SERVICE_DATA:-}")"

# CGI/web user path: live discovery unavailable but published cache is valid
MONITOR_SERVICES=""
export MONITOR_SERVICES
AUTO_DETECT_SERVICES=0
export AUTO_DETECT_SERVICES
GLINT_SERVICE_DATA=""
GLINT_SVC_DETECTED=""
collect_services 0 read
assert_eq "collect uses cache when discovery empty" "3" "$(_services_line_count "${GLINT_SERVICE_DATA:-}")"
assert_eq "read mode cache state" "read_ok" "${GLINT_SVC_CACHE_STATE:-}"

# API read mode must not require write permission
_read_cache="$GLINT_CACHE"
_read_dir=$(mktemp -d "${TMPDIR:-/tmp}/glint-svc-read.XXXXXX")
GLINT_CACHE="$_read_dir"
export GLINT_CACHE
MONITOR_SERVICES="nginx,ssh,minidlna"
export MONITOR_SERVICES
AUTO_DETECT_SERVICES=1
export AUTO_DETECT_SERVICES
_sig=$(_services_list_signature "$(printf '%s' "$MONITOR_SERVICES" | tr ',' '\n')")
cache_write svc_detected "$(printf '%s' "$MONITOR_SERVICES" | tr ',' '\n')" 30 "${COLLECTOR_VERSION:-1}"
cache_write_sig svc_detected "$_sig"
cache_write svc_status_data "nginx|running
ssh|running
minidlna|stopped" 30 "${COLLECTOR_VERSION:-1}"
cache_write_sig svc_status_data "$_sig"
chmod 555 "$GLINT_CACHE"
GLINT_SERVICE_DATA=""
GLINT_SVC_DETECTED=""
collect_services 0 read
assert_eq "read mode serves cache without write access" "3" \
    "$(_services_line_count "${GLINT_SERVICE_DATA:-}")"
assert_eq "read mode state without write access" "read_ok" "${GLINT_SVC_CACHE_STATE:-}"
chmod 755 "$GLINT_CACHE"
rm -rf "$_read_dir"

# Write failure must not destroy existing cache
_write_dir=$(mktemp -d "${TMPDIR:-/tmp}/glint-svc-write.XXXXXX")
GLINT_CACHE="$_write_dir"
export GLINT_CACHE
MONITOR_SERVICES="nginx,ssh"
export MONITOR_SERVICES
collect_services 1
_before=$(cat "$(cache_key_path svc_detected)" 2>/dev/null)
chmod 555 "$GLINT_CACHE"
GLINT_SERVICE_DATA=""
GLINT_SVC_DETECTED=""
MONITOR_SERVICES="nginx,ssh,httpd"
export MONITOR_SERVICES
collect_services
_after=$(cat "$(cache_key_path svc_detected)" 2>/dev/null)
assert_eq "failed refresh keeps previous cache" "$_before" "$_after"
assert_eq "failed refresh preserves fresh memory" "3" "$(_services_line_count "${GLINT_SERVICE_DATA:-}")"
assert_eq "failed refresh memory state" "refresh_failed_memory" "${GLINT_SVC_CACHE_STATE:-}"
chmod 755 "$GLINT_CACHE"
rm -rf "$_write_dir"

# Expired cache: read mode serves stale data when discovery is unavailable
_stale_dir=$(mktemp -d "${TMPDIR:-/tmp}/glint-svc-stale.XXXXXX")
GLINT_CACHE="$_stale_dir"
export GLINT_CACHE
MONITOR_SERVICES="nginx,ssh"
export MONITOR_SERVICES
collect_services 1
# Force cache TTL expiry without deleting files
_now=$(date +%s 2>/dev/null || printf '0')
_expired=$((_now - 120))
_sed_expiry="1s/.*/${_expired}/"
sed "$_sed_expiry" "$(cache_key_path svc_detected)" > "$(cache_key_path svc_detected).tmp" \
    && mv "$(cache_key_path svc_detected).tmp" "$(cache_key_path svc_detected)"
sed "$_sed_expiry" "$(cache_key_path svc_status_data)" > "$(cache_key_path svc_status_data).tmp" \
    && mv "$(cache_key_path svc_status_data).tmp" "$(cache_key_path svc_status_data)"
chmod 555 "$GLINT_CACHE"
AUTO_DETECT_SERVICES=0
export AUTO_DETECT_SERVICES
MONITOR_SERVICES=""
export MONITOR_SERVICES
GLINT_SERVICE_DATA=""
GLINT_SVC_DETECTED=""
collect_services 0 read
assert_eq "read mode serves expired cache when discovery empty" "2" \
    "$(_services_line_count "${GLINT_SERVICE_DATA:-}")"
assert_eq "expired cache read state" "read_ok_stale" "${GLINT_SVC_CACHE_STATE:-}"
chmod 755 "$GLINT_CACHE"
rm -rf "$_stale_dir"

# Relaxed cache: no signature sidecars, expired TTL, discovery blocked (CGI/SELinux path)
_relaxed_dir=$(mktemp -d "${TMPDIR:-/tmp}/glint-svc-relaxed.XXXXXX")
GLINT_CACHE="$_relaxed_dir"
export GLINT_CACHE
MONITOR_SERVICES="nginx,ssh"
export MONITOR_SERVICES
cache_write svc_detected "$(printf '%s' "$MONITOR_SERVICES" | tr ',' '\n')" 30 "${COLLECTOR_VERSION:-1}"
cache_write svc_status_data "nginx|running
ssh|stopped" 30 "${COLLECTOR_VERSION:-1}"
_now=$(date +%s 2>/dev/null || printf '0')
_expired=$((_now - 120))
_sed_expiry="1s/.*/${_expired}/"
sed "$_sed_expiry" "$(cache_key_path svc_detected)" > "$(cache_key_path svc_detected).tmp" \
    && mv "$(cache_key_path svc_detected).tmp" "$(cache_key_path svc_detected)"
sed "$_sed_expiry" "$(cache_key_path svc_status_data)" > "$(cache_key_path svc_status_data).tmp" \
    && mv "$(cache_key_path svc_status_data).tmp" "$(cache_key_path svc_status_data)"
chmod 555 "$GLINT_CACHE"
AUTO_DETECT_SERVICES=0
export AUTO_DETECT_SERVICES
MONITOR_SERVICES=""
export MONITOR_SERVICES
GLINT_SERVICE_DATA=""
GLINT_SVC_DETECTED=""
collect_services 0 read
assert_eq "relaxed cache without sig/TTL" "2" \
    "$(_services_line_count "${GLINT_SERVICE_DATA:-}")"
assert_eq "relaxed cache state" "read_ok_relaxed" "${GLINT_SVC_CACHE_STATE:-}"
chmod 755 "$GLINT_CACHE"
rm -rf "$_relaxed_dir"

GLINT_CACHE="$_read_cache"
export GLINT_CACHE
unset MONITOR_SERVICES
unset AUTO_DETECT_SERVICES

# CGI path: collect_services(read) then get_services_json must serialize memory
_json_dir=$(mktemp -d "${TMPDIR:-/tmp}/glint-svc-json.XXXXXX")
GLINT_CACHE="$_json_dir"
export GLINT_CACHE
MONITOR_SERVICES="nginx,ssh,minidlna"
export MONITOR_SERVICES
_sig=$(_services_list_signature "$(printf '%s' "$MONITOR_SERVICES" | tr ',' '\n')")
cache_write svc_detected "$(printf '%s' "$MONITOR_SERVICES" | tr ',' '\n')" 30 "${COLLECTOR_VERSION:-1}"
cache_write_sig svc_detected "$_sig"
cache_write svc_status_data "nginx|running
ssh|running
minidlna|stopped" 30 "${COLLECTOR_VERSION:-1}"
cache_write_sig svc_status_data "$_sig"
chmod 555 "$GLINT_CACHE"
AUTO_DETECT_SERVICES=0
export AUTO_DETECT_SERVICES
MONITOR_SERVICES=""
export MONITOR_SERVICES
GLINT_SERVICE_DATA=""
GLINT_SVC_DETECTED=""
collect_services 0 read
_json=$(get_services_json)
_json_count=$(printf '%s' "$_json" | grep -o '"name"' | wc -l | tr -d ' ')
assert_eq "get_services_json uses read-mode memory" "3" "$_json_count"

# Dashboard path: render_services_section uses the same GLINT_SERVICE_DATA
_html=$(render_services_section)
assert_eq "render_services_section row count" "3" \
    "$(printf '%s' "$_html" | grep -c '<tr><td>' | tr -d ' ')"
assert_eq "render_services_section includes nginx" "1" \
    "$(printf '%s' "$_html" | grep -c '>nginx</td>' | tr -d ' ')"
chmod 755 "$GLINT_CACHE"
rm -rf "$_json_dir"

rm -rf "$GLINT_CACHE"
exit "$_fail"
