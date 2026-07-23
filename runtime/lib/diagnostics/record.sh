# Diagnostics record store (P2)

GLINT_DIAG_DOMAINS='SYSTEM CPU MEMORY STORAGE NETWORK SERVICES LOGS'

_diagnostics_assign() {
    _domain=$1
    _field=$2
    _value=$3
    case "${_domain}_${_field}" in
        SYSTEM_STATUS) GLINT_DIAG_SYSTEM_STATUS=$_value ;;
        SYSTEM_REASON) GLINT_DIAG_SYSTEM_REASON=$_value ;;
        SYSTEM_MESSAGE) GLINT_DIAG_SYSTEM_MESSAGE=$_value ;;
        SYSTEM_BACKEND) GLINT_DIAG_SYSTEM_BACKEND=$_value ;;
        SYSTEM_CAPABILITY) GLINT_DIAG_SYSTEM_CAPABILITY=$_value ;;
        SYSTEM_PERMISSION) GLINT_DIAG_SYSTEM_PERMISSION=$_value ;;
        SYSTEM_FALLBACK) GLINT_DIAG_SYSTEM_FALLBACK=$_value ;;
        SYSTEM_FALLBACK_OK) GLINT_DIAG_SYSTEM_FALLBACK_OK=$_value ;;
        SYSTEM_RESULT_COUNT) GLINT_DIAG_SYSTEM_RESULT_COUNT=$_value ;;
        CPU_STATUS) GLINT_DIAG_CPU_STATUS=$_value ;;
        CPU_REASON) GLINT_DIAG_CPU_REASON=$_value ;;
        CPU_MESSAGE) GLINT_DIAG_CPU_MESSAGE=$_value ;;
        CPU_BACKEND) GLINT_DIAG_CPU_BACKEND=$_value ;;
        CPU_CAPABILITY) GLINT_DIAG_CPU_CAPABILITY=$_value ;;
        CPU_PERMISSION) GLINT_DIAG_CPU_PERMISSION=$_value ;;
        CPU_FALLBACK) GLINT_DIAG_CPU_FALLBACK=$_value ;;
        CPU_FALLBACK_OK) GLINT_DIAG_CPU_FALLBACK_OK=$_value ;;
        CPU_RESULT_COUNT) GLINT_DIAG_CPU_RESULT_COUNT=$_value ;;
        MEMORY_STATUS) GLINT_DIAG_MEMORY_STATUS=$_value ;;
        MEMORY_REASON) GLINT_DIAG_MEMORY_REASON=$_value ;;
        MEMORY_MESSAGE) GLINT_DIAG_MEMORY_MESSAGE=$_value ;;
        MEMORY_BACKEND) GLINT_DIAG_MEMORY_BACKEND=$_value ;;
        MEMORY_CAPABILITY) GLINT_DIAG_MEMORY_CAPABILITY=$_value ;;
        MEMORY_PERMISSION) GLINT_DIAG_MEMORY_PERMISSION=$_value ;;
        MEMORY_FALLBACK) GLINT_DIAG_MEMORY_FALLBACK=$_value ;;
        MEMORY_FALLBACK_OK) GLINT_DIAG_MEMORY_FALLBACK_OK=$_value ;;
        MEMORY_RESULT_COUNT) GLINT_DIAG_MEMORY_RESULT_COUNT=$_value ;;
        STORAGE_STATUS) GLINT_DIAG_STORAGE_STATUS=$_value ;;
        STORAGE_REASON) GLINT_DIAG_STORAGE_REASON=$_value ;;
        STORAGE_MESSAGE) GLINT_DIAG_STORAGE_MESSAGE=$_value ;;
        STORAGE_BACKEND) GLINT_DIAG_STORAGE_BACKEND=$_value ;;
        STORAGE_CAPABILITY) GLINT_DIAG_STORAGE_CAPABILITY=$_value ;;
        STORAGE_PERMISSION) GLINT_DIAG_STORAGE_PERMISSION=$_value ;;
        STORAGE_FALLBACK) GLINT_DIAG_STORAGE_FALLBACK=$_value ;;
        STORAGE_FALLBACK_OK) GLINT_DIAG_STORAGE_FALLBACK_OK=$_value ;;
        STORAGE_RESULT_COUNT) GLINT_DIAG_STORAGE_RESULT_COUNT=$_value ;;
        NETWORK_STATUS) GLINT_DIAG_NETWORK_STATUS=$_value ;;
        NETWORK_REASON) GLINT_DIAG_NETWORK_REASON=$_value ;;
        NETWORK_MESSAGE) GLINT_DIAG_NETWORK_MESSAGE=$_value ;;
        NETWORK_BACKEND) GLINT_DIAG_NETWORK_BACKEND=$_value ;;
        NETWORK_CAPABILITY) GLINT_DIAG_NETWORK_CAPABILITY=$_value ;;
        NETWORK_PERMISSION) GLINT_DIAG_NETWORK_PERMISSION=$_value ;;
        NETWORK_FALLBACK) GLINT_DIAG_NETWORK_FALLBACK=$_value ;;
        NETWORK_FALLBACK_OK) GLINT_DIAG_NETWORK_FALLBACK_OK=$_value ;;
        NETWORK_RESULT_COUNT) GLINT_DIAG_NETWORK_RESULT_COUNT=$_value ;;
        SERVICES_STATUS) GLINT_DIAG_SERVICES_STATUS=$_value ;;
        SERVICES_REASON) GLINT_DIAG_SERVICES_REASON=$_value ;;
        SERVICES_MESSAGE) GLINT_DIAG_SERVICES_MESSAGE=$_value ;;
        SERVICES_BACKEND) GLINT_DIAG_SERVICES_BACKEND=$_value ;;
        SERVICES_CAPABILITY) GLINT_DIAG_SERVICES_CAPABILITY=$_value ;;
        SERVICES_PERMISSION) GLINT_DIAG_SERVICES_PERMISSION=$_value ;;
        SERVICES_FALLBACK) GLINT_DIAG_SERVICES_FALLBACK=$_value ;;
        SERVICES_FALLBACK_OK) GLINT_DIAG_SERVICES_FALLBACK_OK=$_value ;;
        SERVICES_RESULT_COUNT) GLINT_DIAG_SERVICES_RESULT_COUNT=$_value ;;
        LOGS_STATUS) GLINT_DIAG_LOGS_STATUS=$_value ;;
        LOGS_REASON) GLINT_DIAG_LOGS_REASON=$_value ;;
        LOGS_MESSAGE) GLINT_DIAG_LOGS_MESSAGE=$_value ;;
        LOGS_BACKEND) GLINT_DIAG_LOGS_BACKEND=$_value ;;
        LOGS_CAPABILITY) GLINT_DIAG_LOGS_CAPABILITY=$_value ;;
        LOGS_PERMISSION) GLINT_DIAG_LOGS_PERMISSION=$_value ;;
        LOGS_FALLBACK) GLINT_DIAG_LOGS_FALLBACK=$_value ;;
        LOGS_FALLBACK_OK) GLINT_DIAG_LOGS_FALLBACK_OK=$_value ;;
        LOGS_RESULT_COUNT) GLINT_DIAG_LOGS_RESULT_COUNT=$_value ;;
        *) return 1 ;;
    esac
    return 0
}

_diagnostics_read() {
    _domain=$1
    _field=$2
    case "${_domain}_${_field}" in
        SYSTEM_STATUS) printf '%s' "${GLINT_DIAG_SYSTEM_STATUS:-}" ;;
        SYSTEM_REASON) printf '%s' "${GLINT_DIAG_SYSTEM_REASON:-}" ;;
        SYSTEM_MESSAGE) printf '%s' "${GLINT_DIAG_SYSTEM_MESSAGE:-}" ;;
        SYSTEM_BACKEND) printf '%s' "${GLINT_DIAG_SYSTEM_BACKEND:-}" ;;
        SYSTEM_CAPABILITY) printf '%s' "${GLINT_DIAG_SYSTEM_CAPABILITY:-}" ;;
        SYSTEM_PERMISSION) printf '%s' "${GLINT_DIAG_SYSTEM_PERMISSION:-}" ;;
        SYSTEM_FALLBACK) printf '%s' "${GLINT_DIAG_SYSTEM_FALLBACK:-}" ;;
        SYSTEM_FALLBACK_OK) printf '%s' "${GLINT_DIAG_SYSTEM_FALLBACK_OK:-}" ;;
        SYSTEM_RESULT_COUNT) printf '%s' "${GLINT_DIAG_SYSTEM_RESULT_COUNT:-0}" ;;
        CPU_STATUS) printf '%s' "${GLINT_DIAG_CPU_STATUS:-}" ;;
        CPU_REASON) printf '%s' "${GLINT_DIAG_CPU_REASON:-}" ;;
        CPU_MESSAGE) printf '%s' "${GLINT_DIAG_CPU_MESSAGE:-}" ;;
        CPU_BACKEND) printf '%s' "${GLINT_DIAG_CPU_BACKEND:-}" ;;
        CPU_CAPABILITY) printf '%s' "${GLINT_DIAG_CPU_CAPABILITY:-}" ;;
        CPU_PERMISSION) printf '%s' "${GLINT_DIAG_CPU_PERMISSION:-}" ;;
        CPU_FALLBACK) printf '%s' "${GLINT_DIAG_CPU_FALLBACK:-}" ;;
        CPU_FALLBACK_OK) printf '%s' "${GLINT_DIAG_CPU_FALLBACK_OK:-}" ;;
        CPU_RESULT_COUNT) printf '%s' "${GLINT_DIAG_CPU_RESULT_COUNT:-0}" ;;
        MEMORY_STATUS) printf '%s' "${GLINT_DIAG_MEMORY_STATUS:-}" ;;
        MEMORY_REASON) printf '%s' "${GLINT_DIAG_MEMORY_REASON:-}" ;;
        MEMORY_MESSAGE) printf '%s' "${GLINT_DIAG_MEMORY_MESSAGE:-}" ;;
        MEMORY_BACKEND) printf '%s' "${GLINT_DIAG_MEMORY_BACKEND:-}" ;;
        MEMORY_CAPABILITY) printf '%s' "${GLINT_DIAG_MEMORY_CAPABILITY:-}" ;;
        MEMORY_PERMISSION) printf '%s' "${GLINT_DIAG_MEMORY_PERMISSION:-}" ;;
        MEMORY_FALLBACK) printf '%s' "${GLINT_DIAG_MEMORY_FALLBACK:-}" ;;
        MEMORY_FALLBACK_OK) printf '%s' "${GLINT_DIAG_MEMORY_FALLBACK_OK:-}" ;;
        MEMORY_RESULT_COUNT) printf '%s' "${GLINT_DIAG_MEMORY_RESULT_COUNT:-0}" ;;
        STORAGE_STATUS) printf '%s' "${GLINT_DIAG_STORAGE_STATUS:-}" ;;
        STORAGE_REASON) printf '%s' "${GLINT_DIAG_STORAGE_REASON:-}" ;;
        STORAGE_MESSAGE) printf '%s' "${GLINT_DIAG_STORAGE_MESSAGE:-}" ;;
        STORAGE_BACKEND) printf '%s' "${GLINT_DIAG_STORAGE_BACKEND:-}" ;;
        STORAGE_CAPABILITY) printf '%s' "${GLINT_DIAG_STORAGE_CAPABILITY:-}" ;;
        STORAGE_PERMISSION) printf '%s' "${GLINT_DIAG_STORAGE_PERMISSION:-}" ;;
        STORAGE_FALLBACK) printf '%s' "${GLINT_DIAG_STORAGE_FALLBACK:-}" ;;
        STORAGE_FALLBACK_OK) printf '%s' "${GLINT_DIAG_STORAGE_FALLBACK_OK:-}" ;;
        STORAGE_RESULT_COUNT) printf '%s' "${GLINT_DIAG_STORAGE_RESULT_COUNT:-0}" ;;
        NETWORK_STATUS) printf '%s' "${GLINT_DIAG_NETWORK_STATUS:-}" ;;
        NETWORK_REASON) printf '%s' "${GLINT_DIAG_NETWORK_REASON:-}" ;;
        NETWORK_MESSAGE) printf '%s' "${GLINT_DIAG_NETWORK_MESSAGE:-}" ;;
        NETWORK_BACKEND) printf '%s' "${GLINT_DIAG_NETWORK_BACKEND:-}" ;;
        NETWORK_CAPABILITY) printf '%s' "${GLINT_DIAG_NETWORK_CAPABILITY:-}" ;;
        NETWORK_PERMISSION) printf '%s' "${GLINT_DIAG_NETWORK_PERMISSION:-}" ;;
        NETWORK_FALLBACK) printf '%s' "${GLINT_DIAG_NETWORK_FALLBACK:-}" ;;
        NETWORK_FALLBACK_OK) printf '%s' "${GLINT_DIAG_NETWORK_FALLBACK_OK:-}" ;;
        NETWORK_RESULT_COUNT) printf '%s' "${GLINT_DIAG_NETWORK_RESULT_COUNT:-0}" ;;
        SERVICES_STATUS) printf '%s' "${GLINT_DIAG_SERVICES_STATUS:-}" ;;
        SERVICES_REASON) printf '%s' "${GLINT_DIAG_SERVICES_REASON:-}" ;;
        SERVICES_MESSAGE) printf '%s' "${GLINT_DIAG_SERVICES_MESSAGE:-}" ;;
        SERVICES_BACKEND) printf '%s' "${GLINT_DIAG_SERVICES_BACKEND:-}" ;;
        SERVICES_CAPABILITY) printf '%s' "${GLINT_DIAG_SERVICES_CAPABILITY:-}" ;;
        SERVICES_PERMISSION) printf '%s' "${GLINT_DIAG_SERVICES_PERMISSION:-}" ;;
        SERVICES_FALLBACK) printf '%s' "${GLINT_DIAG_SERVICES_FALLBACK:-}" ;;
        SERVICES_FALLBACK_OK) printf '%s' "${GLINT_DIAG_SERVICES_FALLBACK_OK:-}" ;;
        SERVICES_RESULT_COUNT) printf '%s' "${GLINT_DIAG_SERVICES_RESULT_COUNT:-0}" ;;
        LOGS_STATUS) printf '%s' "${GLINT_DIAG_LOGS_STATUS:-}" ;;
        LOGS_REASON) printf '%s' "${GLINT_DIAG_LOGS_REASON:-}" ;;
        LOGS_MESSAGE) printf '%s' "${GLINT_DIAG_LOGS_MESSAGE:-}" ;;
        LOGS_BACKEND) printf '%s' "${GLINT_DIAG_LOGS_BACKEND:-}" ;;
        LOGS_CAPABILITY) printf '%s' "${GLINT_DIAG_LOGS_CAPABILITY:-}" ;;
        LOGS_PERMISSION) printf '%s' "${GLINT_DIAG_LOGS_PERMISSION:-}" ;;
        LOGS_FALLBACK) printf '%s' "${GLINT_DIAG_LOGS_FALLBACK:-}" ;;
        LOGS_FALLBACK_OK) printf '%s' "${GLINT_DIAG_LOGS_FALLBACK_OK:-}" ;;
        LOGS_RESULT_COUNT) printf '%s' "${GLINT_DIAG_LOGS_RESULT_COUNT:-0}" ;;
        *) return 1 ;;
    esac
}

diagnostics_record_reset() {
    _domain=$1
    _diagnostics_assign "$_domain" STATUS NOT_IMPLEMENTED
    _diagnostics_assign "$_domain" REASON not_probed
    _diagnostics_assign "$_domain" MESSAGE ""
    _diagnostics_assign "$_domain" BACKEND none
    _diagnostics_assign "$_domain" CAPABILITY ""
    _diagnostics_assign "$_domain" PERMISSION n/a
    _diagnostics_assign "$_domain" FALLBACK none
    _diagnostics_assign "$_domain" FALLBACK_OK n/a
    _diagnostics_assign "$_domain" RESULT_COUNT 0
}

diagnostics_record_set() {
    _diagnostics_assign "$1" "$2" "$3"
}

diagnostics_record_get() {
    _diagnostics_read "$1" "$2"
}

diagnostics_record() {
    _domain=$1
    _status=$2
    _reason=$3
    _message=$4
    _backend=$5
    _capability=$6
    _permission=$7
    _fallback=$8
    _fallback_ok=$9
    _count=${10:-0}

    diagnostics_record_set "$_domain" STATUS "$_status"
    diagnostics_record_set "$_domain" REASON "$_reason"
    diagnostics_record_set "$_domain" MESSAGE "$_message"
    diagnostics_record_set "$_domain" BACKEND "$_backend"
    diagnostics_record_set "$_domain" CAPABILITY "$_capability"
    diagnostics_record_set "$_domain" PERMISSION "$_permission"
    diagnostics_record_set "$_domain" FALLBACK "$_fallback"
    diagnostics_record_set "$_domain" FALLBACK_OK "$_fallback_ok"
    diagnostics_record_set "$_domain" RESULT_COUNT "$_count"

    if type glint_state_set >/dev/null 2>&1; then
        glint_state_set "$_domain" STATUS "$_status"
        glint_state_set "$_domain" REASON "$_reason"
        glint_state_set "$_domain" MESSAGE "$_message"
        glint_state_set "$_domain" BACKEND "$_backend"
    fi

    if type glint_log_info >/dev/null 2>&1 && [ "$_count" -eq 0 ] 2>/dev/null \
        && [ "$_status" != SUCCESS ] 2>/dev/null; then
        glint_log_info diagnostics "$_domain" "$_backend" "$_capability" \
            "$_status" "$_reason" 0 "$_message"
    fi
}

diagnostics_reset_all() {
    for _domain in $GLINT_DIAG_DOMAINS; do
        diagnostics_record_reset "$_domain"
    done
}
