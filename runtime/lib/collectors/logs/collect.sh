# Logging and activity for Glint Lite

log_message() {
    _level=$1
    _msg=$2
    _log="${GLINT_DATA}/glint.log"
    _ts=$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || printf 'unknown')
    printf '[%s] %s: %s\n' "$_ts" "$_level" "$_msg" >> "$_log" 2>/dev/null
}

log_info() {
    log_message "INFO" "$1"
}

log_warn() {
    log_message "WARN" "$1"
}

log_error() {
    log_message "ERROR" "$1"
}

log_action() {
    log_message "ACTION" "$1"
}

log_installer() {
    log_message "INSTALLER" "$1"
}

log_runtime() {
    log_message "RUNTIME" "$1"
}

log_activity() {
    log_message "$1" "$2"
}

record_system_boot() {
    _marker="${GLINT_CACHE}/boot_marker"
    _boot_id=""

    if [ -r /proc/sys/kernel/random/boot_id ]; then
        _boot_id=$(cat /proc/sys/kernel/random/boot_id 2>/dev/null)
    fi
    if [ -z "$_boot_id" ] && [ -r /proc/stat ]; then
        _boot_id=$(awk '/btime/ { print $2; exit }' /proc/stat 2>/dev/null)
    fi
    [ -n "$_boot_id" ] || return 0

    _prev=""
    if [ -r "$_marker" ]; then
        read -r _prev < "$_marker" || _prev=""
    fi

    if [ "$_boot_id" = "$_prev" ]; then
        return 0
    fi

    printf '%s' "$_boot_id" > "${_marker}.tmp" 2>/dev/null \
        && mv "${_marker}.tmp" "$_marker" 2>/dev/null

    if [ -n "$_prev" ]; then
        log_runtime "System boot detected"
    fi
}

_format_activity_category() {
    case "$1" in
        INFO) printf 'Info' ;;
        WARN) printf 'Warning' ;;
        ERROR) printf 'Error' ;;
        ACTION) printf 'User Action' ;;
        INSTALLER) printf 'Installer' ;;
        RUNTIME) printf 'Runtime' ;;
        BOOT) printf 'System boot' ;;
        REBOOT) printf 'Reboot' ;;
        SHUTDOWN) printf 'Shutdown' ;;
        INSTALL) printf 'Installer' ;;
        POWER) printf 'Power action' ;;
        CONFIG) printf 'Configuration' ;;
        AUTH) printf 'Authentication' ;;
        *) printf 'Event' ;;
    esac
}

get_recent_activity() {
    _log="${GLINT_DATA}/glint.log"
    _limit=${1:-10}

    if [ -n "${GLINT_ACTIVITY_ROWS:-}" ]; then
        printf '%s' "$GLINT_ACTIVITY_ROWS" | tail -n "$_limit"
        return
    fi

    if _cached=$(logs_cache_read_activity 2>/dev/null); then
        GLINT_ACTIVITY_ROWS=$_cached
        printf '%s' "$GLINT_ACTIVITY_ROWS" | tail -n "$_limit"
        return
    fi

    if [ ! -r "$_log" ]; then
        return
    fi

    GLINT_ACTIVITY_ROWS=$(tail -n 150 "$_log" 2>/dev/null \
        | sed -En 's/^\[([^]]+)\] (INFO|WARN|ERROR|ACTION|INSTALLER|RUNTIME|BOOT|REBOOT|SHUTDOWN|INSTALL|POWER|CONFIG|AUTH): (.*)/\2|\1|\3/p')
    logs_cache_write_activity "$GLINT_ACTIVITY_ROWS"
    printf '%s' "$GLINT_ACTIVITY_ROWS" | tail -n "$_limit"
}

collect_logs() {
    record_system_boot 2>/dev/null || true
    get_recent_activity 10 >/dev/null || true
    logs_validate "${GLINT_ACTIVITY_ROWS:-}"
}
