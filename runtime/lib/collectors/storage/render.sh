# HTML rendering for storage (P4 lifecycle)

_storage_use_class() {
    _pct=$1
    if [ "$_pct" -ge "${DISK_CRIT:-95}" ] 2>/dev/null; then
        printf 'use-critical'
    elif [ "$_pct" -ge "${DISK_WARN:-85}" ] 2>/dev/null; then
        printf 'use-warning'
    else
        printf 'use-ok'
    fi
}

render_storage_section() {
    printf '<section class="panel" id="storage">\n'
    printf '<h2><span class="panel-icon" aria-hidden="true">▣</span> Storage</h2>\n'
    printf '<table class="data data-numeric">\n'
    printf '<thead><tr><th>Mount</th><th class="num">Used</th><th class="num">Available</th><th class="num">Use</th><th>Mode</th></tr></thead>\n'
    printf '<tbody>\n'

    _found=0
    while IFS='|' read -r _mp _used _avail _pct _ro; do
        [ -z "$_mp" ] && continue
        _found=1
        _used_b=$((_used * 1024))
        _avail_b=$((_avail * 1024))
        _mode=$(_format_storage_mode "$_ro")
        _mode_class="mode-rw"
        if [ "$_ro" -eq 1 ] 2>/dev/null; then
            _mode_class="mode-ro"
        fi
        _use_class=$(_storage_use_class "$_pct")
        printf '<tr><td>%s</td><td class="num">%s</td><td class="num">%s</td><td class="num %s">%s%%</td><td class="%s">%s</td></tr>\n' \
            "$(html_escape "$_mp")" \
            "$(html_escape "$(format_bytes "$_used_b")")" \
            "$(html_escape "$(format_bytes "$_avail_b")")" \
            "$_use_class" \
            "$(html_escape "$_pct")" \
            "$_mode_class" \
            "$(html_escape "$_mode")"
    done <<EOF
${GLINT_STORAGE_FS:-}
EOF

    if [ "$_found" -eq 0 ]; then
        printf '<tr><td colspan="5">No filesystems found</td></tr>\n'
    fi

    printf '</tbody></table>\n</section>\n'
}
