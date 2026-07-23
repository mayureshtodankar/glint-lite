# Glint Lite Internal Release Audit — report generation (POSIX sh)

audit_write_metadata_text() {
    printf 'Audit Metadata\n'
    printf '%s\n' '--------------'
    while IFS='|' read -r _key _val; do
        [ -n "$_key" ] || continue
        printf '%s: %s\n' "$_key" "$_val"
    done < "$AUDIT_META"
    printf '\n'
}

audit_write_developer_snapshot_text() {
    if ! grep -q '^Developer Snapshot|' "$AUDIT_STATS" 2>/dev/null; then
        return 0
    fi
    printf 'Glint Lite Developer Snapshot\n'
    printf '%s\n' '-----------------------------'
    awk -F'|' '$1 ~ /^Developer / { printf "%-22s %s\n", $1, $2 }' "$AUDIT_STATS"
    printf '\n'
}

audit_write_external_commands_text() {
    if ! grep -q '^External Commands|' "$AUDIT_STATS" 2>/dev/null; then
        return 0
    fi
    printf 'External Commands\n'
    printf '%s\n' '-----------------'
    awk -F'|' '$1 == "External Commands" { print $2 }' "$AUDIT_STATS" | tr ';' '\n' | sed '/^[[:space:]]*$/d'
    printf '\n'
}

audit_print_console_summary() {
    _score=$(audit_score "$AUDIT_CHECK_TOTAL" "$AUDIT_PASS_COUNT" "$AUDIT_WARN_COUNT")
    _readiness=$(audit_readiness_label "$AUDIT_FAIL_COUNT" "$AUDIT_WARN_COUNT")
    _stars=$(audit_confidence_stars "$_score" "$AUDIT_FAIL_COUNT")

    printf '\n'
    printf '====================================================\n'
    printf 'Summary\n\n'
    printf 'PASS : %s\n' "$AUDIT_PASS_COUNT"
    printf 'WARN : %s\n' "$AUDIT_WARN_COUNT"
    printf 'FAIL : %s\n' "$AUDIT_FAIL_COUNT"
    printf '\nOverall\n'
    printf '%s / 100\n' "$_score"
    printf 'Release Confidence\n'
    printf '%s\n' "$_stars"
    printf '%s\n' "$_readiness"
    printf 'Duration: %ss\n' "$(audit_meta_value 'Duration (seconds)' '?')"
    printf '====================================================\n'
}

audit_write_text_report() {
    _out=$1
    _score=$(audit_score "$AUDIT_CHECK_TOTAL" "$AUDIT_PASS_COUNT" "$AUDIT_WARN_COUNT")
    _readiness=$(audit_readiness_label "$AUDIT_FAIL_COUNT" "$AUDIT_WARN_COUNT")
    _stars=$(audit_confidence_stars "$_score" "$AUDIT_FAIL_COUNT")

    {
        printf '====================================================\n'
        printf 'Glint Lite Internal Release Audit\n'
        audit_print_metadata_header
        printf '====================================================\n\n'

        audit_write_metadata_text
        audit_write_developer_snapshot_text

        awk -F'|' '
            $1 == "CHECK" {
                status = $3
                name = $2
                if (status == "PASS") pad = "PASS "
                else if (status == "WARN") pad = "WARN "
                else if (status == "FAIL") pad = "FAIL "
                else pad = status
                printf "%s  %s\n", pad, name
            }
        ' "$AUDIT_RESULTS"

        printf '\n====================================================\n'
        printf 'Summary\n\n'
        printf 'PASS : %s\n' "$AUDIT_PASS_COUNT"
        printf 'WARN : %s\n' "$AUDIT_WARN_COUNT"
        printf 'FAIL : %s\n' "$AUDIT_FAIL_COUNT"
        printf '\nOverall\n'
        printf '%s / 100\n' "$_score"
        printf 'Release Confidence\n'
        printf '%s\n' "$_stars"
        printf '%s\n' "$_readiness"
        printf '====================================================\n\n'

        printf 'Check Details\n'
        printf '%s\n\n' '-------------'

        awk -F'|' '
            $1 == "DETAIL" {
                key = $2
                details[key] = details[key] sprintf("  - [%s] %s\n", $3, $4)
            }
            $1 == "CHECK" {
                printf "[%s] %s\n", $3, $2
                if ($2 in details) {
                    printf "%s", details[$2]
                }
                printf "\n"
            }
        ' "$AUDIT_RESULTS"

        audit_write_external_commands_text

        if [ -s "$AUDIT_STATS" ]; then
            printf 'Statistics\n'
            printf '%s\n' '----------'
            while IFS='|' read -r _key _val; do
                [ -n "$_key" ] || continue
                case "$_key" in
                    Developer*) continue ;;
                    External\ Commands) continue ;;
                esac
                printf '%s: %s\n' "$_key" "$_val"
            done < "$AUDIT_STATS"
        fi
    } > "$_out"
}

audit_write_json_report() {
    _out=$1
    _score=$(audit_score "$AUDIT_CHECK_TOTAL" "$AUDIT_PASS_COUNT" "$AUDIT_WARN_COUNT")
    _readiness=$(audit_readiness_label "$AUDIT_FAIL_COUNT" "$AUDIT_WARN_COUNT")
    _stars=$(audit_confidence_stars "$_score" "$AUDIT_FAIL_COUNT")

    {
        printf '{\n'
        printf '  "timestamp": "%s",\n' "$AUDIT_TS"
        printf '  "audit_tool_version": "%s",\n' "$(audit_html_escape "$AUDIT_TOOL_VERSION")"
        printf '  "project_version": "%s",\n' "$(audit_html_escape "$AUDIT_VERSION")"
        printf '  "mode": "%s",\n' "$(audit_html_escape "$AUDIT_MODE")"
        printf '  "metadata": {\n'
        _mi=0
        while IFS='|' read -r _mk _mv; do
            [ -n "$_mk" ] || continue
            if [ "$_mi" -gt 0 ]; then
                printf ',\n'
            fi
            _mi=$((_mi + 1))
            printf '    "%s": "%s"' "$(audit_html_escape "$_mk")" "$(audit_html_escape "$_mv")"
        done < "$AUDIT_META"
        printf '\n  },\n'
        printf '  "summary": {\n'
        printf '    "pass": %s,\n' "$AUDIT_PASS_COUNT"
        printf '    "warn": %s,\n' "$AUDIT_WARN_COUNT"
        printf '    "fail": %s,\n' "$AUDIT_FAIL_COUNT"
        printf '    "total_checks": %s,\n' "$AUDIT_CHECK_TOTAL"
        printf '    "score": %s,\n' "$_score"
        printf '    "confidence_stars": "%s",\n' "$(audit_html_escape "$_stars")"
        printf '    "readiness": "%s"\n' "$(audit_html_escape "$_readiness")"
        printf '  },\n'
        printf '  "checks": [\n'

        _ci=0
        while IFS='|' read -r _type _name _status _rest; do
            [ "$_type" = "CHECK" ] || continue
            if [ "$_ci" -gt 0 ]; then
                printf ',\n'
            fi
            _ci=$((_ci + 1))
            printf '    {\n'
            printf '      "name": "%s",\n' "$(audit_html_escape "$_name")"
            printf '      "status": "%s",\n' "$_status"
            printf '      "details": [\n'

            _di=0
            while IFS='|' read -r _dt _dn _ds _dm; do
                [ "$_dt" = "DETAIL" ] || continue
                [ "$_dn" = "$_name" ] || continue
                if [ "$_di" -gt 0 ]; then
                    printf ',\n'
                fi
                _di=$((_di + 1))
                printf '        {"status": "%s", "message": "%s"}' "$_ds" "$(audit_html_escape "$_dm")"
            done < "$AUDIT_RESULTS"
            printf '\n      ]\n'
            printf '    }'
        done < "$AUDIT_RESULTS"
        printf '\n  ],\n'

        printf '  "statistics": {\n'
        _si=0
        while IFS='|' read -r _sk _sv; do
            [ -n "$_sk" ] || continue
            if [ "$_si" -gt 0 ]; then
                printf ',\n'
            fi
            _si=$((_si + 1))
            printf '    "%s": "%s"' "$(audit_html_escape "$_sk")" "$(audit_html_escape "$_sv")"
        done < "$AUDIT_STATS"
        printf '\n  }\n'
        printf '}\n'
    } > "$_out"
}

audit_write_html_report() {
    _out=$1
    _score=$(audit_score "$AUDIT_CHECK_TOTAL" "$AUDIT_PASS_COUNT" "$AUDIT_WARN_COUNT")
    _readiness=$(audit_readiness_label "$AUDIT_FAIL_COUNT" "$AUDIT_WARN_COUNT")
    _stars=$(audit_confidence_stars "$_score" "$AUDIT_FAIL_COUNT")
    _readiness_class="ok"
    if [ "$AUDIT_FAIL_COUNT" -gt 0 ] 2>/dev/null; then
        _readiness_class="fail"
    elif [ "$AUDIT_WARN_COUNT" -gt 0 ] 2>/dev/null; then
        _readiness_class="warn"
    fi

    {
        printf '<!DOCTYPE html>\n<html lang="en">\n<head>\n'
        printf '<meta charset="utf-8">\n'
        printf '<meta name="viewport" content="width=device-width, initial-scale=1">\n'
        printf '<title>Glint Lite Release Audit — %s</title>\n' "$(audit_html_escape "$AUDIT_TS")"
        printf '<style>\n'
        printf 'body{font-family:system-ui,-apple-system,Segoe UI,sans-serif;margin:0;padding:1.5rem;background:#f5f7fa;color:#111827;line-height:1.5}\n'
        printf 'main{max-width:960px;margin:0 auto}\n'
        printf 'h1,h2,h3{margin:0 0 .5rem}\n'
        printf '.card{background:#fff;border:1px solid #e2e8f0;border-radius:8px;padding:1rem 1.25rem;margin-bottom:1rem}\n'
        printf '.meta{color:#6b7280;font-size:.92rem}\n'
        printf '.summary-grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(120px,1fr));gap:.75rem;margin-top:.75rem}\n'
        printf '.stat{padding:.75rem;border-radius:6px;background:#f8fafc;border:1px solid #e2e8f0}\n'
        printf '.stat strong{display:block;font-size:1.4rem}\n'
        printf '.badge{display:inline-block;padding:.15rem .55rem;border-radius:999px;font-size:.78rem;font-weight:700;letter-spacing:.03em}\n'
        printf '.badge.pass{background:#dcfce7;color:#166534}\n'
        printf '.badge.warn{background:#fef3c7;color:#92400e}\n'
        printf '.badge.fail{background:#fee2e2;color:#991b1b}\n'
        printf '.check{margin:.75rem 0;padding-top:.75rem;border-top:1px solid #e2e8f0}\n'
        printf '.check:first-child{border-top:0;padding-top:0}\n'
        printf '.details{margin:.35rem 0 0 1rem;color:#374151;font-size:.92rem}\n'
        printf '.details li{margin:.2rem 0}\n'
        printf '.readiness{font-size:1.1rem;font-weight:700;margin-top:.5rem}\n'
        printf '.readiness.ok{color:#166534}\n'
        printf '.readiness.warn{color:#92400e}\n'
        printf '.readiness.fail{color:#991b1b}\n'
        printf '.stars{font-size:1.25rem;letter-spacing:.12em;margin:.35rem 0}\n'
        printf 'table.stats{width:100%%;border-collapse:collapse;font-size:.92rem}\n'
        printf 'table.stats th,table.stats td{text-align:left;padding:.45rem .35rem;border-bottom:1px solid #e2e8f0}\n'
        printf 'table.stats th{width:38%%;color:#6b7280;font-weight:600}\n'
        printf 'pre.cmds{margin:0;font-size:.85rem;white-space:pre-wrap}\n'
        printf '</style>\n</head>\n<body>\n<main>\n'

        printf '<div class="card">\n'
        printf '<h1>Glint Lite Internal Release Audit</h1>\n'
        printf '<table class="stats"><tbody>\n'
        while IFS='|' read -r _mk _mv; do
            [ -n "$_mk" ] || continue
            printf '<tr><th>%s</th><td>%s</td></tr>\n' \
                "$(audit_html_escape "$_mk")" "$(audit_html_escape "$_mv")"
        done < "$AUDIT_META"
        printf '</tbody></table>\n</div>\n'

        printf '<div class="card">\n'
        printf '<h2>Summary</h2>\n'
        printf '<div class="summary-grid">\n'
        printf '<div class="stat"><strong>%s</strong>PASS</div>\n' "$AUDIT_PASS_COUNT"
        printf '<div class="stat"><strong>%s</strong>WARN</div>\n' "$AUDIT_WARN_COUNT"
        printf '<div class="stat"><strong>%s</strong>FAIL</div>\n' "$AUDIT_FAIL_COUNT"
        printf '<div class="stat"><strong>%s / 100</strong>Score</div>\n' "$_score"
        printf '</div>\n'
        printf '<p class="stars">%s</p>\n' "$(audit_html_escape "$_stars")"
        printf '<p class="readiness %s">%s</p>\n' "$_readiness_class" "$(audit_html_escape "$_readiness")"
        printf '</div>\n'

        if grep -q '^Developer ' "$AUDIT_STATS" 2>/dev/null; then
            printf '<div class="card">\n'
            printf '<h2>Developer Snapshot</h2>\n'
            printf '<table class="stats"><tbody>\n'
            while IFS='|' read -r _sk _sv; do
                case "$_sk" in
                    Developer*)
                        printf '<tr><th>%s</th><td>%s</td></tr>\n' \
                            "$(audit_html_escape "$_sk")" "$(audit_html_escape "$_sv")"
                        ;;
                esac
            done < "$AUDIT_STATS"
            printf '</tbody></table>\n</div>\n'
        fi

        printf '<div class="card">\n'
        printf '<h2>Checks</h2>\n'

        while IFS='|' read -r _type _name _status _rest; do
            [ "$_type" = "CHECK" ] || continue
            _badge_class=$(printf '%s' "$_status" | tr '[:upper:]' '[:lower:]')
            printf '<div class="check">\n'
            printf '<h3><span class="badge %s">%s</span> %s</h3>\n' \
                "$_badge_class" "$_status" "$(audit_html_escape "$_name")"
            printf '<ul class="details">\n'
            while IFS='|' read -r _dt _dn _ds _dm; do
                [ "$_dt" = "DETAIL" ] || continue
                [ "$_dn" = "$_name" ] || continue
                printf '<li><span class="badge %s">%s</span> %s</li>\n' \
                    "$(printf '%s' "$_ds" | tr '[:upper:]' '[:lower:]')" \
                    "$_ds" \
                    "$(audit_html_escape "$_dm")"
            done < "$AUDIT_RESULTS"
            printf '</ul>\n</div>\n'
        done < "$AUDIT_RESULTS"
        printf '</div>\n'

        if grep -q '^External Commands|' "$AUDIT_STATS" 2>/dev/null; then
            printf '<div class="card">\n'
            printf '<h2>External Commands</h2>\n'
            printf '<pre class="cmds">'
            awk -F'|' '$1 == "External Commands" { print $2 }' "$AUDIT_STATS" \
                | tr ';' '\n' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//;/^$/d'
            printf '</pre>\n</div>\n'
        fi

        if [ -s "$AUDIT_STATS" ]; then
            printf '<div class="card">\n'
            printf '<h2>Statistics</h2>\n'
            printf '<table class="stats"><tbody>\n'
            while IFS='|' read -r _sk _sv; do
                [ -n "$_sk" ] || continue
                case "$_sk" in
                    Developer*|External\ Commands) continue ;;
                esac
                printf '<tr><th>%s</th><td>%s</td></tr>\n' \
                    "$(audit_html_escape "$_sk")" "$(audit_html_escape "$_sv")"
            done < "$AUDIT_STATS"
            printf '</tbody></table>\n</div>\n'
        fi

        printf '<p class="meta">Internal developer audit report. Not part of the Glint Lite runtime product.</p>\n'
        printf '</main>\n</body>\n</html>\n'
    } > "$_out"
}
