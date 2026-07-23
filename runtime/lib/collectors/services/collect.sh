# Service detection for Glint Lite

GLINT_SVC_CACHE_ERROR=""
GLINT_SVC_CACHE_STATE=""
GLINT_SVC_DISCOVERED_COUNT=0

_trim_service_name() {
    _name=$1
    _name=$(printf '%s' "$_name" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//;s/\.service$//')
    [ -n "$_name" ] || return 1
    printf '%s' "$_name"
}

_is_common_service_name() {
    case "$1" in
        sshd|ssh|httpd|apache2|lighttpd|nginx|cron|crond|\
        NetworkManager|systemd-resolved|rsyslog|cups|cupsd|\
        avahi-daemon|docker|dockerd|podman|samba|smb|nmb|smbd|nmbd)
            return 0
            ;;
    esac
    return 1
}

_is_system_service_name() {
    _svc=$1
    if _is_common_service_name "$_svc"; then
        return 1
    fi
    case "$_svc" in
        *@*) return 0 ;;
    esac
    case "$_svc" in
        systemd-*|user*|getty*|serial-getty*|dbus*|polkit*|rtkit*|\
        e2scrub*|fstrim*|logrotate*|apt-*|dpkg*|packagekit*|ModemManager*|\
        triggerhappy*|rpc-*|nfs-*|snapd*|udisks*|upower*|accounts-*|colord*|\
        systemd|journald|udevd|tmpfiles*|sysstat*|ifup*|ifdown*|networking*)
            return 0
            ;;
    esac
    return 1
}

_filter_service_name() {
    _svc=$(_trim_service_name "$1") || return 1
    if _is_system_service_name "$_svc"; then
        return 1
    fi
    printf '%s' "$_svc"
}

_filter_running_service() {
    _svc=$(_trim_service_name "$1") || return 1
    if _is_common_service_name "$_svc"; then
        printf '%s' "$_svc"
        return 0
    fi
    case "$_svc" in
        *@*) return 1 ;;
        systemd|systemd-*)
            case "$_svc" in
                systemd-resolved) ;;
                *) return 1 ;;
            esac
            ;;
    esac
    printf '%s' "$_svc"
}

_classify_service_state() {
    _load=$1
    _active=$2
    _file=$3

    case "$_load" in
        not-found|"") printf 'missing'; return ;;
    esac

    case "$_file" in
        masked) printf 'masked'; return ;;
    esac

    case "$_active" in
        active) printf 'running'; return ;;
        failed) printf 'failed'; return ;;
        activating) printf 'starting'; return ;;
        deactivating) printf 'stopping'; return ;;
        inactive)
            case "$_file" in
                static) printf 'static'; return ;;
            esac
            printf 'stopped'; return ;;
    esac

    printf 'unknown'
}

_service_state_text() {
    case "$1" in
        running) printf 'Running' ;;
        stopped) printf 'Stopped' ;;
        failed) printf 'Failed' ;;
        starting) printf 'Starting' ;;
        stopping) printf 'Stopping' ;;
        masked) printf 'Masked' ;;
        static) printf 'Static' ;;
        missing) printf 'Not Installed' ;;
        *) printf 'Unknown' ;;
    esac
}

_service_state_color() {
    case "$1" in
        running) printf 'green' ;;
        stopped) printf 'amber' ;;
        failed) printf 'red' ;;
        starting|stopping) printf 'blue' ;;
        masked|missing) printf 'gray' ;;
        static) printf 'blue-gray' ;;
        *) printf 'gray' ;;
    esac
}

_parse_systemd_show() {
    awk '
        BEGIN { id = ""; load = ""; active = ""; file = "" }
        /^Id=/ {
            if (id != "") {
                print id "|" load "|" active "|" file
            }
            id = substr($0, 4)
            load = ""
            active = ""
            file = ""
            next
        }
        /^LoadState=/ {
            load = substr($0, index($0, "=") + 1)
            next
        }
        /^ActiveState=/ {
            active = substr($0, index($0, "=") + 1)
            next
        }
        /^UnitFileState=/ {
            file = substr($0, index($0, "=") + 1)
            next
        }
        END {
            if (id != "") {
                print id "|" load "|" active "|" file
            }
        }
    '
}

_parse_systemd_unit_show() {
    awk -F= '
        /^LoadState=/ { load = $2; next }
        /^ActiveState=/ { active = $2; next }
        /^UnitFileState=/ { file = $2; next }
        END {
            if (load == "" && active == "" && file == "") {
                exit 1
            }
            print load "|" active "|" file
        }
    '
}

_load_systemd_show_cache() {
    if [ -n "${GLINT_SYSTEMD_INDEX:-}" ]; then
        return 0
    fi

    if cache_valid systemd_show 30; then
        GLINT_SYSTEMD_INDEX=$(cache_body systemd_show)
        return 0
    fi

    if ! systemd_available; then
        GLINT_SYSTEMD_INDEX=""
        return 0
    fi

    glint_cmd_inc
    GLINT_SYSTEMD_INDEX=$(systemd_cmd show --type=service \
        --property=Id,LoadState,ActiveState,UnitFileState \
        --no-pager 2>/dev/null | _parse_systemd_show)

    cache_write systemd_show "$GLINT_SYSTEMD_INDEX" 30 "${COLLECTOR_VERSION:-1}"
}

_lookup_systemd_unit() {
    _svc=$1
    _unit="${_svc}.service"
    printf '%s\n' "${GLINT_SYSTEMD_INDEX:-}" | awk -F'|' -v u="$_unit" -v s="$_svc" '
        $1 == u || $1 == s {
            print $2 "|" $3 "|" $4
            exit
        }
    '
}

_fetch_systemd_unit_props() {
    _svc=$1
    _unit="${_svc}.service"
    if ! systemd_available; then
        return 1
    fi
    glint_cmd_inc
    systemd_cmd show -p LoadState -p ActiveState -p UnitFileState "$_unit" \
        2>/dev/null | _parse_systemd_unit_show
}

_format_service_state_record() {
    _exists=$1
    _load=$2
    _active=$3
    _file=$4
    _state=$(_classify_service_state "$_load" "$_active" "$_file")
    _text=$(_service_state_text "$_state")
    _color=$(_service_state_color "$_state")
    printf '%s|%s|%s|%s|%s|%s|%s' \
        "$_exists" "$_load" "$_active" "$_file" "$_state" "$_color" "$_text"
}

get_service_state() {
    _svc=$(_trim_service_name "$1") || {
        _format_service_state_record 0 not-found unknown unknown unknown
        return
    }

    case "$(detect_init_system)" in
        systemd)
            _load_systemd_show_cache
            _props=$(_lookup_systemd_unit "$_svc")
            if [ -z "$_props" ]; then
                _props=$(_fetch_systemd_unit_props "$_svc")
            fi
            if [ -z "$_props" ]; then
                _format_service_state_record 0 not-found unknown unknown unknown
                return
            fi
            _load=${_props%%|*}
            _rest=${_props#*|}
            _active=${_rest%%|*}
            _file=${_rest#*|}
            _format_service_state_record 1 "$_load" "$_active" "$_file"
            ;;
        openrc)
            _openrc_state=$(openrc_service_status "$_svc")
            case "$_openrc_state" in
                running)
                    _format_service_state_record 1 loaded active enabled running
                    ;;
                stopped)
                    _format_service_state_record 1 loaded inactive enabled stopped
                    ;;
                failed)
                    _format_service_state_record 1 loaded failed enabled failed
                    ;;
                not-installed|missing)
                    _format_service_state_record 0 not-found unknown unknown missing
                    ;;
                *)
                    _format_service_state_record 1 loaded unknown unknown unknown
                    ;;
            esac
            ;;
        *)
            _sysv_state=$(sysv_service_status "$_svc")
            case "$_sysv_state" in
                running)
                    _format_service_state_record 1 loaded active enabled running
                    ;;
                stopped)
                    _format_service_state_record 1 loaded inactive enabled stopped
                    ;;
                not-installed|missing)
                    _format_service_state_record 0 not-found unknown unknown missing
                    ;;
                *)
                    _format_service_state_record 1 loaded unknown unknown unknown
                    ;;
            esac
            ;;
    esac
}

get_service_status() {
    _svc=$(_trim_service_name "$1") || {
        _record=$(get_service_state "$1")
        printf '%s' "$_record" | awk -F'|' '{ print $5 }'
        return
    }

    if [ "${GLINT_BUILDING_SERVICE_DATA:-0}" != "1" ] \
        && [ -n "${GLINT_SERVICE_DATA:-}" ]; then
        _status=$(awk -F'|' -v svc="$_svc" '
            $1 == svc {
                print $2
                found = 1
                exit
            }
            END {
                if (!found) {
                    exit 1
                }
            }
        ' <<EOF
${GLINT_SERVICE_DATA:-}
EOF
        ) && {
            printf '%s' "$_status"
            return
        }
    fi

    _record=$(get_service_state "$_svc")
    printf '%s' "$_record" | awk -F'|' '{ print $5 }'
}

_log_service_detect_debug() {
    _msg=$1
    if type log_runtime >/dev/null 2>&1; then
        log_runtime "$_msg"
        return
    fi
    _log="${GLINT_DATA:-$(glint_root)/data}/glint.log"
    _ts=$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || printf 'unknown')
    printf '[%s] RUNTIME: %s\n' "$_ts" "$_msg" >> "$_log" 2>/dev/null
}

_services_line_count() {
    printf '%s\n' "$1" | sed '/^$/d' | wc -l | tr -d ' '
}

_services_data_collected() {
    [ "${GLINT_SERVICES_COLLECTED:-0}" = "1" ]
}

_services_cache_count() {
    _key=$1
    if cache_valid "$_key" 30; then
        _services_line_count "$(cache_body "$_key")"
        return 0
    fi
    printf '0'
}

_services_cache_owner() {
    _file=$(cache_key_path "$1")
    if [ ! -e "$_file" ]; then
        printf 'missing'
        return 0
    fi
    ls -l "$_file" 2>/dev/null | awk '{print $3}'
}

_services_cache_writable() {
    _file=$(cache_key_path "$1")
    if [ ! -e "$_file" ]; then
        [ -w "${GLINT_CACHE}" ] 2>/dev/null
        return $?
    fi
    [ -w "$_file" ] 2>/dev/null
}

_services_list_signature() {
    printf '%s\n' "$1" | sort | sed '/^$/d' | cksum 2>/dev/null | awk '{print $1}'
}

_services_cache_write_error() {
    if [ ! -d "${GLINT_CACHE}" ] 2>/dev/null; then
        printf 'cache directory missing'
        return 0
    fi
    if [ ! -w "${GLINT_CACHE}" ] 2>/dev/null; then
        printf 'Permission denied'
        return 0
    fi
    printf 'Write failed'
}

_services_write_caches() {
    _detected=$1
    _status=$2
    _sig=$3
    GLINT_SVC_CACHE_ERROR=""

    if ! cache_write svc_detected "$_detected" 30 "${COLLECTOR_VERSION:-1}"; then
        GLINT_SVC_CACHE_ERROR="svc_detected: $(_services_cache_write_error)"
        return 1
    fi
    if ! cache_write svc_status_data "$_status" 30 "${COLLECTOR_VERSION:-1}"; then
        GLINT_SVC_CACHE_ERROR="svc_status_data: $(_services_cache_write_error)"
        return 1
    fi
    cache_write_sig svc_detected "$_sig"
    cache_write_sig svc_status_data "$_sig"
    return 0
}

_services_discover() {
    if [ -n "${MONITOR_SERVICES:-}" ]; then
        printf '%s' "$MONITOR_SERVICES" | tr ',' '\n' | sed '/^$/d'
        return 0
    fi
    if [ "${AUTO_DETECT_SERVICES:-1}" = "0" ]; then
        return 0
    fi
    _units=$(init_list_running_units 2>/dev/null) || _units=""
    if [ -z "$_units" ] && [ "$(init_detect 2>/dev/null)" = "systemd" ]; then
        _load_systemd_show_cache
        if [ -n "${GLINT_SYSTEMD_INDEX:-}" ]; then
            _units=$(printf '%s\n' "${GLINT_SYSTEMD_INDEX:-}" | awk -F'|' '$3 == "active" { print $1 }')
            glint_trace services \
                "fallback discovery via systemd show count=$(_services_line_count "$_units")"
        fi
    fi
    _collect_running_services "$_units"
}

_services_cache_load_valid() {
    cache_valid svc_detected 30 || return 1
    cache_valid svc_status_data 30 || return 1

    _cached_det=$(cache_body svc_detected)
    _cached_count=$(_services_line_count "$_cached_det")
    [ "$_cached_count" -gt 0 ] 2>/dev/null || return 1

    _sig=$(_services_list_signature "$_cached_det")
    [ "$(cache_read_sig svc_detected)" = "$_sig" ] || return 1
    [ "$(cache_read_sig svc_status_data)" = "$_sig" ] || return 1
    [ "$(_services_line_count "$(cache_body svc_status_data)")" -eq "$_cached_count" ] \
        2>/dev/null || return 1

    GLINT_SVC_DETECTED=$_cached_det
    GLINT_SERVICE_DATA=$(cache_body svc_status_data)
    return 0
}

_services_cache_load_stale() {
    _det_file=$(cache_key_path svc_detected)
    _status_file=$(cache_key_path svc_status_data)
    [ -r "$_det_file" ] && [ -r "$_status_file" ] || return 1

    _cached_det=$(cache_body svc_detected)
    _cached_count=$(_services_line_count "$_cached_det")
    [ "$_cached_count" -gt 0 ] 2>/dev/null || return 1

    _sig=$(_services_list_signature "$_cached_det")
    [ "$(cache_read_sig svc_detected)" = "$_sig" ] || return 1
    [ "$(cache_read_sig svc_status_data)" = "$_sig" ] || return 1
    [ "$(_services_line_count "$(cache_body svc_status_data)")" -eq "$_cached_count" ] \
        2>/dev/null || return 1

    GLINT_SVC_DETECTED=$_cached_det
    GLINT_SERVICE_DATA=$(cache_body svc_status_data)
    return 0
}

# Best-effort cache load for CGI under SELinux: skip TTL/signature when discovery
# is blocked but installer-seeded cache files are present and consistent.
_services_cache_load_relaxed() {
    _det_file=$(cache_key_path svc_detected)
    _status_file=$(cache_key_path svc_status_data)
    [ -r "$_det_file" ] && [ -r "$_status_file" ] || return 1

    _cached_det=$(cache_body svc_detected)
    _cached_count=$(_services_line_count "$_cached_det")
    [ "$_cached_count" -gt 0 ] 2>/dev/null || return 1

    _status_body=$(cache_body svc_status_data)
    [ "$(_services_line_count "$_status_body")" -eq "$_cached_count" ] 2>/dev/null || return 1

    GLINT_SVC_DETECTED=$_cached_det
    GLINT_SERVICE_DATA=$_status_body
    return 0
}

_services_cache_load_if_valid() {
    _discovered=$1
    _want=$(_services_line_count "$_discovered")

    cache_valid svc_detected 30 || return 1
    cache_valid svc_status_data 30 || return 1

    _cached_det=$(cache_body svc_detected)
    _cached_count=$(_services_line_count "$_cached_det")
    [ "$_cached_count" -gt 0 ] 2>/dev/null || return 1

    if [ "$_want" -gt 0 ] 2>/dev/null; then
        _sig=$(_services_list_signature "$_discovered")
        [ "$(_services_list_signature "$_cached_det")" = "$_sig" ] || return 1
        [ "$(_services_line_count "$_cached_det")" -eq "$_want" ] 2>/dev/null || return 1
        [ "$(_services_cache_count svc_status_data)" -eq "$_want" ] 2>/dev/null || return 1
    else
        _sig=$(_services_list_signature "$_cached_det")
        [ "$(_services_line_count "$_cached_det")" -eq "$_cached_count" ] 2>/dev/null || return 1
        [ "$(_services_cache_count svc_status_data)" -eq "$_cached_count" ] 2>/dev/null || return 1
    fi

    [ "$(cache_read_sig svc_detected)" = "$_sig" ] || return 1
    [ "$(cache_read_sig svc_status_data)" = "$_sig" ] || return 1

    GLINT_SVC_DETECTED=$_cached_det
    GLINT_SERVICE_DATA=$(cache_body svc_status_data)
    return 0
}

_services_cache_refresh_failed() {
    _fresh_data="${GLINT_SERVICE_DATA:-}"
    _fresh_count=$(_services_line_count "$_fresh_data")
    _log_service_detect_debug \
        "service cache refresh failed: ${GLINT_SVC_CACHE_ERROR:-write failed}"
    if [ "$_fresh_count" -gt 0 ] 2>/dev/null; then
        GLINT_SVC_CACHE_STATE=refresh_failed_memory
        GLINT_SERVICE_DATA="$_fresh_data"
        glint_trace services \
            "cache write failed; preserving ${_fresh_count} services in memory"
        return 0
    fi
    GLINT_SVC_CACHE_STATE=refresh_failed
    if _services_cache_load_stale; then
        glint_trace services \
            "cache write failed; loaded stale cache ($(_services_line_count "${GLINT_SERVICE_DATA:-}") lines)"
        return 0
    fi
    if _services_cache_load_valid; then
        glint_trace services \
            "cache write failed; loaded valid cache ($(_services_line_count "${GLINT_SERVICE_DATA:-}") lines)"
        return 0
    fi
    return 1
}

_build_service_status_data() {
    _list=$1
    _data=""
    _building_services_data_old=${GLINT_BUILDING_SERVICE_DATA:-0}
    GLINT_BUILDING_SERVICE_DATA=1
    while read -r _svc; do
        [ -z "$_svc" ] && continue
        _svc=$(_trim_service_name "$_svc") || continue
        _status=$(get_service_status "$_svc") || _status=missing
        _data="${_data}${_svc}|${_status}
"
    done <<EOF
$(printf '%s\n' "$_list")
EOF
    GLINT_BUILDING_SERVICE_DATA=$_building_services_data_old
    printf '%s' "$_data" | sed '/^$/d'
}

collect_services() {
    _force=${1:-0}
    _mode=write
    case "${2:-}" in
        read) _mode=read ;;
    esac
    GLINT_SVC_CACHE_MODE=$_mode

    if [ "$_force" -eq 0 ] \
        && [ -n "${GLINT_SERVICE_DATA:-}" ] \
        && [ "$(_services_line_count "$GLINT_SERVICE_DATA")" -gt 0 ] 2>/dev/null; then
        _services_collect_finalize
        return 0
    fi

    GLINT_SVC_CACHE_ERROR=""
    GLINT_SERVICES_COLLECTED=0
    if [ -z "${GLINT_SVC_CACHE_STATE:-}" ] || [ "$_force" -eq 1 ]; then
        GLINT_SVC_CACHE_STATE=""
    fi

    if [ "$_force" -eq 1 ]; then
        GLINT_SERVICE_DATA=""
        GLINT_SVC_DETECTED=""
        cache_delete svc_detected
        cache_delete svc_status_data
        rm -f "$(cache_key_path svc_detected.sig)" \
            "$(cache_key_path svc_status_data.sig)" 2>/dev/null
    elif [ -n "${GLINT_SERVICE_DATA:-}" ]; then
        GLINT_SERVICE_DATA=""
        GLINT_SVC_DETECTED=""
    fi

    _discovered=$(_services_discover)
    GLINT_SVC_DISCOVERED_COUNT=$(_services_line_count "$_discovered")
    glint_trace services "discovery count=${GLINT_SVC_DISCOVERED_COUNT:-0} mode=${_mode}"

    if [ "$_force" -eq 0 ] \
        && [ "${GLINT_SVC_DISCOVERED_COUNT:-0}" -gt 0 ] 2>/dev/null \
        && _services_cache_load_if_valid "$_discovered"; then
        GLINT_SVC_CACHE_STATE=read_ok
        glint_trace services \
            "cache hit (signature match) count=$(_services_line_count "${GLINT_SERVICE_DATA:-}")"
        _services_collect_finalize
        return 0
    fi

    if [ "${GLINT_SVC_DISCOVERED_COUNT:-0}" -eq 0 ] 2>/dev/null; then
        if _services_cache_load_valid; then
            GLINT_SVC_CACHE_STATE=read_ok
            _services_collect_finalize
            return 0
        fi
        if _services_cache_load_stale; then
            GLINT_SVC_CACHE_STATE=read_ok_stale
            _services_collect_finalize
            return 0
        fi
        if _services_cache_load_relaxed; then
            GLINT_SVC_CACHE_STATE=read_ok_relaxed
            glint_trace services \
                "relaxed cache hit count=$(_services_line_count "${GLINT_SERVICE_DATA:-}")"
            _services_collect_finalize
            return 0
        fi
        GLINT_SVC_DETECTED=""
        GLINT_SERVICE_DATA=""
        if [ "$_mode" = write ] && [ -w "${GLINT_CACHE}" ] 2>/dev/null \
            && ! [ -r "$(cache_key_path svc_detected)" ] 2>/dev/null; then
            _sig=$(_services_list_signature "")
            if ! _services_write_caches "" "" "$_sig"; then
                GLINT_SVC_CACHE_STATE=refresh_failed
                _log_service_detect_debug \
                    "service cache refresh failed: ${GLINT_SVC_CACHE_ERROR:-write failed}"
            else
                GLINT_SVC_CACHE_STATE=refresh_ok
            fi
        fi
        if [ -z "$GLINT_SVC_DETECTED" ] && [ "${AUTO_DETECT_SERVICES:-1}" = "1" ] \
            && [ -z "${MONITOR_SERVICES:-}" ]; then
            _log_service_detect_debug \
                "service collection: zero services (init=$(init_detect))"
        fi
        _services_collect_finalize
        return 0
    fi

    GLINT_SVC_DETECTED=$(printf '%s\n' "$_discovered" | sed '/^$/d')
    GLINT_SERVICE_DATA=$(_build_service_status_data "$_discovered")
    _sig=$(_services_list_signature "$_discovered")

    if [ "$_mode" = read ]; then
        GLINT_SVC_CACHE_STATE=read_ok_memory
        glint_trace services \
            "read mode memory count=$(_services_line_count "${GLINT_SERVICE_DATA:-}")"
        _services_collect_finalize
        return 0
    fi

    if _services_write_caches "$GLINT_SVC_DETECTED" "$GLINT_SERVICE_DATA" "$_sig"; then
        GLINT_SVC_CACHE_STATE=refresh_ok
        glint_trace services \
            "cache refresh ok count=$(_services_line_count "${GLINT_SERVICE_DATA:-}")"
        _services_collect_finalize
        return 0
    fi

    _services_cache_refresh_failed || true
    _services_collect_finalize
}

_detect_services() {
    printf '%s' "${GLINT_SVC_DETECTED:-}"
}

_services_runtime_list() {
    if [ -n "${MONITOR_SERVICES:-}" ]; then
        printf '%s' "$MONITOR_SERVICES" | tr ',' '\n' | sed '/^$/d'
        return
    fi
    if [ "${AUTO_DETECT_SERVICES:-1}" = "1" ]; then
        printf '%s\n' "${GLINT_SVC_DETECTED:-}" | sed '/^$/d'
        return
    fi
    printf '%s\n' "${GLINT_SERVICE_DATA:-}" | awk -F'|' 'NF { print $1 }'
}

_services_http_api_count() {
    _url="http://127.0.0.1/glint/api/services"
    _body="${TMPDIR:-/tmp}/glint-svc-api.$$"
    _code=""
    GLINT_SVC_HTTP_API_ERROR=""

    if command -v curl >/dev/null 2>&1; then
        _code=$(curl -sS -L -o "$_body" -w '%{http_code}' --max-time 10 "$_url" 2>/dev/null) || {
            rm -f "$_body"
            GLINT_SVC_HTTP_API_ERROR="curl failed"
            printf '0'
            return 1
        }
    elif command -v wget >/dev/null 2>&1; then
        if wget -q -O "$_body" --timeout=10 "$_url" 2>/dev/null; then
            _code=200
        else
            rm -f "$_body"
            GLINT_SVC_HTTP_API_ERROR="wget failed"
            printf '0'
            return 1
        fi
    else
        GLINT_SVC_HTTP_API_ERROR="curl/wget unavailable"
        printf '0'
        return 2
    fi

    case "$_code" in
        200) ;;
        401|403)
            rm -f "$_body"
            GLINT_SVC_HTTP_API_ERROR="HTTP ${_code}"
            printf '0'
            return 3
            ;;
        *)
            rm -f "$_body"
            GLINT_SVC_HTTP_API_ERROR="HTTP ${_code:-unknown}"
            printf '0'
            return 1
            ;;
    esac

    _count=$(grep -o '"name"' "$_body" 2>/dev/null | wc -l | tr -d ' ')
    rm -f "$_body"
    printf '%s' "${_count:-0}"
    return 0
}

services_doctor_report() {
    GLINT_SERVICE_DATA=""
    GLINT_SVC_DETECTED=""
    GLINT_SVC_CACHE_ERROR=""
    GLINT_SVC_CACHE_STATE=""
    collect_services 1

    _backend=${GLINT_SVC_DISCOVERED_COUNT:-0}
    _detected=$(_services_line_count "${GLINT_SVC_DETECTED:-}")
    _status=$(_services_line_count "${GLINT_SERVICE_DATA:-}")
    _internal=$(_services_line_count "${GLINT_SERVICE_DATA:-}")
    _http_api=$(_services_http_api_count) || _http_rc=$?

    GLINT_SERVICE_DATA=""
    GLINT_SVC_DETECTED=""
    GLINT_SVC_CACHE_STATE=""
    collect_services 0 read
    _api_read=$(_services_line_count "${GLINT_SERVICE_DATA:-}")

    printf '\nService pipeline:\n'
    printf '  Backend detected: %s\n' "$_backend"
    printf '  svc_detected:     %s\n' "$_detected"
    printf '  svc_status_data:  %s\n' "$_status"
    printf '  API (internal):   %s\n' "$_internal"
    printf '  API (read mode):  %s\n' "$_api_read"
    printf '  API (HTTP):       %s\n' "$_http_api"

    printf '\nService cache state:\n'
    for _key in svc_detected svc_status_data; do
        _file=$(cache_key_path "$_key")
        if [ ! -e "$_file" ]; then
            _count=missing
            _age=missing
            _owner=missing
            _writable=no
        else
            _count=$(_services_cache_count "$_key")
            _age=$(cache_age "$_key")
            _owner=$(_services_cache_owner "$_key")
            if _services_cache_writable "$_key"; then
                _writable=yes
            else
                _writable=no
            fi
        fi
        printf '  %s: count=%s age=%ss owner=%s writable=%s\n' \
            "$_key" "$_count" "$_age" "$_owner" "$_writable"
    done

    if [ -n "${GLINT_SVC_CACHE_ERROR:-}" ]; then
        printf '  Cache refresh failed: %s\n' "$GLINT_SVC_CACHE_ERROR"
    fi
    case "${GLINT_SVC_CACHE_STATE:-}" in
        read_ok|read_ok_stale|read_ok_memory)
            printf '  Cache read:         OK'
            case "${GLINT_SVC_CACHE_STATE:-}" in
                read_ok_stale) printf ' (stale)' ;;
                read_ok_memory) printf ' (memory)' ;;
            esac
            printf '\n'
            ;;
        refresh_ok)
            printf '  Cache read:         OK\n'
            printf '  Cache refresh:      OK\n'
            ;;
        refresh_failed)
            printf '  Cache read:         OK (previous cache)\n'
            printf '  Cache refresh:      FAILED'
            if [ -n "${GLINT_SVC_CACHE_ERROR:-}" ]; then
                printf ' (%s)' "$GLINT_SVC_CACHE_ERROR"
            fi
            printf '\n'
            ;;
        *)
            if [ "$_api_read" -gt 0 ] 2>/dev/null; then
                printf '  Cache read:         OK\n'
            else
                printf '  Cache read:         empty\n'
            fi
            ;;
    esac
    if [ -n "${GLINT_SVC_HTTP_API_ERROR:-}" ]; then
        printf '  API HTTP check:   %s\n' "$GLINT_SVC_HTTP_API_ERROR"
    fi

    if ! [ "$_backend" -eq "$_detected" ] 2>/dev/null \
        || ! [ "$_detected" -eq "$_status" ] 2>/dev/null \
        || ! [ "$_status" -eq "$_internal" ] 2>/dev/null; then
        return 1
    fi

    if ! [ "$_internal" -eq "$_api_read" ] 2>/dev/null; then
        return 1
    fi

    case "${_http_rc:-0}" in
        0)
            [ "$_internal" -eq "$_http_api" ] 2>/dev/null || return 1
            ;;
        2|3)
            ;;
        *)
            return 1
            ;;
    esac
    return 0
}

_collect_running_services() {
    _raw=$1
    _result=""
    while read -r _unit; do
        [ -z "$_unit" ] && continue
        _svc=$(_filter_running_service "$_unit") || continue
        _result="${_result}${_svc}
"
    done <<EOF
$_raw
EOF
    printf '%s\n' "$_result" | sed '/^$/d' | sort -u
}

get_service_summary() {
    _running=0
    _stopped=0
    _failed=0

    while IFS='|' read -r _svc _status; do
        [ -z "$_svc" ] && continue
        case "$_status" in
            running) _running=$((_running + 1)) ;;
            stopped) _stopped=$((_stopped + 1)) ;;
            failed) _failed=$((_failed + 1)) ;;
        esac
    done <<EOF
${GLINT_SERVICE_DATA:-}
EOF

    printf '%s|%s|%s' "$_running" "$_stopped" "$_failed"
}

get_monitored_services() {
    if [ -n "${MONITOR_SERVICES:-}" ]; then
        printf '%s' "$MONITOR_SERVICES" | tr ',' '\n'
        return
    fi
    if [ "${AUTO_DETECT_SERVICES:-1}" = "0" ]; then
        return
    fi
    printf '%s' "${GLINT_SVC_DETECTED:-}"
}

get_services_data() {
    if [ -n "${GLINT_SERVICE_DATA:-}" ]; then
        printf '%s\n' "$GLINT_SERVICE_DATA"
    fi
}

_service_status_indicator() {
    case "$1" in
        running) printf '<span class="status-dot status-dot-ok" aria-hidden="true"></span>' ;;
        stopped) printf '<span class="status-dot status-dot-warn" aria-hidden="true"></span>' ;;
        failed) printf '<span class="status-dot status-dot-critical" aria-hidden="true"></span>' ;;
        starting|stopping) printf '<span class="status-dot status-dot-info" aria-hidden="true"></span>' ;;
        masked|missing) printf '<span class="status-dot status-dot-muted" aria-hidden="true"></span>' ;;
        static) printf '<span class="status-dot status-dot-static" aria-hidden="true"></span>' ;;
        *) printf '<span class="status-dot status-dot-unknown" aria-hidden="true"></span>' ;;
    esac
}

_status_css_class() {
    case "$1" in
        running) printf 'status-ok' ;;
        stopped) printf 'status-warn' ;;
        failed) printf 'status-critical' ;;
        starting|stopping) printf 'status-info' ;;
        masked|missing) printf 'status-muted' ;;
        static) printf 'status-static' ;;
        *) printf 'status-unknown' ;;
    esac
}
