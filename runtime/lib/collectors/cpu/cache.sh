# Cache hooks for cpu (P4 lifecycle)

cpu_cache_read_info() {
    if cache_valid cpu_info 5; then
        cache_body cpu_info
        return 0
    fi
    return 1
}

cpu_cache_write_info() {
    _value=$1
    cache_write cpu_info "$_value" 5 "${COLLECTOR_VERSION:-1}"
}
