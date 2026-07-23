#!/bin/sh
# Classify Glint Lite SELinux AVC denials for troubleshooting.
# Does not generate or install policy modules.

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
GLINT_ROOT="${GLINT_ROOT:-$ROOT}"

_usage() {
    cat <<'EOF'
Usage: tools/selinux/avc-audit.sh [--since recent|today|boot] [--install-dir PATH]

Analyze AVC denials and classify them for Glint Lite troubleshooting.
Does not modify policy or run audit2allow automatically.

Classes:
  Runtime bug          Collector accessed a resource that should be filtered
  Policy gap           Legitimate runtime need missing from glint-lite.te
  Incorrect file label File context or restorecon issue
  Expected denial      Intentionally skipped protected resource
  Unknown              Needs manual review
EOF
}

_since=recent
_install_dir="${GLINT_INSTALL_DIR:-/opt/glint-lite}"

while [ $# -gt 0 ]; do
    case "$1" in
        -h|--help) _usage; exit 0 ;;
        --since) _since=${2:-recent}; shift 2 ;;
        --install-dir) _install_dir=$2; shift 2 ;;
        *) printf 'Unknown option: %s\n' "$1" >&2; _usage; exit 2 ;;
    esac
done

_avc_lines() {
    if command -v ausearch >/dev/null 2>&1; then
        case "$_since" in
            today) ausearch -m avc -ts today --raw 2>/dev/null ;;
            boot) ausearch -m avc -ts boot --raw 2>/dev/null ;;
            *) ausearch -m avc -ts recent --raw 2>/dev/null ;;
        esac
        return 0
    fi
    if [ -r /var/log/audit/audit.log ]; then
        grep 'type=AVC' /var/log/audit/audit.log 2>/dev/null
        return 0
    fi
    return 1
}

_classify_line() {
    _line=$1
    _class="Unknown"
    _reason="manual review required"

    case "$_line" in
        *"scontext=system_u:system_r:httpd_sys_script_t:"*)
            ;;
        *)
            printf 'Unknown|not a Glint CGI (httpd_sys_script_t) denial\n'
            return
            ;;
    esac

    case "$_line" in
        *"${_install_dir}/data"*|*httpd_sys_rw_content_t*)
            _class="Incorrect file label"
            _reason="cache/data path label or semanage mapping"
            ;;
        *"${_install_dir}/cgi-bin"*|*httpd_sys_script_exec_t*)
            _class="Incorrect file label"
            _reason="CGI script execution context"
            ;;
        *"${_install_dir}/static"*|*httpd_sys_content_t*)
            _class="Incorrect file label"
            _reason="static/lib/config content label"
            ;;
        *"avc: denied { setcap }"*|*comm="ip"*)
            case "$_line" in
                *comm="ip"*)
                    _class="Runtime bug"
                    _reason="ip triggers setcap denial under httpd; use proc/sysfs fallback"
                    ;;
            esac
            ;;
        *"tcontext=system_u:object_r:proc_net_t:"*)
            _class="Runtime bug"
            _reason="collector should use ip instead of /proc/net"
            ;;
        *"tcontext=system_u:object_r:sysfs_t:"*|*"/sys/class/net"*)
            _class="Runtime bug"
            _reason="collector should use ip/ethtool/iw instead of sysfs"
            ;;
        *tracefs*|*debugfs*|*securityfs*|*configfs*|*pstore*|*bpf*|*cgroup2*)
            _class="Expected denial"
            _reason="pseudo filesystem intentionally not monitored"
            ;;
        *"tcontext=system_u:object_r:proc_t:"*)
            _class="Policy gap"
            _reason="/proc read for CPU, memory, or mounts may need proc_t allow"
            ;;
        *"tcontext=system_u:object_r:bin_t:"*)
            _class="Policy gap"
            _reason="utility execution (df, ip, awk) may need bin_t allow"
            ;;
        *"tcontext=system_u:object_r:shell_exec_t:"*)
            _class="Policy gap"
            _reason="shell script interpreter execution"
            ;;
        *"/proc/1/"*)
            _class="Runtime bug"
            _reason="init detection must not inspect PID 1"
            ;;
    esac

    printf '%s|%s\n' "$_class" "$_reason"
}

printf 'Glint Lite AVC audit\n'
printf 'Install dir: %s\n' "$_install_dir"
printf 'Source: %s\n' "$(command -v ausearch >/dev/null 2>&1 && printf ausearch || printf audit.log)"

_lines=$(_avc_lines) || {
    printf 'No AVC source available (ausearch or /var/log/audit/audit.log).\n'
    exit 1
}

if [ -z "$_lines" ]; then
    printf 'No AVC denials found for window: %s\n' "$_since"
    exit 0
fi

_runtime_bug=0
_policy_gap=0
_label=0
_expected=0
_unknown=0
_total=0

printf '\nClassified denials:\n'
printf '%s\n' "$_lines" | while IFS= read -r _line; do
    [ -z "$_line" ] && continue
    _total=$((_total + 1))
    _result=$(_classify_line "$_line")
    _class=${_result%%|*}
    _reason=${_result#*|}
    case "$_class" in
        "Runtime bug") _runtime_bug=$((_runtime_bug + 1)) ;;
        "Policy gap") _policy_gap=$((_policy_gap + 1)) ;;
        "Incorrect file label") _label=$((_label + 1)) ;;
        "Expected denial") _expected=$((_expected + 1)) ;;
        *) _unknown=$((_unknown + 1)) ;;
    esac
    _comm=$(printf '%s' "$_line" | sed -n 's/.* comm="\([^"]*\)".*/\1/p')
    _tctx=$(printf '%s' "$_line" | sed -n 's/.* tcontext=\([^ ]*\).*/\1/p')
    printf '  [%s] comm=%s tcontext=%s\n' "$_class" "${_comm:-?}" "${_tctx:-?}"
    printf '         %s\n' "$_reason"
done

printf '\nSummary:\n'
printf '  Total lines processed: see classified output above\n'
printf '  Fix file labels with semanage fcontext + restorecon before expanding TE policy.\n'
printf '  Review glint-lite.te manually; do not deploy audit2allow output as production policy.\n'

exit 0
