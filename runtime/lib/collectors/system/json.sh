# JSON serialization for system (P4 lifecycle)

get_system_json() {
    _info=$(get_system_info)
    system_validate "$_info"
    IFS='|' read -r _host _os _kern _arch _up _load <<EOF
$_info
EOF
    _one=$(printf '%s' "$_load" | awk '{ print $1 }')
    _five=$(printf '%s' "$_load" | awk '{ print $2 }')
    _fifteen=$(printf '%s' "$_load" | awk '{ print $3 }')
    printf '{"hostname":"%s","os":"%s","kernel":"%s","arch":"%s","uptime":%s,"load":{"1m":"%s","5m":"%s","15m":"%s"}}' \
        "$(json_escape "$_host")" \
        "$(json_escape "$_os")" \
        "$(json_escape "$_kern")" \
        "$(json_escape "$_arch")" \
        "$_up" \
        "$(json_escape "$_one")" \
        "$(json_escape "$_five")" \
        "$(json_escape "$_fifteen")"
}
