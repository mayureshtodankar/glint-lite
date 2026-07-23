# HTML rendering for cpu (P4 lifecycle)

_format_cpu_display_model() {
    _model=$1
    case "$_model" in
        *ARMv6-compatible*|*ARMv7-compatible*|*ARMv8-compatible*)
            _hw=$(awk -F: '/Hardware/ { print $2; exit }' /proc/cpuinfo 2>/dev/null \
                | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
            if [ -n "$_hw" ]; then
                printf '%s' "$_hw"
                return
            fi
            ;;
    esac
    printf '%s' "$_model"
}

render_cpu_section() {
    _info=${GLINT_CPU:-}
    IFS='|' read -r _model _cores _usage _temp _tmin _tmax _freq <<EOF
$_info
EOF
    _usage=$(_normalize_cpu_usage "$_usage")
    _display_model=$(_format_cpu_display_model "$_model")
    _arch=$(format_architecture "")
    _bar_class="bar-fill"
    if [ "$_usage" -ge "${CPU_CRIT:-95}" ] 2>/dev/null; then
        _bar_class="bar-fill bar-fill-critical"
    elif [ "$_usage" -ge "${CPU_WARN:-80}" ] 2>/dev/null; then
        _bar_class="bar-fill bar-fill-warning"
    fi

    printf '<section class="panel" id="cpu">\n'
    printf '<h2><span class="panel-icon" aria-hidden="true">⚡</span> CPU</h2>\n'
    printf '<dl class="metrics">\n'
    printf '<dt>CPU</dt><dd>%s</dd>\n' "$(html_escape "$_display_model")"
    printf '<dt>Architecture</dt><dd>%s</dd>\n' "$(html_escape "$_arch")"
    printf '<dt>Cores</dt><dd>%s</dd>\n' "$(html_escape "$_cores")"
    printf '<dt>Usage</dt><dd>%s</dd>\n' \
        "$(html_escape "$(_format_cpu_usage "$_usage")")"
    printf '<dt>Frequency</dt><dd>%s</dd>\n' \
        "$(html_escape "$(_format_cpu_frequency "$_freq")")"
    printf '<dt>Temperature</dt><dd>%s</dd>\n' \
        "$(html_escape "$(_format_cpu_temperature "$_temp")")"
    printf '<dt>Min Temp</dt><dd>%s</dd>\n' \
        "$(html_escape "$(_format_cpu_temperature "$_tmin")")"
    printf '<dt>Max Temp</dt><dd>%s</dd>\n' \
        "$(html_escape "$(_format_cpu_temperature "$_tmax")")"
    printf '</dl>\n'
    printf '<div class="bar"><div class="%s bar-animate" style="width:%s%%"></div></div>\n' \
        "$_bar_class" "$_usage"
    printf '</section>\n'
}
