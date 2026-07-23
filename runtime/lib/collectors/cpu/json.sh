# JSON serialization for cpu (P4 lifecycle)

get_cpu_json() {
    _info=$(get_cpu_info)
    cpu_validate "$_info"
    IFS='|' read -r _model _cores _usage _temp _tmin _tmax _freq <<EOF
$_info
EOF
    _usage=$(_normalize_cpu_usage "$_usage")
    printf '{"model":"%s","cores":%s,"usage":%s,"temperature":%s,"temperature_min":%s,"temperature_max":%s,"frequency_mhz":%s}' \
        "$(json_escape "$_model")" \
        "$_cores" \
        "$_usage" \
        "$_temp" \
        "$_tmin" \
        "$_tmax" \
        "$_freq"
}
