# JSON serialization for network (P4 lifecycle)

get_network_json() {
    collect_network
    IFS='|' read -r _host _primary _ip _gateway _dns <<EOF
${GLINT_NET_SUMMARY:-}
EOF

    printf '{"hostname":"%s","primary_interface":"%s","ip":"%s","gateway":"%s","dns":"%s","interfaces":[' \
        "$(json_escape "$_host")" \
        "$(json_escape "$_primary")" \
        "$(json_escape "$_ip")" \
        "$(json_escape "$_gateway")" \
        "$(json_escape "$_dns")"

    _first=1
    while IFS='|' read -r _if _rx _tx _ifip; do
        [ -z "$_if" ] && continue
        if [ "$_first" -eq 1 ]; then
            _first=0
        else
            printf ','
        fi
        if [ "$_ifip" = "-" ] || [ -z "$_ifip" ]; then
            _ifip=""
        fi
        printf '{"name":"%s","ip":"%s","rx":%s,"tx":%s}' \
            "$(json_escape "$_if")" \
            "$(json_escape "$_ifip")" \
            "$_rx" "$_tx"
    done <<EOF
${GLINT_NET_IFACES:-}
EOF

    printf ']}'
}
