# HTML rendering for services (P4 lifecycle)

render_services_section() {
    _run_count=0
    _stop_count=0
    _fail_count=0
    while IFS='|' read -r _svc _status; do
        [ -z "$_svc" ] && continue
        case "$_status" in
            running) _run_count=$((_run_count + 1)) ;;
            stopped) _stop_count=$((_stop_count + 1)) ;;
            failed) _fail_count=$((_fail_count + 1)) ;;
        esac
    done <<EOF
${GLINT_SERVICE_DATA:-}
EOF

    printf '<section class="panel" id="services">\n'
    printf '<h2><span class="panel-icon" aria-hidden="true">◫</span> Services</h2>\n'
    if [ "${_run_count:-0}" -gt 0 ] 2>/dev/null \
        || [ "${_stop_count:-0}" -gt 0 ] 2>/dev/null \
        || [ "${_fail_count:-0}" -gt 0 ] 2>/dev/null; then
        printf '<p class="service-summary">'
        printf '<span class="summary-item summary-ok">✓ %s Running</span> ' \
            "${_run_count:-0}"
        printf '<span class="summary-item summary-warn">○ %s Stopped</span> ' \
            "${_stop_count:-0}"
        printf '<span class="summary-item summary-critical">✕ %s Failed</span>' \
            "${_fail_count:-0}"
        printf '</p>\n'
    fi
    printf '<table class="data">\n'
    printf '<thead><tr><th>Service</th><th>Status</th></tr></thead>\n'
    printf '<tbody>\n'

    _found=0
    while IFS='|' read -r _svc _status; do
        [ -z "$_svc" ] && continue
        _found=1
        _class=$(_status_css_class "$_status")
        _label=$(_service_state_text "$_status")
        printf '<tr><td>%s</td><td class="%s">%s%s</td></tr>\n' \
            "$(html_escape "$_svc")" "$_class" \
            "$(_service_status_indicator "$_status")" \
            "$(html_escape "$_label")"
    done <<EOF
${GLINT_SERVICE_DATA:-}
EOF

    if [ "$_found" -eq 0 ]; then
        if [ -z "${MONITOR_SERVICES:-}" ] \
            && [ "${AUTO_DETECT_SERVICES:-1}" = "0" ]; then
            printf '<tr><td colspan="2">No services configured</td></tr>\n'
        else
            printf '<tr><td colspan="2">No services detected</td></tr>\n'
        fi
    fi

    printf '</tbody></table>\n</section>\n'
}
