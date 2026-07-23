# Cache hooks for logs (P4 lifecycle)

logs_cache_read_activity() {
    if cache_valid activity_rows 30; then
        cache_body activity_rows
        return 0
    fi
    return 1
}

logs_cache_write_activity() {
    _value=$1
    cache_write activity_rows "$_value" 30 "${COLLECTOR_VERSION:-1}"
}
