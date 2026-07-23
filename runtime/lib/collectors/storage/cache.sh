# Cache hooks for storage (P4 lifecycle)

storage_cache_read_fs() {
    if cache_valid storage_fs 60; then
        cache_body storage_fs
        return 0
    fi
    return 1
}

storage_cache_read_fs_relaxed() {
    _file=$(cache_key_path storage_fs)
    [ -r "$_file" ] || return 1
    _body=$(cache_body storage_fs)
    [ "$(_storage_row_count "$_body")" -gt 0 ] 2>/dev/null || return 1
    printf '%s' "$_body"
    return 0
}

storage_cache_write_fs() {
    _value=$1
    cache_write storage_fs "$_value" 60 "${COLLECTOR_VERSION:-1}"
}
