# JSON serialization for logs/activity (P4 lifecycle)

get_activity_json() {
    collect_logs
    printf '{"activity":['
    _first=1
    while IFS='|' read -r _type _ts _msg; do
        [ -z "$_type" ] && continue
        if [ "$_first" -eq 1 ]; then
            _first=0
        else
            printf ','
        fi
        _label=$(_format_activity_category "$_type")
        printf '{"type":"%s","label":"%s","time":"%s","message":"%s"}' \
            "$(json_escape "$_type")" \
            "$(json_escape "$_label")" \
            "$(json_escape "$_ts")" \
            "$(json_escape "$_msg")"
    done <<EOF
${GLINT_ACTIVITY_ROWS:-}
EOF
    printf ']}'
}
