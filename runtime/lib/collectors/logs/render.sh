# HTML rendering for logs/activity (P4 lifecycle)

render_activity_section() {
    _rows=$(get_recent_activity 10)
    _count=0
    if [ -n "$_rows" ]; then
        _count=$(printf '%s\n' "$_rows" | grep -c . 2>/dev/null || printf '0')
    fi

    printf '<details class="panel activity-panel" id="activity">\n'
    printf '<summary class="activity-summary">'
    printf '<span class="panel-icon" aria-hidden="true">☰</span> Activity (%s)' "$_count"
    printf '</summary>\n'
    printf '<ul class="activity-list">\n'

    if [ -z "$_rows" ]; then
        printf '<li class="activity-item activity-empty">No recent activity</li>\n'
    else
        printf '%s' "$_rows" | while IFS='|' read -r _type _ts _msg; do
            [ -z "$_type" ] && continue
            _label=$(_format_activity_category "$_type")
            _css=$(printf '%s' "$_type" | tr '[:upper:]' '[:lower:]')
            printf '<li class="activity-item activity-%s">\n' "$(html_escape "$_css")"
            printf '<span class="activity-type">%s</span>\n' "$(html_escape "$_label")"
            printf '<span class="activity-time">%s</span>\n' "$(html_escape "$_ts")"
            printf '<span class="activity-msg">%s</span>\n' "$(html_escape "$_msg")"
            printf '</li>\n'
        done
    fi

    printf '</ul>\n</details>\n'
}
