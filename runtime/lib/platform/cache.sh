# Documented cache registry for Glint Lite collectors
#
# Format for every cache file under ${GLINT_CACHE}/<key>:
#   line 1: unix timestamp
#   line 2: TTL seconds
#   line 3: collector version
#   line 4+: payload
#
# Sidecar signatures: ${GLINT_CACHE}/<key>.sig (optional dependency token)

cache_key_path() {
    printf '%s/%s' "${GLINT_CACHE}" "$1"
}

cache_registry_describe() {
    _key=$1
    case "$_key" in
        svc_detected)
            printf 'svc_detected|30|3|lib/services.sh|newline service names|glintctl,dashboard,api'
            ;;
        svc_status_data)
            printf 'svc_status_data|30|3|lib/services.sh|name|status lines|dashboard,api'
            ;;
        svc_status_sig)
            printf 'svc_status_sig|30|3|lib/services.sh|detection signature|internal'
            ;;
        systemd_show)
            printf 'systemd_show|30|3|lib/services.sh|systemd unit index|lib/services.sh'
            ;;
        openrc_status)
            printf 'openrc_status|30|3|lib/services.sh|rc-status -s output|lib/services.sh'
            ;;
        system_info)
            printf 'system_info|30|3|lib/system.sh|system metadata|dashboard,api'
            ;;
        cpu_*|memory_info|storage_fs|network_blob|activity_rows)
            printf '%s|varies|3|collectors|see producer lib|dashboard,api' "$_key"
            ;;
        *)
            printf '%s|unknown|3|unknown|unknown|unknown' "$_key"
            ;;
    esac
}

cache_write_sig() {
    _key=$1
    _sig=$2
    _file=$(cache_key_path "${_key}.sig")
    printf '%s\n' "$_sig" > "${_file}.tmp" 2>/dev/null \
        && mv "${_file}.tmp" "$_file" 2>/dev/null
}

cache_read_sig() {
    _key=$1
    _file=$(cache_key_path "${_key}.sig")
    if [ -r "$_file" ]; then
        sed -n '1p' "$_file" 2>/dev/null
    fi
}

cache_invalidate_group() {
    case "$1" in
        services)
            cache_delete svc_detected
            cache_delete svc_status_data
            cache_delete svc_status_sig
            cache_delete systemd_show
            cache_delete openrc_status
            rm -f "$(cache_key_path svc_status_data.sig)" 2>/dev/null
            GLINT_SERVICE_DATA=""
            GLINT_SVC_DETECTED=""
            GLINT_SYSTEMD_INDEX=""
            GLINT_OPENRC_STATUS=""
            ;;
        *)
            cache_delete "$1"
            ;;
    esac
}
