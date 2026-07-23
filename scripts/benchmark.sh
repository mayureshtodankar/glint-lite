#!/bin/sh
# Glint Lite performance benchmark

GLINT_ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
export GLINT_ROOT
OUT="${1:-${GLINT_ROOT}/benchmark.txt}"

. "${GLINT_ROOT}/lib/common.sh"
. "${GLINT_ROOT}/lib/logs.sh"
. "${GLINT_ROOT}/lib/system.sh"
. "${GLINT_ROOT}/lib/cpu.sh"
. "${GLINT_ROOT}/lib/memory.sh"
. "${GLINT_ROOT}/lib/network.sh"
. "${GLINT_ROOT}/lib/storage.sh"
. "${GLINT_ROOT}/lib/services.sh"
. "${GLINT_ROOT}/lib/health.sh"

glint_init

_run_benchmark() {
    _name=$1
    _script=$2
    _runs=${3:-3}

    _min=999999
    _max=0
    _sum=0
    _i=1

    while [ "$_i" -le "$_runs" ]; do
        GLINT_CACHE_HITS=0
        GLINT_CACHE_MISSES=0
        GLINT_CMD_COUNT=0
        GLINT_PERF_SECTIONS=
        GLINT_METRICS_READY=0
        GLINT_CPU=
        GLINT_MEM=
        GLINT_SYSTEM=
        GLINT_SERVICE_DATA=
        GLINT_NET_READY=0
        GLINT_SYSTEMD_INDEX=

        _start=$(perf_now_ms)
        GLINT_ROOT="$GLINT_ROOT" REQUEST_METHOD=GET SCRIPT_NAME=/glint/ \
            sh "$_script" >/dev/null 2>&1
        _elapsed=$(( $(perf_now_ms) - _start ))

        _sum=$((_sum + _elapsed))
        if [ "$_elapsed" -lt "$_min" ] 2>/dev/null; then
            _min=$_elapsed
        fi
        if [ "$_elapsed" -gt "$_max" ] 2>/dev/null; then
            _max=$_elapsed
        fi
        _i=$((_i + 1))
    done

    _avg=$((_sum / _runs))
    _hits=${GLINT_CACHE_HITS:-0}
    _misses=${GLINT_CACHE_MISSES:-0}
    _cmds=${GLINT_CMD_COUNT:-0}
    _ratio=0
    _total=$((_hits + _misses))
    if [ "$_total" -gt 0 ] 2>/dev/null; then
        _ratio=$((_hits * 100 / _total))
    fi

    printf '%s\n' "$_name"
    printf '  runs=%s avg=%sms min=%sms max=%sms\n' "$_runs" "$_avg" "$_min" "$_max"
    printf '  commands=%s cache_hits=%s cache_misses=%s hit_ratio=%s%%\n' \
        "$_cmds" "$_hits" "$_misses" "$_ratio"
}

{
    printf 'Glint Lite Benchmark\n'
    printf 'Version: %s\n' "${GLINT_VERSION:-unknown}"
    printf 'Date: %s\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || printf 'unknown')"
    printf 'Root: %s\n' "$GLINT_ROOT"
    printf 'Init: %s\n' "$(detect_init_system)"
    printf 'Platform: %s\n\n' "$(get_architecture)"

    _run_benchmark "Dashboard" "${GLINT_ROOT}/cgi-bin/dashboard.sh" 3
    printf '\n'
    _run_benchmark "Diagnostics" "${GLINT_ROOT}/cgi-bin/diagnostics.sh" 3
    printf '\n'

    if [ -x "${GLINT_ROOT}/cgi-bin/api/health.sh" ]; then
        _run_benchmark "Health API" "${GLINT_ROOT}/cgi-bin/api/health.sh" 3
        printf '\n'
    fi
    if [ -x "${GLINT_ROOT}/cgi-bin/api/services.sh" ]; then
        _run_benchmark "Services API" "${GLINT_ROOT}/cgi-bin/api/services.sh" 3
        printf '\n'
    fi

    if _perf=$(perf_load_dashboard 2>/dev/null); then
        printf 'Last dashboard collector timings (ms)\n'
        printf '%s\n' "$_perf" | awk -F'|' '
            $1 == "System" || $1 == "CPU" || $1 == "Memory" || $1 == "Storage" || \
            $1 == "Network" || $1 == "Services" || $1 == "Activity" || $1 == "Health" || \
            $1 == "Rendering" || $1 == "total" {
                printf "  %s: %s\n", $1, $2
            }
        '
    fi
} > "$OUT" 2>&1

printf 'Benchmark written to %s\n' "$OUT"
cat "$OUT"
