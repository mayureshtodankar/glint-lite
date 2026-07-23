# Cache hooks for memory (P4 lifecycle)

memory_cache_read_info() {
    if cache_valid memory_info 10; then
        cache_body memory_info
        return 0
    fi
    return 1
}

memory_cache_write_info() {
    _value=$1
    cache_write memory_info "$_value" 10 "${COLLECTOR_VERSION:-1}"
}
