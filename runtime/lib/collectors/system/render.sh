# HTML rendering for system (P4 lifecycle)

render_system_section() {
    _info=${GLINT_SYSTEM:-}
    IFS='|' read -r _host _os _kern _arch _up _load <<EOF
$_info
EOF
    _up_fmt=$(format_uptime "${GLINT_UPTIME_SEC:-$_up}")
    printf '<section class="panel" id="system">\n'
    printf '<h2><span class="panel-icon" aria-hidden="true">◉</span> System</h2>\n'
    printf '<dl class="metrics metrics-compact">\n'
    printf '<dt>Hostname</dt><dd>%s</dd>\n' "$(html_escape "$_host")"
    _arch_fmt=$(format_architecture "$_arch")
    printf '<dt>Platform</dt><dd>%s<span class="metric-sub">Kernel %s • %s</span></dd>\n' \
        "$(html_escape "$_os")" \
        "$(html_escape "$_kern")" \
        "$(html_escape "$_arch_fmt")"
    printf '<dt>Uptime</dt><dd>%s</dd>\n' "$(html_escape "$_up_fmt")"
    printf '<dt>Load average</dt><dd>%s</dd>\n' "$(html_escape "$_load")"
    printf '</dl>\n</section>\n'
}
