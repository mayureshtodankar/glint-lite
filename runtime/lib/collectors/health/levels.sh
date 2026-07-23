# Health level vocabulary (P3) — maps runtime state to display levels

health_level_rank() {
    case "$1" in
        critical) printf '6' ;;
        warning|offline) printf '5' ;;
        permission_denied) printf '4' ;;
        unavailable|unknown) printf '3' ;;
        unsupported) printf '2' ;;
        ok|healthy) printf '1' ;;
        *) printf '0' ;;
    esac
}

health_worst_level() {
    _worst=0
    _result=ok
    for _level in "$@"; do
        [ -n "$_level" ] || continue
        _rank=$(health_level_rank "$_level")
        if [ "$_rank" -gt "$_worst" ] 2>/dev/null; then
            _worst=$_rank
            _result=$_level
        fi
    done
    printf '%s' "$_result"
}

health_level_from_state_status() {
    case "$1" in
        SUCCESS) printf 'ok' ;;
        WARNING) printf 'warning' ;;
        CRITICAL) printf 'critical' ;;
        PERMISSION_DENIED) printf 'permission_denied' ;;
        UNSUPPORTED) printf 'unsupported' ;;
        UNAVAILABLE|BACKEND_FAILED|NOT_IMPLEMENTED|CONFIG_ERROR) printf 'unavailable' ;;
        *) printf 'unavailable' ;;
    esac
}

health_level_from_state() {
    _domain=$1
    _status=$(glint_state_get "$_domain" STATUS 2>/dev/null) || _status=""
    if [ -z "$_status" ] || [ "$_status" = NOT_IMPLEMENTED ] 2>/dev/null; then
        printf 'unavailable'
        return 0
    fi
    health_level_from_state_status "$_status"
}

health_detail_from_state() {
    _domain=$1
    _status=$(glint_state_get "$_domain" STATUS 2>/dev/null) || _status=""
    _reason=$(glint_state_get "$_domain" REASON 2>/dev/null) || _reason=""
    _message=$(glint_state_get "$_domain" MESSAGE 2>/dev/null) || _message=""

    case "$_status" in
        PERMISSION_DENIED)
            if [ -n "$_message" ]; then
                printf '%s' "$_message"
            elif [ -n "$_reason" ]; then
                printf '%s' "$_reason"
            else
                printf 'Access denied'
            fi
            ;;
        UNSUPPORTED)
            if [ -n "$_message" ]; then
                printf '%s' "$_message"
            elif [ -n "$_reason" ]; then
                printf '%s' "$_reason"
            else
                printf 'Not supported'
            fi
            ;;
        UNAVAILABLE|BACKEND_FAILED)
            if [ -n "$_message" ]; then
                printf '%s' "$_message"
            elif [ "$_reason" = empty_discovery ]; then
                printf 'No data'
            else
                printf 'Unavailable'
            fi
            ;;
        *)
            if [ -n "$_message" ]; then
                printf '%s' "$_message"
            else
                printf ''
            fi
            ;;
    esac
}

health_display_label() {
    case "$1" in
        ok|healthy) printf 'Healthy' ;;
        warning) printf 'Warning' ;;
        critical) printf 'Critical' ;;
        offline) printf 'Offline' ;;
        permission_denied) printf 'Permission Denied' ;;
        unsupported) printf 'Unsupported' ;;
        unavailable) printf 'N/A' ;;
        *) printf 'Unknown' ;;
    esac
}

health_subtitle() {
    _overall=$1
    _detail=${2:-}
    case "$_overall" in
        ok|healthy) printf 'Everything operating normally' ;;
        warning) printf 'Some metrics need attention' ;;
        critical) printf 'Immediate attention required' ;;
        offline) printf 'Network connectivity issue detected' ;;
        permission_denied)
            if [ -n "$_detail" ]; then
                printf '%s' "$_detail"
            else
                printf 'Access blocked by permissions or security policy'
            fi
            ;;
        unsupported) printf 'Platform lacks required monitoring backend' ;;
        unavailable) printf 'Some metrics could not be collected' ;;
        *) printf 'Collecting system metrics' ;;
    esac
}

health_level_css() {
    case "$1" in
        ok|healthy) printf 'ok' ;;
        warning|offline|permission_denied|unsupported) printf 'warning' ;;
        critical) printf 'critical' ;;
        unavailable|unknown) printf 'unknown' ;;
        *) printf 'unknown' ;;
    esac
}

health_api_level() {
    case "$1" in
        ok|healthy) printf 'ok' ;;
        *) printf '%s' "$1" ;;
    esac
}
