glint_cmd_inc() {
    GLINT_CMD_COUNT=$((GLINT_CMD_COUNT + 1))
}

perf_now_ms() {
    _t=$(date +%s%3N 2>/dev/null)
    case "$_t" in
        ''|*[!0-9]*)
            printf '%s' $(( $(date +%s 2>/dev/null || printf '0') * 1000 ))
            ;;
        *)
            printf '%s' "$_t"
            ;;
    esac
}

perf_record_section() {
    _name=$1
    _ms=$2
    GLINT_PERF_SECTIONS="${GLINT_PERF_SECTIONS}${_name}|${_ms}
"
}

perf_run_section() {
    _name=$1
    shift
    _start=$(perf_now_ms)
    "$@"
    _end=$(perf_now_ms)
    perf_record_section "$_name" $((_end - _start))
}

get_process_rss_kb() {
    if [ -r /proc/self/status ]; then
        awk '/^VmRSS:/ { print int($2); exit }' /proc/self/status 2>/dev/null
        return
    fi
    printf '0'
}

perf_save_dashboard() {
    _total_ms=$1
    _file="${GLINT_CACHE}/perf_dashboard"
    _rss=$(get_process_rss_kb)
    _now=$(date +%s 2>/dev/null || printf '0')
    {
        printf 'total|%s\n' "$_total_ms"
        printf '%s' "$GLINT_PERF_SECTIONS"
        printf 'cmds|%s\n' "${GLINT_CMD_COUNT:-0}"
        printf 'hits|%s\n' "${GLINT_CACHE_HITS:-0}"
        printf 'misses|%s\n' "${GLINT_CACHE_MISSES:-0}"
        printf 'rss|%s\n' "${_rss:-0}"
        printf 'ts|%s\n' "$_now"
    } > "${_file}.tmp" 2>/dev/null && mv "${_file}.tmp" "$_file" 2>/dev/null
}

perf_load_dashboard() {
    _file="${GLINT_CACHE}/perf_dashboard"
    if [ ! -r "$_file" ]; then
        return 1
    fi
    cat "$_file" 2>/dev/null
}
