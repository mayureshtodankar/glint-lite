cache_valid() {
    _key=$1
    _ttl_override=${2:-}
    _file="${GLINT_CACHE}/${_key}"
    if [ ! -r "$_file" ]; then
        GLINT_CACHE_MISSES=$((GLINT_CACHE_MISSES + 1))
        return 1
    fi
    _now=$(date +%s 2>/dev/null || printf '0')
    _ts=$(sed -n '1p' "$_file" 2>/dev/null)
    _file_ttl=$(sed -n '2p' "$_file" 2>/dev/null)
    _file_ver=$(sed -n '3p' "$_file" 2>/dev/null)
    if [ -z "$_file_ver" ] || ! [ "$_file_ttl" -eq "$_file_ttl" ] 2>/dev/null; then
        _file_ttl=${_ttl_override:-${CACHE_TTL:-5}}
        _file_ver=0
        _body_line=2
    else
        _body_line=4
        if [ "$_file_ver" != "${COLLECTOR_VERSION:-1}" ] 2>/dev/null; then
            GLINT_CACHE_MISSES=$((GLINT_CACHE_MISSES + 1))
            return 1
        fi
    fi
    if [ -n "$_ttl_override" ]; then
        _file_ttl=$_ttl_override
    fi
    _age=$((_now - _ts))
    if [ "$_age" -lt 0 ] 2>/dev/null || [ "$_age" -ge "$_file_ttl" ] 2>/dev/null; then
        GLINT_CACHE_MISSES=$((GLINT_CACHE_MISSES + 1))
        return 1
    fi
    GLINT_CACHE_HITS=$((GLINT_CACHE_HITS + 1))
    return 0
}

cache_body() {
    _key=$1
    _file="${GLINT_CACHE}/${_key}"
    _file_ttl=$(sed -n '2p' "$_file" 2>/dev/null)
    _file_ver=$(sed -n '3p' "$_file" 2>/dev/null)
    if [ -z "$_file_ver" ] || ! [ "$_file_ttl" -eq "$_file_ttl" ] 2>/dev/null; then
        tail -n +2 "$_file" 2>/dev/null
    else
        tail -n +4 "$_file" 2>/dev/null
    fi
}

cache_read() {
    if cache_valid "$1" "${2:-${CACHE_TTL:-5}}"; then
        cache_body "$1"
        return 0
    fi
    return 1
}

cache_write() {
    _key=$1
    _value=$2
    _ttl=${3:-${CACHE_TTL:-5}}
    _ver=${4:-${COLLECTOR_VERSION:-1}}
    _file="${GLINT_CACHE}/${_key}"
    _now=$(date +%s 2>/dev/null || printf '0')
    {
        printf '%s\n' "$_now"
        printf '%s\n' "$_ttl"
        printf '%s\n' "$_ver"
        printf '%s' "$_value"
    } > "${_file}.tmp" 2>/dev/null && mv "${_file}.tmp" "$_file" 2>/dev/null
}

cache_delete() {
    _key=$1
    rm -f "${GLINT_CACHE}/${_key}" "${GLINT_CACHE}/${_key}.tmp" 2>/dev/null
}
cache_age() {
    _key=$1
    _file="${GLINT_CACHE}/${_key}"
    if [ ! -r "$_file" ]; then
        printf '%s' '-1'
        return
    fi
    _now=$(date +%s 2>/dev/null || printf '0')
    _ts=$(sed -n '1p' "$_file" 2>/dev/null)
    printf '%s' $((_now - _ts))
}

get_critical_services() {
    _raw="${CRITICAL_SERVICES:-}"
    if [ -z "$_raw" ] && [ -n "${HEALTH_SERVICES:-}" ]; then
        _raw=$HEALTH_SERVICES
    fi
    [ -n "$_raw" ] || return 0
    printf '%s' "$_raw" | tr ',' ' '
}

cache_hit_ratio() {
    _hits=${GLINT_CACHE_HITS:-0}
    _misses=${GLINT_CACHE_MISSES:-0}
    _total=$((_hits + _misses))
    if [ "$_total" -le 0 ] 2>/dev/null; then
        printf '0'
        return
    fi
    printf '%s' $((_hits * 100 / _total))
}
