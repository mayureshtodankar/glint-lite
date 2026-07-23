# JSON serialization for storage (P4 lifecycle)

_format_storage_mode() {
    _ro=$1
    case "$_ro" in
        1) printf 'RO' ;;
        0) printf 'RW' ;;
        *) printf '—' ;;
    esac
}

get_storage_json() {
    _fs=$(get_storage_filesystems)
    storage_validate "$_fs"
    printf '{"filesystems":['
    _first=1
    while IFS='|' read -r _mp _used _avail _pct _ro; do
        [ -z "$_mp" ] && continue
        _used_b=$((_used * 1024))
        _avail_b=$((_avail * 1024))
        if [ "$_first" -eq 1 ]; then
            _first=0
        else
            printf ','
        fi
        _ro_label=$(_format_storage_mode "$_ro")
        printf '{"mount":"%s","used":%s,"available":%s,"percent":%s,"readonly":%s,"mode":"%s"}' \
            "$(json_escape "$_mp")" \
            "$_used_b" "$_avail_b" "$_pct" \
            "$_ro" "$(json_escape "$_ro_label")"
    done <<EOF
$_fs
EOF
    printf ']}'
}
