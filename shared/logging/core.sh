# Shared logging helpers (no terminal UI symbols or colors).

shared_timestamp() {
    date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || printf 'unknown'
}

shared_report_timestamp() {
    date '+%Y%m%d-%H%M%S' 2>/dev/null || printf 'unknown'
}

shared_log_write() {
    _level=$1
    _msg=$2
    # Use a dedicated name — callers often keep state in $_file (e.g. htpasswd path).
    _glint_log_target=${GLINT_LOG_FILE:-${INST_LOG_FILE:-/tmp/glint-shared.log}}
    printf '[%s] [%s] %s\n' "$(shared_timestamp)" "$_level" "$_msg" \
        >> "$_glint_log_target" 2>/dev/null || true
}

shared_log_info() { shared_log_write "INFO" "$1"; }
shared_log_pass() { shared_log_write "PASS" "$1"; }
shared_log_warn() { shared_log_write "WARN" "$1"; }
shared_log_fail() { shared_log_write "FAIL" "$1"; }

shared_sanitize_log_tail() {
    _glint_log_target=$1
    _lines=${2:-80}
    if [ ! -r "$_glint_log_target" ]; then
        printf '(log unavailable)\n'
        return
    fi
    tail -n "$_lines" "$_glint_log_target" 2>/dev/null \
        | sed -E \
            -e 's/(password|passwd|token|secret|apikey|api_key)[[:space:]]*[=:][[:space:]]*.*/\1=[REDACTED]/Ig' \
            -e 's/([0-9]{1,3}\.){3}[0-9]{1,3}/[IP-REDACTED]/g' \
            -e 's/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/[EMAIL-REDACTED]/g' \
        || true
}
