# JSON serialization for memory (P4 lifecycle)

get_memory_json() {
    _info=$(get_memory_info)
    memory_validate "$_info"
    IFS='|' read -r _rt _ru _ra _rp _st _su _sf _sp _zt _zu _zp <<EOF
$_info
EOF
    printf '{"ram":{"total":%s,"used":%s,"available":%s,"percent":%s},"swap":{"total":%s,"used":%s,"free":%s,"percent":%s},"zram":{"total":%s,"used":%s,"percent":%s}}' \
        "$_rt" "$_ru" "$_ra" "$_rp" \
        "$_st" "$_su" "$_sf" "$_sp" \
        "$_zt" "$_zu" "$_zp"
}
