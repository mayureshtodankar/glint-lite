# Cache hooks for network (P4 lifecycle)

network_cache_read_blob() {
    if cache_valid network_blob 30; then
        cache_body network_blob
        return 0
    fi
    return 1
}

network_cache_write_blob() {
    _value=$1
    cache_write network_blob "$_value" 30 "${COLLECTOR_VERSION:-1}"
}
