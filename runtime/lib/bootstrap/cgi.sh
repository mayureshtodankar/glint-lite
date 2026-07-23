cgi_status() {
    printf 'Status: %s\r\n' "$1"
}

cgi_content_type() {
    printf 'Content-Type: %s\r\n\r\n' "$1"
}

cgi_redirect() {
    _url=$1

    cgi_status "303 See Other"
    printf 'Location: %s\r\n' "$_url"
    printf 'Cache-Control: no-store, no-cache, must-revalidate\r\n'
    printf 'Content-Type: text/plain; charset=utf-8\r\n'
    printf 'Content-Length: 0\r\n'
    printf '\r\n'
}

get_query_param() {
    _name=$1
    _raw=""

    [ -n "${QUERY_STRING:-}" ] || return 1
    _raw=$(printf '%s' "$QUERY_STRING" | tr '&' '\n' | awk -F= -v n="$_name" '$1 == n { print $2; exit }')
    [ -n "$_raw" ] || return 1
    _urldecode "$_raw"
}

query_has_run_flag() {
    _run=""

    _run=$(get_query_param "run") || return 1
    [ "$_run" = "1" ]
}

cgi_error_response() {
    cgi_status "500 Internal Server Error"
    cgi_content_type "text/plain; charset=utf-8"
    printf '%s\n' "Internal Server Error"
}

cgi_log_error() {
    _msg=$1
    if type glint_log_error >/dev/null 2>&1; then
        glint_log_error runtime cgi bootstrap none ERROR cgi_error 0 "$_msg"
        return 0
    fi
    _log="${GLINT_ROOT:-}/data/glint.log"
    if [ -n "${GLINT_DATA:-}" ]; then
        _log="${GLINT_DATA}/glint.log"
    fi
    _ts=$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || printf '%s' 'unknown')
    printf '[%s] ERROR: %s\n' "$_ts" "$_msg" >> "$_log" 2>/dev/null
}

_cgi_data_fingerprint() {
    _data=${1:-}
    if command -v md5sum >/dev/null 2>&1; then
        printf '%s' "$_data" | md5sum 2>/dev/null | awk '{print $1}'
        return 0
    fi
    if command -v cksum >/dev/null 2>&1; then
        printf '%s' "$_data" | cksum 2>/dev/null | awk '{print $1}'
        return 0
    fi
    printf '%s' "${#_data}"
}

_cgi_trace_services_state() {
    _step=$1
    _count=0
    _first=""
    _len=0
    _md5=""
    _state=${GLINT_SVC_CACHE_STATE:-}
    _mode=${GLINT_SVC_CACHE_MODE:-}

    glint_trace_enabled || return 0

    if [ -n "${GLINT_SERVICE_DATA:-}" ]; then
        _count=$(printf '%s\n' "$GLINT_SERVICE_DATA" | sed '/^$/d' | wc -l | tr -d ' ')
        _first=$(printf '%s\n' "$GLINT_SERVICE_DATA" | sed '/^$/d' | sed -n '1p')
        _len=$(printf '%s' "$GLINT_SERVICE_DATA" | wc -c | tr -d ' ')
        _md5=$(_cgi_data_fingerprint "$GLINT_SERVICE_DATA")
    fi

    printf 'glint-trace [cgi-services] %s: pid=%s ppid=%s services=%s len=%s md5=%s state=%s mode=%s first=%s\n' \
        "$_step" "$$" "$PPID" "$_count" "$_len" "${_md5:-0}" "${_state:-}" \
        "${_mode:-}" "${_first:-}" >&2
}

_cgi_trace_entry() {
    _label=$1
    glint_trace_enabled || return 0
    printf 'glint-trace [cgi] ENTRY label=%s pid=%s ppid=%s GLINT_ROOT=%s GLINT_CACHE=%s GLINT_DATA=%s GLINT_CONFIG=%s\n' \
        "$_label" "$$" "$PPID" "${GLINT_ROOT:-}" "${GLINT_CACHE:-}" \
        "${GLINT_DATA:-}" "${GLINT_CONFIG:-}" >&2
}

glint_cgi_run() {
    _label=$1
    shift
    _tmp="${TMPDIR:-/tmp}/glint-cgi-$$.out"
    _err="${TMPDIR:-/tmp}/glint-cgi-$$.err"

    if [ "$#" -eq 0 ] 2>/dev/null; then
        cgi_log_error "${_label}: no CGI handler function"
        cgi_error_response
        return 0
    fi

    glint_trace_enabled && _cgi_trace_entry "$_label"

  # shellcheck disable=SC2068
    ( "$@" ) > "$_tmp" 2> "$_err"
    _rc=$?
    if glint_trace_enabled && [ -s "$_err" ] 2>/dev/null; then
        while IFS= read -r _trace_line; do
            [ -n "$_trace_line" ] || continue
            printf '%s\n' "$_trace_line" >&2
        done < "$_err"
    fi
    if [ "$_rc" -eq 0 ] 2>/dev/null; then
        cat "$_tmp" 2>/dev/null
        rm -f "$_tmp" "$_err" 2>/dev/null
        return 0
    fi

    _detail=$(sed -n '1p' "$_err" 2>/dev/null)
    if [ -n "$_detail" ]; then
        cgi_log_error "${_label} failed: ${_detail}"
    else
        cgi_log_error "${_label} failed with exit status ${_rc}"
    fi
    rm -f "$_tmp" "$_err" 2>/dev/null
    cgi_error_response
    return 0
}
