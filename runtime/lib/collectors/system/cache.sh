# Cache hooks for system (P4 lifecycle)

system_cache_read_info() {
    if cache_valid system_info 604800; then
        cache_body system_info
        return 0
    fi
    return 1
}

system_cache_write_info() {
    _value=$1
    cache_write system_info "$_value" 604800 "${COLLECTOR_VERSION:-1}"
}
