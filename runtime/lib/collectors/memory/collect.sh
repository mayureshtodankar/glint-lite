# Memory information for Glint Lite

_read_ram_swap_from_meminfo() {
    if [ ! -r /proc/meminfo ]; then
        printf '0|0|0|-1|0|0|0|-1'
        return
    fi
    awk '
        /^MemTotal:/     { mt = $2 + 0 }
        /^MemAvailable:/ { ma = $2 + 0 }
        /^MemFree:/      { mf = $2 + 0 }
        /^Cached:/       { ca = $2 + 0 }
        /^Buffers:/      { bu = $2 + 0 }
        /^SwapTotal:/    { st = $2 + 0 }
        /^SwapFree:/     { sf = $2 + 0 }
        END {
            if (ma == 0) ma = mf + ca + bu
            su = st - sf
            if (mt > 0) rp = int((mt - ma) * 100 / mt); else rp = 0
            if (st > 0) sp = int(su * 100 / st); else sp = -1
            print mt "|" ma "|" st "|" sf "|" rp "|" sp
        }
    ' /proc/meminfo 2>/dev/null
}

_read_zram_from_swaps() {
    _total_kb=0
    _used_kb=0
    _found=0

    if [ ! -r /proc/swaps ]; then
        printf '%s' '-1|-1|-1'
        return
    fi

    while read -r _dev _type _size _used _prio; do
        case "$_dev" in
            Filename) continue ;;
            /dev/zram*|zram*)
                _found=1
                _total_kb=$((_total_kb + _size))
                _used_kb=$((_used_kb + _used))
                ;;
        esac
    done <<EOF
$(awk 'NR > 1 { print $1, $2, $3, $4, $5 }' /proc/swaps 2>/dev/null)
EOF

    if [ "$_found" -eq 0 ]; then
        if [ -d /sys/block/zram0 ]; then
            _size=$(cat /sys/block/zram0/disksize 2>/dev/null)
            if [ -n "$_size" ] && [ "$_size" -gt 0 ] 2>/dev/null; then
                _total_kb=$((_size / 1024))
                if [ -r /sys/block/zram0/mm_stat ]; then
                    _used_kb=$(awk '{ print int($3 / 1024) }' \
                        /sys/block/zram0/mm_stat 2>/dev/null)
                    [ -n "$_used_kb" ] || _used_kb=0
                else
                    _used_kb=0
                fi
                _found=1
            fi
        fi
    fi

    if [ "$_found" -eq 0 ] || [ "$_total_kb" -le 0 ] 2>/dev/null; then
        printf '%s' '-1|-1|-1'
        return
    fi

    if [ "$_total_kb" -gt 0 ] 2>/dev/null; then
        _pct=$(( _used_kb * 100 / _total_kb ))
    else
        _pct=0
    fi
    printf '%s|%s|%s' $((_total_kb * 1024)) $((_used_kb * 1024)) "$_pct"
}

_format_memory_percent() {
    _pct=$1
    if [ -z "$_pct" ] || [ "$_pct" -lt 0 ] 2>/dev/null; then
        printf 'Unavailable'
        return
    fi
    printf '%s%%' "$_pct"
}

_bar_class_for_percent() {
    _pct=$1
    _warn=$2
    _crit=$3
    if [ "$_pct" -ge "$_crit" ] 2>/dev/null; then
        printf 'bar-fill bar-fill-critical'
    elif [ "$_pct" -ge "$_warn" ] 2>/dev/null; then
        printf 'bar-fill bar-fill-warning'
    else
        printf 'bar-fill'
    fi
}

get_memory_info() {
    if [ -n "${GLINT_MEM:-}" ]; then
        printf '%s' "$GLINT_MEM"
        return
    fi

    if _cached=$(memory_cache_read_info 2>/dev/null); then
        GLINT_MEM=$_cached
        printf '%s' "$GLINT_MEM"
        return
    fi

    _mem=$(_read_ram_swap_from_meminfo)
    IFS='|' read -r _mt_kb _ma_kb _st_kb _sf_kb _rp _sp <<EOF
$_mem
EOF
    _ram_total=$((_mt_kb * 1024))
    _ram_avail=$((_ma_kb * 1024))
    _ram_used=$((_ram_total - _ram_avail))
    _swap_total=$((_st_kb * 1024))
    _swap_free=$((_sf_kb * 1024))
    _swap_used=$((_swap_total - _swap_free))

    _zram=$(_read_zram_from_swaps)
    IFS='|' read -r _zr_total _zr_used _zr_pct <<EOF
$_zram
EOF

    GLINT_MEM="${_ram_total}|${_ram_used}|${_ram_avail}|${_rp}|${_swap_total}|${_swap_used}|${_swap_free}|${_sp}|${_zr_total}|${_zr_used}|${_zr_pct}"
    memory_cache_write_info "$GLINT_MEM"
    printf '%s' "$GLINT_MEM"
}

collect_memory() {
    if [ -n "${GLINT_MEM:-}" ]; then
        memory_validate "${GLINT_MEM}"
        return 0
    fi
    GLINT_MEM=$(get_memory_info)
    memory_validate "${GLINT_MEM}"
}
