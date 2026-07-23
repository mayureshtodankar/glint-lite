# CPU information for Glint Lite

_get_boot_id() {
    if [ -r /proc/sys/kernel/random/boot_id ]; then
        cat /proc/sys/kernel/random/boot_id 2>/dev/null
        return
    fi
    if [ -r /proc/stat ]; then
        awk '/btime/ { print $2; exit }' /proc/stat 2>/dev/null
    fi
}

_cpu_model_from_cpuinfo() {
    if [ ! -r /proc/cpuinfo ]; then
        return 1
    fi
    _model=$(awk -F: '/model name/ { print $2; exit }' /proc/cpuinfo 2>/dev/null \
        | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    if [ -n "$_model" ]; then
        printf '%s' "$_model"
        return 0
    fi
    _model=$(awk -F: '/Hardware/ { print $2; exit }' /proc/cpuinfo 2>/dev/null \
        | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    if [ -n "$_model" ]; then
        printf '%s' "$_model"
        return 0
    fi
    _model=$(awk -F: '/cpu model/ { print $2; exit }' /proc/cpuinfo 2>/dev/null \
        | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    if [ -n "$_model" ]; then
        printf '%s' "$_model"
        return 0
    fi
    _model=$(awk -F: '/Processor/ { print $2; exit }' /proc/cpuinfo 2>/dev/null \
        | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    case "$_model" in
        *compatible*|*rev\ *|UNKNOWN)
            return 1
            ;;
    esac
    if [ -n "$_model" ]; then
        printf '%s' "$_model"
        return 0
    fi
    return 1
}

_cpu_model_from_lscpu() {
    command -v lscpu >/dev/null 2>&1 || return 1
    glint_cmd_inc
    _model=$(lscpu 2>/dev/null | awk -F: '/Model name/ { print $2; exit }' \
        | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    [ -n "$_model" ] || return 1
    printf '%s' "$_model"
}

get_cpu_model() {
    if _cpu_model_from_cpuinfo; then
        return
    fi
    if _cpu_model_from_lscpu; then
        return
    fi
    _arch=$(uname -m 2>/dev/null)
    glint_cmd_inc
    if [ -n "$_arch" ]; then
        printf '%s' "$_arch"
        return
    fi
    printf 'Unknown'
}

get_cpu_cores() {
    if [ -n "${GLINT_CPU_CORES:-}" ]; then
        printf '%s' "$GLINT_CPU_CORES"
        return
    fi
    _cores=$(awk '/^processor[[:space:]]*:/ { n++ } END { print n + 0 }' \
        /proc/cpuinfo 2>/dev/null)
    if [ -n "$_cores" ] && [ "$_cores" -gt 0 ] 2>/dev/null; then
        GLINT_CPU_CORES=$_cores
        printf '%s' "$_cores"
        return
    fi
    if command -v lscpu >/dev/null 2>&1; then
        glint_cmd_inc
        _cores=$(lscpu 2>/dev/null | awk '/^CPU\(s\):/ { print $2; exit }')
        if [ -n "$_cores" ] && [ "$_cores" -gt 0 ] 2>/dev/null; then
            GLINT_CPU_CORES=$_cores
            printf '%s' "$_cores"
            return
        fi
    fi
    GLINT_CPU_CORES=1
    printf '1'
}

_read_cpu_stat_line() {
    awk '/^cpu / {
        idle = $5 + $6
        total = 0
        for (i = 2; i <= NF; i++) {
            total += $i
        }
        print total " " idle
        exit
    }' /proc/stat 2>/dev/null
}

_read_cpu_stat_from_file() {
    _file=$1
    awk '/^cpu / {
        idle = $5 + $6
        total = 0
        for (i = 2; i <= NF; i++) {
            total += $i
        }
        print total " " idle
        exit
    }' "$_file" 2>/dev/null
}

_cpu_invalidate_usage_cache() {
    rm -f "${GLINT_CACHE}/cpu_stat" "${GLINT_CACHE}/cpu_usage" 2>/dev/null
}

_normalize_cpu_usage() {
    _usage=$1
    if [ -z "$_usage" ] || ! [ "$_usage" -eq "$_usage" ] 2>/dev/null; then
        printf '0'
        return
    fi
    if [ "$_usage" -lt 0 ] 2>/dev/null; then
        printf '0'
        return
    fi
    if [ "$_usage" -gt 100 ] 2>/dev/null; then
        printf '100'
        return
    fi
    printf '%s' "$_usage"
}

_calc_cpu_usage() {
    _prev_total=$1
    _prev_idle=$2
    _curr_total=$3
    _curr_idle=$4

    GLINT_CPU_DBG_PREV="${_prev_total} ${_prev_idle}"
    GLINT_CPU_DBG_CURR="${_curr_total} ${_curr_idle}"

    if [ "$_curr_total" -lt "$_prev_total" ] 2>/dev/null \
        || [ "$_curr_idle" -lt "$_prev_idle" ] 2>/dev/null; then
        GLINT_CPU_DBG_DELTA="0 0"
        GLINT_CPU_DBG_USAGE=0
        printf '0'
        return
    fi

    _dt=$((_curr_total - _prev_total))
    _di=$((_curr_idle - _prev_idle))
    GLINT_CPU_DBG_DELTA="${_dt} ${_di}"

    if [ "$_dt" -le 0 ] 2>/dev/null; then
        GLINT_CPU_DBG_USAGE=0
        printf '0'
        return
    fi

    if [ "$_di" -lt 0 ] 2>/dev/null || [ "$_di" -gt "$_dt" ] 2>/dev/null; then
        GLINT_CPU_DBG_USAGE=0
        printf '0'
        return
    fi

    _used=$(( (_dt - _di) * 100 / _dt ))
    _used=$(_normalize_cpu_usage "$_used")
    GLINT_CPU_DBG_USAGE=$_used
    printf '%s' "$_used"
}

get_cpu_usage_percent() {
    if cache_valid cpu_usage 5; then
        _cached=$(cache_body cpu_usage)
        GLINT_CPU_DBG_USAGE=$(_normalize_cpu_usage "$_cached")
        printf '%s' "$GLINT_CPU_DBG_USAGE"
        return
    fi

    _curr=$(_read_cpu_stat_line)
    if [ -z "$_curr" ]; then
        GLINT_CPU_DBG_USAGE=0
        printf '0'
        return
    fi

    _curr_total=${_curr%% *}
    _curr_idle=${_curr#* }
    _curr_idle=${_curr_idle%% *}

    _prev_total=""
    _prev_idle=""
    _has_prev=0
    if cache_valid cpu_stat_prev 86400; then
        _prev=$(cache_body cpu_stat_prev)
        _prev_total=${_prev%% *}
        _prev_idle=${_prev#* }
        _prev_idle=${_prev_idle%% *}
        if [ -n "$_prev_total" ] && [ -n "$_prev_idle" ]; then
            _has_prev=1
        fi
    fi

    if [ "$_has_prev" -eq 0 ]; then
        GLINT_CPU_DBG_PREV="none"
        GLINT_CPU_DBG_CURR="${_curr_total} ${_curr_idle}"
        GLINT_CPU_DBG_DELTA="0 0"
        GLINT_CPU_DBG_USAGE=0
        _usage=0
    else
        _usage=$(_calc_cpu_usage "$_prev_total" "$_prev_idle" \
            "$_curr_total" "$_curr_idle")
    fi

    cache_write cpu_stat_prev "${_curr_total} ${_curr_idle}" 86400 "${COLLECTOR_VERSION:-1}"
    _usage=$(_normalize_cpu_usage "$_usage")
    cache_write cpu_usage "$_usage" 5 "${COLLECTOR_VERSION:-1}"
    printf '%s' "$_usage"
}

get_cpu_debug_info() {
    printf '%s|%s|%s|%s' \
        "${GLINT_CPU_DBG_PREV:-none}" \
        "${GLINT_CPU_DBG_CURR:-none}" \
        "${GLINT_CPU_DBG_DELTA:-0 0}" \
        "${GLINT_CPU_DBG_USAGE:-0}"
}

_read_thermal_zone_temp() {
    _path=$1
    _raw=$(cat "$_path" 2>/dev/null)
    if [ -n "$_raw" ] && [ "$_raw" -gt 0 ] 2>/dev/null; then
        _temp=$((_raw / 1000))
        if [ "$_temp" -ge 0 ] 2>/dev/null && [ "$_temp" -le 150 ] 2>/dev/null; then
            printf '%s' "$_temp"
            return 0
        fi
    fi
    return 1
}

_read_cpu_thermal_zone() {
    _found=0
    for _zone in /sys/class/thermal/thermal_zone*/; do
        [ -r "${_zone}temp" ] || continue
        _type=$(cat "${_zone}type" 2>/dev/null)
        case "$_type" in
            cpu-thermal|x86_pkg_temp|soc-thermal|gpu-thermal|bcm2835_thermal|\
            acpitz|k10temp|coretemp|pch_*)
                if _read_thermal_zone_temp "${_zone}temp"; then
                    return 0
                fi
                ;;
        esac
    done
    for _zone in /sys/class/thermal/thermal_zone*/; do
        [ -r "${_zone}temp" ] || continue
        if _read_thermal_zone_temp "${_zone}temp"; then
            return 0
        fi
    done
    return 1
}

_read_cpu_hwmon_temp() {
    for _hwmon in /sys/class/hwmon/hwmon*/; do
        [ -d "$_hwmon" ] || continue
        _name=$(cat "${_hwmon}name" 2>/dev/null)
        case "$_name" in
            cpu_thermal|k10temp|coretemp|pch_*|acpitz|nvme|soc_thermal|bcm2835)
                ;;
            *)
                continue
                ;;
        esac
        for _input in "${_hwmon}"temp*_input; do
            [ -r "$_input" ] || continue
            _raw=$(cat "$_input" 2>/dev/null)
            if [ -n "$_raw" ] && [ "$_raw" -gt 0 ] 2>/dev/null; then
                _temp=$((_raw / 1000))
                if [ "$_temp" -ge 0 ] 2>/dev/null && [ "$_temp" -le 150 ] 2>/dev/null; then
                    printf '%s' "$_temp"
                    return 0
                fi
            fi
        done
    done
    return 1
}

_read_cpu_vcgencmd_temp() {
    command -v vcgencmd >/dev/null 2>&1 || return 1
    glint_cmd_inc
    _out=$(vcgencmd measure_temp 2>/dev/null)
    _temp=$(printf '%s' "$_out" | sed -n 's/^temp=\([0-9.]*\).*/\1/p')
    [ -n "$_temp" ] || return 1
    _temp=$(printf '%s' "$_temp" | awk '{ print int($1 + 0.5) }')
    if [ "$_temp" -ge 0 ] 2>/dev/null && [ "$_temp" -le 150 ] 2>/dev/null; then
        printf '%s' "$_temp"
        return 0
    fi
    return 1
}

_read_cpu_sensors_temp() {
    command -v sensors >/dev/null 2>&1 || return 1
    glint_cmd_inc
    _temp=$(sensors 2>/dev/null | awk '
        /^(Core|Package|Tdie|Tctl|temp|CPU|soc|gpu)/ {
            for (i = 1; i <= NF; i++) {
                if ($i ~ /^[+]?[0-9]+\.[0-9]+°C$/) {
                    gsub(/[^0-9.]/, "", $i)
                    print int($i + 0.5)
                    exit
                }
            }
        }
    ')
    if [ -n "$_temp" ] && [ "$_temp" -ge 0 ] 2>/dev/null \
        && [ "$_temp" -le 150 ] 2>/dev/null; then
        printf '%s' "$_temp"
        return 0
    fi
    return 1
}

_read_cpu_thermal_temp() {
    if _read_cpu_thermal_zone; then
        return 0
    fi
    if _read_cpu_hwmon_temp; then
        return 0
    fi
    if _read_cpu_vcgencmd_temp; then
        return 0
    fi
    if _read_cpu_sensors_temp; then
        return 0
    fi
    return 1
}

_update_cpu_temp_range() {
    _temp=$1
    _file="${GLINT_CACHE}/cpu_temp_range"
    _boot_id=$(_get_boot_id)
    _stored_boot=""
    _min=-1
    _max=-1

    if [ "$_temp" -lt 0 ] 2>/dev/null || [ "$_temp" -gt 150 ] 2>/dev/null; then
        return
    fi

    if [ -r "$_file" ]; then
        read -r _stored_boot _min _max < "$_file" || true
    fi

    if [ -n "$_boot_id" ] && [ "$_stored_boot" != "$_boot_id" ]; then
        _min=-1
        _max=-1
    fi

    if [ "$_min" -lt 0 ] 2>/dev/null || [ "$_temp" -lt "$_min" ] 2>/dev/null; then
        _min=$_temp
    fi
    if [ "$_max" -lt 0 ] 2>/dev/null || [ "$_temp" -gt "$_max" ] 2>/dev/null; then
        _max=$_temp
    fi

    printf '%s %s %s\n' "$_boot_id" "$_min" "$_max" > "${_file}.tmp" 2>/dev/null \
        && mv "${_file}.tmp" "$_file" 2>/dev/null
}

_read_cpu_temp_range() {
    _file="${GLINT_CACHE}/cpu_temp_range"
    _boot_id=$(_get_boot_id)
    _stored_boot=""
    _min=-1
    _max=-1

    if [ -r "$_file" ]; then
        read -r _stored_boot _min _max < "$_file" || true
    fi

    if [ -n "$_boot_id" ] && [ "$_stored_boot" != "$_boot_id" ]; then
        _min=-1
        _max=-1
    fi

    if [ "$_min" -lt 0 ] 2>/dev/null || [ "$_min" -gt 150 ] 2>/dev/null; then
        _min=-1
    fi
    if [ "$_max" -lt 0 ] 2>/dev/null || [ "$_max" -gt 150 ] 2>/dev/null; then
        _max=-1
    fi

    printf '%s|%s' "$_min" "$_max"
}

get_cpu_temperature() {
    if cache_valid cpu_temp 10; then
        _cached=$(cache_body cpu_temp)
        printf '%s' "$_cached"
        return
    fi
    if _temp=$(_read_cpu_thermal_temp); then
        cache_write cpu_temp "$_temp" 10 "${COLLECTOR_VERSION:-1}"
        printf '%s' "$_temp"
        return
    fi
    cache_write cpu_temp '-1' 10 "${COLLECTOR_VERSION:-1}"
    printf '%s' '-1'
}

_freq_from_cpufreq() {
    if [ -r /sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq ]; then
        _hz=$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq 2>/dev/null)
        if [ -n "$_hz" ] && [ "$_hz" -gt 0 ] 2>/dev/null; then
            printf '%s' $((_hz / 1000))
            return 0
        fi
    fi
    return 1
}

_freq_from_cpuinfo() {
    if [ ! -r /proc/cpuinfo ]; then
        return 1
    fi
    _mhz=$(awk -F: '/cpu MHz/ { print int($2 + 0.5); exit }' /proc/cpuinfo 2>/dev/null)
    if [ -n "$_mhz" ] && [ "$_mhz" -gt 0 ] 2>/dev/null; then
        printf '%s' "$_mhz"
        return 0
    fi
    _mhz=$(awk -F: '/BogoMIPS/ { print int($2 + 0.5); exit }' /proc/cpuinfo 2>/dev/null)
    if [ -n "$_mhz" ] && [ "$_mhz" -gt 0 ] 2>/dev/null; then
        printf '%s' "$_mhz"
        return 0
    fi
    return 1
}

_freq_from_lscpu() {
    command -v lscpu >/dev/null 2>&1 || return 1
    glint_cmd_inc
    _mhz=$(lscpu 2>/dev/null | awk '/CPU MHz/ { print int($3 + 0.5); exit }')
    if [ -n "$_mhz" ] && [ "$_mhz" -gt 0 ] 2>/dev/null; then
        printf '%s' "$_mhz"
        return 0
    fi
    _mhz=$(lscpu 2>/dev/null | awk '/CPU max MHz/ { print int($4 + 0.5); exit }')
    if [ -n "$_mhz" ] && [ "$_mhz" -gt 0 ] 2>/dev/null; then
        printf '%s' "$_mhz"
        return 0
    fi
    return 1
}

get_cpu_frequency_mhz() {
    if _freq_from_cpufreq; then
        return
    fi
    if _freq_from_cpuinfo; then
        return
    fi
    if _freq_from_lscpu; then
        return
    fi
    printf '%s' '-1'
}

_format_cpu_frequency() {
    _mhz=$1
    if [ -z "$_mhz" ] || [ "$_mhz" -lt 0 ] 2>/dev/null; then
        printf 'Unavailable'
        return
    fi
    if [ "$_mhz" -ge 1000 ] 2>/dev/null; then
        _ghz=$((_mhz / 1000))
        _frac=$(( (_mhz % 1000) / 100 ))
        if [ "$_frac" -gt 0 ] 2>/dev/null; then
            printf '%s.%s GHz' "$_ghz" "$_frac"
        else
            printf '%s GHz' "$_ghz"
        fi
        return
    fi
    printf '%s MHz' "$_mhz"
}

_format_cpu_temperature() {
    _temp=$1
    if [ -z "$_temp" ] || [ "$_temp" -lt 0 ] 2>/dev/null; then
        printf 'Unavailable'
        return
    fi
    printf '%s°C' "$_temp"
}

_format_cpu_usage() {
    _usage=$(_normalize_cpu_usage "$1")
    printf '%s%%' "$_usage"
}

get_cpu_info() {
    if [ -n "${GLINT_CPU:-}" ]; then
        printf '%s' "$GLINT_CPU"
        return
    fi

    if _cached=$(cpu_cache_read_info 2>/dev/null); then
        GLINT_CPU=$_cached
        printf '%s' "$GLINT_CPU"
        return
    fi

    _model=$(get_cpu_model)
    _cores=$(get_cpu_cores)
    _usage=$(get_cpu_usage_percent)
    _freq=$(get_cpu_frequency_mhz)

    _temp=$(get_cpu_temperature)
    if [ "$_temp" -ge 0 ] 2>/dev/null; then
        _update_cpu_temp_range "$_temp"
    fi

    _range=$(_read_cpu_temp_range)
    _temp_min=$(printf '%s' "$_range" | cut -d'|' -f1)
    _temp_max=$(printf '%s' "$_range" | cut -d'|' -f2)

    GLINT_CPU="${_model}|${_cores}|${_usage}|${_temp}|${_temp_min}|${_temp_max}|${_freq}"
    cpu_cache_write_info "$GLINT_CPU"
    printf '%s' "$GLINT_CPU"
}

collect_cpu() {
    if [ -n "${GLINT_CPU:-}" ]; then
        cpu_validate "${GLINT_CPU}"
        return 0
    fi
    GLINT_CPU=$(get_cpu_info)
    cpu_validate "${GLINT_CPU}"
}
