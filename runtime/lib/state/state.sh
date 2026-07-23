# Runtime state engine — GLINT_STATE_<DOMAIN>_* (P1.5)

GLINT_STATE_DOMAINS='SYSTEM CPU MEMORY STORAGE NETWORK SERVICES LOGS SECURITY'

_glint_state_assign() {
    _domain=$1
    _field=$2
    _value=$3
    case "${_domain}_${_field}" in
        SYSTEM_STATUS) GLINT_STATE_SYSTEM_STATUS=$_value ;;
        SYSTEM_REASON) GLINT_STATE_SYSTEM_REASON=$_value ;;
        SYSTEM_MESSAGE) GLINT_STATE_SYSTEM_MESSAGE=$_value ;;
        SYSTEM_BACKEND) GLINT_STATE_SYSTEM_BACKEND=$_value ;;
        SYSTEM_UPDATED) GLINT_STATE_SYSTEM_UPDATED=$_value ;;
        SYSTEM_CACHE) GLINT_STATE_SYSTEM_CACHE=$_value ;;
        SYSTEM_DURATION_MS) GLINT_STATE_SYSTEM_DURATION_MS=$_value ;;
        SYSTEM_DATA) GLINT_STATE_SYSTEM_DATA=$_value ;;
        SYSTEM_COLLECTOR_VERSION) GLINT_STATE_SYSTEM_COLLECTOR_VERSION=$_value ;;
        CPU_STATUS) GLINT_STATE_CPU_STATUS=$_value ;;
        CPU_REASON) GLINT_STATE_CPU_REASON=$_value ;;
        CPU_MESSAGE) GLINT_STATE_CPU_MESSAGE=$_value ;;
        CPU_BACKEND) GLINT_STATE_CPU_BACKEND=$_value ;;
        CPU_UPDATED) GLINT_STATE_CPU_UPDATED=$_value ;;
        CPU_CACHE) GLINT_STATE_CPU_CACHE=$_value ;;
        CPU_DURATION_MS) GLINT_STATE_CPU_DURATION_MS=$_value ;;
        CPU_DATA) GLINT_STATE_CPU_DATA=$_value ;;
        CPU_COLLECTOR_VERSION) GLINT_STATE_CPU_COLLECTOR_VERSION=$_value ;;
        MEMORY_STATUS) GLINT_STATE_MEMORY_STATUS=$_value ;;
        MEMORY_REASON) GLINT_STATE_MEMORY_REASON=$_value ;;
        MEMORY_MESSAGE) GLINT_STATE_MEMORY_MESSAGE=$_value ;;
        MEMORY_BACKEND) GLINT_STATE_MEMORY_BACKEND=$_value ;;
        MEMORY_UPDATED) GLINT_STATE_MEMORY_UPDATED=$_value ;;
        MEMORY_CACHE) GLINT_STATE_MEMORY_CACHE=$_value ;;
        MEMORY_DURATION_MS) GLINT_STATE_MEMORY_DURATION_MS=$_value ;;
        MEMORY_DATA) GLINT_STATE_MEMORY_DATA=$_value ;;
        MEMORY_COLLECTOR_VERSION) GLINT_STATE_MEMORY_COLLECTOR_VERSION=$_value ;;
        STORAGE_STATUS) GLINT_STATE_STORAGE_STATUS=$_value ;;
        STORAGE_REASON) GLINT_STATE_STORAGE_REASON=$_value ;;
        STORAGE_MESSAGE) GLINT_STATE_STORAGE_MESSAGE=$_value ;;
        STORAGE_BACKEND) GLINT_STATE_STORAGE_BACKEND=$_value ;;
        STORAGE_UPDATED) GLINT_STATE_STORAGE_UPDATED=$_value ;;
        STORAGE_CACHE) GLINT_STATE_STORAGE_CACHE=$_value ;;
        STORAGE_DURATION_MS) GLINT_STATE_STORAGE_DURATION_MS=$_value ;;
        STORAGE_DATA) GLINT_STATE_STORAGE_DATA=$_value ;;
        STORAGE_COLLECTOR_VERSION) GLINT_STATE_STORAGE_COLLECTOR_VERSION=$_value ;;
        NETWORK_STATUS) GLINT_STATE_NETWORK_STATUS=$_value ;;
        NETWORK_REASON) GLINT_STATE_NETWORK_REASON=$_value ;;
        NETWORK_MESSAGE) GLINT_STATE_NETWORK_MESSAGE=$_value ;;
        NETWORK_BACKEND) GLINT_STATE_NETWORK_BACKEND=$_value ;;
        NETWORK_UPDATED) GLINT_STATE_NETWORK_UPDATED=$_value ;;
        NETWORK_CACHE) GLINT_STATE_NETWORK_CACHE=$_value ;;
        NETWORK_DURATION_MS) GLINT_STATE_NETWORK_DURATION_MS=$_value ;;
        NETWORK_DATA) GLINT_STATE_NETWORK_DATA=$_value ;;
        NETWORK_COLLECTOR_VERSION) GLINT_STATE_NETWORK_COLLECTOR_VERSION=$_value ;;
        SERVICES_STATUS) GLINT_STATE_SERVICES_STATUS=$_value ;;
        SERVICES_REASON) GLINT_STATE_SERVICES_REASON=$_value ;;
        SERVICES_MESSAGE) GLINT_STATE_SERVICES_MESSAGE=$_value ;;
        SERVICES_BACKEND) GLINT_STATE_SERVICES_BACKEND=$_value ;;
        SERVICES_UPDATED) GLINT_STATE_SERVICES_UPDATED=$_value ;;
        SERVICES_CACHE) GLINT_STATE_SERVICES_CACHE=$_value ;;
        SERVICES_DURATION_MS) GLINT_STATE_SERVICES_DURATION_MS=$_value ;;
        SERVICES_DATA) GLINT_STATE_SERVICES_DATA=$_value ;;
        SERVICES_COLLECTOR_VERSION) GLINT_STATE_SERVICES_COLLECTOR_VERSION=$_value ;;
        LOGS_STATUS) GLINT_STATE_LOGS_STATUS=$_value ;;
        LOGS_REASON) GLINT_STATE_LOGS_REASON=$_value ;;
        LOGS_MESSAGE) GLINT_STATE_LOGS_MESSAGE=$_value ;;
        LOGS_BACKEND) GLINT_STATE_LOGS_BACKEND=$_value ;;
        LOGS_UPDATED) GLINT_STATE_LOGS_UPDATED=$_value ;;
        LOGS_CACHE) GLINT_STATE_LOGS_CACHE=$_value ;;
        LOGS_DURATION_MS) GLINT_STATE_LOGS_DURATION_MS=$_value ;;
        LOGS_DATA) GLINT_STATE_LOGS_DATA=$_value ;;
        LOGS_COLLECTOR_VERSION) GLINT_STATE_LOGS_COLLECTOR_VERSION=$_value ;;
        SECURITY_STATUS) GLINT_STATE_SECURITY_STATUS=$_value ;;
        SECURITY_REASON) GLINT_STATE_SECURITY_REASON=$_value ;;
        SECURITY_MESSAGE) GLINT_STATE_SECURITY_MESSAGE=$_value ;;
        SECURITY_BACKEND) GLINT_STATE_SECURITY_BACKEND=$_value ;;
        SECURITY_UPDATED) GLINT_STATE_SECURITY_UPDATED=$_value ;;
        SECURITY_CACHE) GLINT_STATE_SECURITY_CACHE=$_value ;;
        SECURITY_DURATION_MS) GLINT_STATE_SECURITY_DURATION_MS=$_value ;;
        SECURITY_DATA) GLINT_STATE_SECURITY_DATA=$_value ;;
        SECURITY_COLLECTOR_VERSION) GLINT_STATE_SECURITY_COLLECTOR_VERSION=$_value ;;
        SECURITY_NAME) GLINT_STATE_SECURITY_NAME=$_value ;;
        SECURITY_DETAILS) GLINT_STATE_SECURITY_DETAILS=$_value ;;
        *) return 1 ;;
    esac
    return 0
}

_glint_state_read() {
    _domain=$1
    _field=$2
    case "${_domain}_${_field}" in
        SYSTEM_STATUS) printf '%s' "${GLINT_STATE_SYSTEM_STATUS:-}" ;;
        SYSTEM_REASON) printf '%s' "${GLINT_STATE_SYSTEM_REASON:-}" ;;
        SYSTEM_MESSAGE) printf '%s' "${GLINT_STATE_SYSTEM_MESSAGE:-}" ;;
        SYSTEM_BACKEND) printf '%s' "${GLINT_STATE_SYSTEM_BACKEND:-}" ;;
        SYSTEM_UPDATED) printf '%s' "${GLINT_STATE_SYSTEM_UPDATED:-}" ;;
        SYSTEM_CACHE) printf '%s' "${GLINT_STATE_SYSTEM_CACHE:-}" ;;
        SYSTEM_DURATION_MS) printf '%s' "${GLINT_STATE_SYSTEM_DURATION_MS:-}" ;;
        SYSTEM_DATA) printf '%s' "${GLINT_STATE_SYSTEM_DATA:-}" ;;
        SYSTEM_COLLECTOR_VERSION) printf '%s' "${GLINT_STATE_SYSTEM_COLLECTOR_VERSION:-}" ;;
        CPU_STATUS) printf '%s' "${GLINT_STATE_CPU_STATUS:-}" ;;
        CPU_REASON) printf '%s' "${GLINT_STATE_CPU_REASON:-}" ;;
        CPU_MESSAGE) printf '%s' "${GLINT_STATE_CPU_MESSAGE:-}" ;;
        CPU_BACKEND) printf '%s' "${GLINT_STATE_CPU_BACKEND:-}" ;;
        CPU_UPDATED) printf '%s' "${GLINT_STATE_CPU_UPDATED:-}" ;;
        CPU_CACHE) printf '%s' "${GLINT_STATE_CPU_CACHE:-}" ;;
        CPU_DURATION_MS) printf '%s' "${GLINT_STATE_CPU_DURATION_MS:-}" ;;
        CPU_DATA) printf '%s' "${GLINT_STATE_CPU_DATA:-}" ;;
        CPU_COLLECTOR_VERSION) printf '%s' "${GLINT_STATE_CPU_COLLECTOR_VERSION:-}" ;;
        MEMORY_STATUS) printf '%s' "${GLINT_STATE_MEMORY_STATUS:-}" ;;
        MEMORY_REASON) printf '%s' "${GLINT_STATE_MEMORY_REASON:-}" ;;
        MEMORY_MESSAGE) printf '%s' "${GLINT_STATE_MEMORY_MESSAGE:-}" ;;
        MEMORY_BACKEND) printf '%s' "${GLINT_STATE_MEMORY_BACKEND:-}" ;;
        MEMORY_UPDATED) printf '%s' "${GLINT_STATE_MEMORY_UPDATED:-}" ;;
        MEMORY_CACHE) printf '%s' "${GLINT_STATE_MEMORY_CACHE:-}" ;;
        MEMORY_DURATION_MS) printf '%s' "${GLINT_STATE_MEMORY_DURATION_MS:-}" ;;
        MEMORY_DATA) printf '%s' "${GLINT_STATE_MEMORY_DATA:-}" ;;
        MEMORY_COLLECTOR_VERSION) printf '%s' "${GLINT_STATE_MEMORY_COLLECTOR_VERSION:-}" ;;
        STORAGE_STATUS) printf '%s' "${GLINT_STATE_STORAGE_STATUS:-}" ;;
        STORAGE_REASON) printf '%s' "${GLINT_STATE_STORAGE_REASON:-}" ;;
        STORAGE_MESSAGE) printf '%s' "${GLINT_STATE_STORAGE_MESSAGE:-}" ;;
        STORAGE_BACKEND) printf '%s' "${GLINT_STATE_STORAGE_BACKEND:-}" ;;
        STORAGE_UPDATED) printf '%s' "${GLINT_STATE_STORAGE_UPDATED:-}" ;;
        STORAGE_CACHE) printf '%s' "${GLINT_STATE_STORAGE_CACHE:-}" ;;
        STORAGE_DURATION_MS) printf '%s' "${GLINT_STATE_STORAGE_DURATION_MS:-}" ;;
        STORAGE_DATA) printf '%s' "${GLINT_STATE_STORAGE_DATA:-}" ;;
        STORAGE_COLLECTOR_VERSION) printf '%s' "${GLINT_STATE_STORAGE_COLLECTOR_VERSION:-}" ;;
        NETWORK_STATUS) printf '%s' "${GLINT_STATE_NETWORK_STATUS:-}" ;;
        NETWORK_REASON) printf '%s' "${GLINT_STATE_NETWORK_REASON:-}" ;;
        NETWORK_MESSAGE) printf '%s' "${GLINT_STATE_NETWORK_MESSAGE:-}" ;;
        NETWORK_BACKEND) printf '%s' "${GLINT_STATE_NETWORK_BACKEND:-}" ;;
        NETWORK_UPDATED) printf '%s' "${GLINT_STATE_NETWORK_UPDATED:-}" ;;
        NETWORK_CACHE) printf '%s' "${GLINT_STATE_NETWORK_CACHE:-}" ;;
        NETWORK_DURATION_MS) printf '%s' "${GLINT_STATE_NETWORK_DURATION_MS:-}" ;;
        NETWORK_DATA) printf '%s' "${GLINT_STATE_NETWORK_DATA:-}" ;;
        NETWORK_COLLECTOR_VERSION) printf '%s' "${GLINT_STATE_NETWORK_COLLECTOR_VERSION:-}" ;;
        SERVICES_STATUS) printf '%s' "${GLINT_STATE_SERVICES_STATUS:-}" ;;
        SERVICES_REASON) printf '%s' "${GLINT_STATE_SERVICES_REASON:-}" ;;
        SERVICES_MESSAGE) printf '%s' "${GLINT_STATE_SERVICES_MESSAGE:-}" ;;
        SERVICES_BACKEND) printf '%s' "${GLINT_STATE_SERVICES_BACKEND:-}" ;;
        SERVICES_UPDATED) printf '%s' "${GLINT_STATE_SERVICES_UPDATED:-}" ;;
        SERVICES_CACHE) printf '%s' "${GLINT_STATE_SERVICES_CACHE:-}" ;;
        SERVICES_DURATION_MS) printf '%s' "${GLINT_STATE_SERVICES_DURATION_MS:-}" ;;
        SERVICES_DATA) printf '%s' "${GLINT_STATE_SERVICES_DATA:-}" ;;
        SERVICES_COLLECTOR_VERSION) printf '%s' "${GLINT_STATE_SERVICES_COLLECTOR_VERSION:-}" ;;
        LOGS_STATUS) printf '%s' "${GLINT_STATE_LOGS_STATUS:-}" ;;
        LOGS_REASON) printf '%s' "${GLINT_STATE_LOGS_REASON:-}" ;;
        LOGS_MESSAGE) printf '%s' "${GLINT_STATE_LOGS_MESSAGE:-}" ;;
        LOGS_BACKEND) printf '%s' "${GLINT_STATE_LOGS_BACKEND:-}" ;;
        LOGS_UPDATED) printf '%s' "${GLINT_STATE_LOGS_UPDATED:-}" ;;
        LOGS_CACHE) printf '%s' "${GLINT_STATE_LOGS_CACHE:-}" ;;
        LOGS_DURATION_MS) printf '%s' "${GLINT_STATE_LOGS_DURATION_MS:-}" ;;
        LOGS_DATA) printf '%s' "${GLINT_STATE_LOGS_DATA:-}" ;;
        LOGS_COLLECTOR_VERSION) printf '%s' "${GLINT_STATE_LOGS_COLLECTOR_VERSION:-}" ;;
        SECURITY_STATUS) printf '%s' "${GLINT_STATE_SECURITY_STATUS:-}" ;;
        SECURITY_REASON) printf '%s' "${GLINT_STATE_SECURITY_REASON:-}" ;;
        SECURITY_MESSAGE) printf '%s' "${GLINT_STATE_SECURITY_MESSAGE:-}" ;;
        SECURITY_BACKEND) printf '%s' "${GLINT_STATE_SECURITY_BACKEND:-}" ;;
        SECURITY_UPDATED) printf '%s' "${GLINT_STATE_SECURITY_UPDATED:-}" ;;
        SECURITY_CACHE) printf '%s' "${GLINT_STATE_SECURITY_CACHE:-}" ;;
        SECURITY_DURATION_MS) printf '%s' "${GLINT_STATE_SECURITY_DURATION_MS:-}" ;;
        SECURITY_DATA) printf '%s' "${GLINT_STATE_SECURITY_DATA:-}" ;;
        SECURITY_COLLECTOR_VERSION) printf '%s' "${GLINT_STATE_SECURITY_COLLECTOR_VERSION:-}" ;;
        SECURITY_NAME) printf '%s' "${GLINT_STATE_SECURITY_NAME:-}" ;;
        SECURITY_DETAILS) printf '%s' "${GLINT_STATE_SECURITY_DETAILS:-}" ;;
        *) return 1 ;;
    esac
}

glint_state_domain_reset() {
    _domain=$1
    _now=$(date +%s 2>/dev/null || printf '0')
    _ver=${COLLECTOR_VERSION:-1}

    _glint_state_assign "$_domain" STATUS NOT_IMPLEMENTED
    _glint_state_assign "$_domain" REASON not_collected
    _glint_state_assign "$_domain" MESSAGE ""
    _glint_state_assign "$_domain" BACKEND none
    _glint_state_assign "$_domain" UPDATED "$_now"
    _glint_state_assign "$_domain" CACHE none
    _glint_state_assign "$_domain" DURATION_MS 0
    _glint_state_assign "$_domain" DATA ""
    _glint_state_assign "$_domain" COLLECTOR_VERSION "$_ver"
    if [ "$_domain" = "SECURITY" ]; then
        _glint_state_assign SECURITY NAME ""
        _glint_state_assign SECURITY DETAILS ""
        _glint_state_assign SECURITY STATUS unknown
        _glint_state_assign SECURITY REASON not_probed
    fi
}

glint_state_init() {
    if [ -n "${GLINT_STATE_READY:-}" ]; then
        return 0
    fi
    for _domain in $GLINT_STATE_DOMAINS; do
        glint_state_domain_reset "$_domain"
    done
    GLINT_STATE_READY=1
    return 0
}

glint_state_reset() {
    GLINT_STATE_READY=
    glint_state_init
}

glint_state_set() {
    _glint_state_assign "$1" "$2" "$3"
}

glint_state_get() {
    _glint_state_read "$1" "$2"
}

glint_state_touch() {
    _domain=$1
    _now=$(date +%s 2>/dev/null || printf '0')
    glint_state_set "$_domain" UPDATED "$_now"
}
