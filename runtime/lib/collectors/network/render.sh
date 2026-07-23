# HTML rendering for network (P4 lifecycle)

render_network_section() {
    _summary=${GLINT_NET_SUMMARY:-}
    _parse_net_summary "$_summary"

    printf '<section class="panel" id="network">\n'
    printf '<h2><span class="panel-icon" aria-hidden="true">⬡</span> Network</h2>\n'
    printf '<dl class="metrics">\n'
    printf '<dt>Hostname</dt><dd>%s</dd>\n' "$(html_escape "${GLINT_NET_HOST:-Unknown}")"
    printf '<dt>IP address</dt><dd>%s</dd>\n' "$(html_escape "${GLINT_NET_IP:-Unknown}")"
    printf '<dt>Gateway</dt><dd>%s</dd>\n' "$(html_escape "${GLINT_NET_GATEWAY:-Unknown}")"
    printf '<dt>DNS</dt><dd>%s</dd>\n' "$(html_escape "${GLINT_NET_DNS:-Unknown}")"
    printf '<dt>MAC address</dt><dd>%s</dd>\n' "$(html_escape "${GLINT_NET_MAC:-Unknown}")"
    printf '<dt>Interface</dt><dd>%s</dd>\n' "$(html_escape "${GLINT_NET_PRIMARY:-Unknown}")"
    printf '<dt>Link speed</dt><dd>%s</dd>\n' "$(html_escape "${GLINT_NET_SPEED:-Unknown}")"
    _link_class=$(_link_status_class "${GLINT_NET_LINK:-Unknown}")
    printf '<dt>Link status</dt><dd class="status-%s">%s</dd>\n' \
        "$_link_class" "$(html_escape "${GLINT_NET_LINK:-Unknown}")"
    if [ -n "${GLINT_NET_RSSI:-}" ]; then
        printf '<dt>Signal</dt><dd>%s</dd>\n' "$(html_escape "$GLINT_NET_RSSI")"
    fi
    printf '</dl>\n'

    printf '<table class="data">\n'
    printf '<thead><tr><th>Interface</th><th>IP</th><th>RX</th><th>TX</th></tr></thead>\n'
    printf '<tbody>\n'

    _found=0
    while IFS='|' read -r _if _rx _tx _ifip; do
        [ -z "$_if" ] && continue
        _found=1
        printf '<tr><td>%s</td><td>%s</td><td>%s</td><td>%s</td></tr>\n' \
            "$(html_escape "$_if")" \
            "$(html_escape "$(_format_iface_ip "$_ifip")")" \
            "$(html_escape "$(format_bytes "$_rx")")" \
            "$(html_escape "$(format_bytes "$_tx")")"
    done <<EOF
${GLINT_NET_IFACES:-}
EOF

    if [ "$_found" -eq 0 ]; then
        printf '<tr><td colspan="4">No active interfaces</td></tr>\n'
    fi

    printf '</tbody></table>\n</section>\n'
}
