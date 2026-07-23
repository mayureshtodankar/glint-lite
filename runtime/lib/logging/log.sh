# Structured runtime logging (P1.6)

glint_logger_init() {
    if [ -n "${GLINT_LOGGER_READY:-}" ]; then
        return 0
    fi
    GLINT_LOG_FILE="${GLINT_DATA:-${GLINT_ROOT}/data}/glint.log"
    mkdir -p "${GLINT_DATA:-${GLINT_ROOT}/data}" 2>/dev/null || true
    GLINT_LOGGER_READY=1
    return 0
}

_glint_log_escape() {
    printf '%s' "$1" | tr '|' '/'
}

glint_log() {
    _level=$1
    _component=$2
    _collector=$3
    _backend=$4
    _capability=$5
    _status=$6
    _reason=$7
    _duration_ms=$8
    _message=$9

    if [ -z "${GLINT_LOGGER_READY:-}" ]; then
        glint_logger_init || return 1
    fi

    _ts=$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || printf 'unknown')
    _line=$(printf '%s|%s|%s|%s|%s|%s|%s|%s|%s|%s' \
        "$_ts" \
        "$(_glint_log_escape "$_level")" \
        "$(_glint_log_escape "$_component")" \
        "$(_glint_log_escape "$_collector")" \
        "$(_glint_log_escape "$_backend")" \
        "$(_glint_log_escape "$_capability")" \
        "$(_glint_log_escape "$_status")" \
        "$(_glint_log_escape "$_reason")" \
        "$(_glint_log_escape "$_duration_ms")" \
        "$(_glint_log_escape "$_message")")

    printf '%s\n' "$_line" >> "${GLINT_LOG_FILE}" 2>/dev/null || true

    if [ "$_level" = TRACE ] && glint_trace_enabled 2>/dev/null; then
        printf 'glint-trace [log]: %s\n' "$_message" >&2
    fi
    return 0
}

glint_log_info() {
    _component=$1
    _collector=$2
    _backend=$3
    _capability=$4
    _status=$5
    _reason=$6
    _duration_ms=$7
    shift 7
    _message=$*
    glint_log INFO "$_component" "$_collector" "$_backend" "$_capability" \
        "$_status" "$_reason" "$_duration_ms" "$_message"
}

glint_log_warn() {
    _component=$1
    _collector=$2
    _backend=$3
    _capability=$4
    _status=$5
    _reason=$6
    _duration_ms=$7
    shift 7
    _message=$*
    glint_log WARN "$_component" "$_collector" "$_backend" "$_capability" \
        "$_status" "$_reason" "$_duration_ms" "$_message"
}

glint_log_error() {
    _component=$1
    _collector=$2
    _backend=$3
    _capability=$4
    _status=$5
    _reason=$6
    _duration_ms=$7
    shift 7
    _message=$*
    glint_log ERROR "$_component" "$_collector" "$_backend" "$_capability" \
        "$_status" "$_reason" "$_duration_ms" "$_message"
}
