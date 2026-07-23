# HTML rendering for memory (P4 lifecycle)

render_memory_metric() {
    _label=$1
    _value=$2
    _bold=$3
    if [ "$_bold" = "1" ]; then
        printf '<dt>%s</dt><dd class="metric-bold">%s</dd>\n' \
            "$(html_escape "$_label")" "$(html_escape "$_value")"
        return
    fi
    printf '<dt>%s</dt><dd>%s</dd>\n' \
        "$(html_escape "$_label")" "$(html_escape "$_value")"
}

render_memory_bar() {
    _pct=$1
    _warn=$2
    _crit=$3
    if [ -z "$_pct" ] || [ "$_pct" -lt 0 ] 2>/dev/null; then
        return
    fi
    _class=$(_bar_class_for_percent "$_pct" "$_warn" "$_crit")
    printf '<div class="bar"><div class="%s bar-animate" style="width:%s%%"></div></div>\n' \
        "$_class" "$_pct"
}

render_memory_section() {
    _info=${GLINT_MEM:-}
    IFS='|' read -r _rt _ru _ra _rp _st _su _sf _sp _zt _zu _zp <<EOF
$_info
EOF

    printf '<section class="panel" id="memory">\n'
    printf '<h2><span class="panel-icon" aria-hidden="true">▦</span> Memory</h2>\n'
    printf '<dl class="metrics">\n'

    render_memory_metric "Total" "$(format_bytes "$_rt")" 1
    render_memory_metric "Used" \
        "$(format_bytes "$_ru") ($(_format_memory_percent "$_rp"))" 1
    render_memory_metric "Available" "$(format_bytes "$_ra")"

    if [ "$_st" -gt 0 ] 2>/dev/null; then
        render_memory_metric "Swap Total" "$(format_bytes "$_st")"
        render_memory_metric "Swap Used" \
            "$(format_bytes "$_su") ($(_format_memory_percent "$_sp"))"
        render_memory_metric "Swap Free" "$(format_bytes "$_sf")"
    else
        render_memory_metric "Swap" "Not available"
    fi

    if [ "$_zt" -gt 0 ] 2>/dev/null; then
        render_memory_metric "ZRAM Total" "$(format_bytes "$_zt")"
        render_memory_metric "ZRAM Used" \
            "$(format_bytes "$_zu") ($(_format_memory_percent "$_zp"))"
    else
        render_memory_metric "ZRAM" "Not available"
    fi

    printf '</dl>\n'
    render_memory_bar "$_rp" "${MEM_WARN:-85}" "${MEM_CRIT:-95}"
    printf '</section>\n'
}
