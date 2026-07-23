# JSON serialization for services (P4 lifecycle)

get_services_json() {
    _cgi_trace_services_state "get_services_json entry"
    services_validate "${GLINT_SERVICE_DATA:-}"
    printf '{"services":['
    _first=1
    while IFS='|' read -r _svc _status; do
        [ -z "$_svc" ] && continue
        if [ "$_first" -eq 1 ]; then
            _first=0
        else
            printf ','
        fi
        _text=$(_service_state_text "$_status")
        printf '{"name":"%s","status":"%s","label":"%s"}' \
            "$(json_escape "$_svc")" "$(json_escape "$_status")" \
            "$(json_escape "$_text")"
    done <<EOF
${GLINT_SERVICE_DATA:-}
EOF
    printf ']}'
}
