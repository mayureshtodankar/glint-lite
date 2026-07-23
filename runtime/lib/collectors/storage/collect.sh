# Storage information for Glint Lite

_storage_row_count() {
    printf '%s\n' "$1" | awk -F'|' 'NF >= 4 && $1 ~ /^\// { n++ } END { print n + 0 }'
}

storage_scan_reset() {
    GLINT_STORAGE_SCAN_TOTAL=0
    GLINT_STORAGE_SCAN_FILTERED=0
    GLINT_STORAGE_SCAN_USAGE_FAIL=0
    GLINT_STORAGE_SCAN_ACCEPTED=0
    GLINT_STORAGE_SCAN_MOUNT_LINES=""
    GLINT_STORAGE_SCAN_SAMPLE_FILTER=""
    GLINT_STORAGE_SCAN_SAMPLE_USAGE=""
    GLINT_STORAGE_SCAN_PHASE=ok
}

storage_scan_summary() {
    printf 'scanned=%s accepted=%s filtered=%s usage_failed=%s' \
        "${GLINT_STORAGE_SCAN_TOTAL:-0}" \
        "${GLINT_STORAGE_SCAN_ACCEPTED:-0}" \
        "${GLINT_STORAGE_SCAN_FILTERED:-0}" \
        "${GLINT_STORAGE_SCAN_USAGE_FAIL:-0}"
    if [ -n "${GLINT_STORAGE_SCAN_MOUNT_LINES:-}" ]; then
        printf ' mount_lines=%s' "$GLINT_STORAGE_SCAN_MOUNT_LINES"
    fi
    if [ -n "${GLINT_STORAGE_SCAN_PHASE:-}" ] && [ "$GLINT_STORAGE_SCAN_PHASE" != ok ]; then
        printf ' phase=%s' "$GLINT_STORAGE_SCAN_PHASE"
    fi
    if [ -n "${GLINT_STORAGE_SCAN_SAMPLE_FILTER:-}" ]; then
        printf ' sample_filter=%s' "$GLINT_STORAGE_SCAN_SAMPLE_FILTER"
    fi
    if [ -n "${GLINT_STORAGE_SCAN_SAMPLE_USAGE:-}" ]; then
        printf ' sample_usage=%s' "$GLINT_STORAGE_SCAN_SAMPLE_USAGE"
    fi
}

_storage_ignore_fstype() {
    is_pseudo_filesystem "$1"
}

_storage_ignore_mount() {
    should_skip_mount "$1"
}

_storage_ignore_device() {
    should_skip_device "$1"
}

_storage_read_mount_opts() {
    _mount=$1
    _opts=""

    _opts=$(safe_read /proc/mounts | awk -v m="$_mount" '$2 == m { print $4; exit }')
    [ -n "$_opts" ] || return 1
    printf '%s' "$_opts"
}

_storage_ro_from_opts() {
    _opts=$1
    case "$_opts" in
        *ro,*|*,ro,*|*,ro|ro) printf '1' ;;
        *rw,*|*,rw,*|*,rw|rw) printf '0' ;;
        *) printf '-1' ;;
    esac
}

_storage_read_mounts_text() {
  _text=""

  if _text=$(safe_read /proc/mounts 2>/dev/null) && [ -n "$_text" ]; then
    printf '%s' "$_text"
    return 0
  fi
  if _text=$(safe_read /proc/self/mounts 2>/dev/null) && [ -n "$_text" ]; then
    printf '%s' "$_text"
    return 0
  fi
  return 1
}

_storage_df_parse_line() {
  _mount=$1
  _line=$2

  [ -n "$_line" ] || return 1
  awk -v m="$_mount" '
    NF >= 6 {
      use = $(NF - 1)
      gsub(/%/, "", use)
      if (m == "" || $NF == m) {
        print $(NF - 3) + 0 "|" $(NF - 2) + 0 "|" (use + 0)
        exit
      }
    }
  ' <<EOF
$_line
EOF
}

_storage_df_line() {
    _mount=$1
    _line=""
    _raw=""

    [ -n "$_mount" ] || return 1
    platform_storage_use_df || return 1
    glint_debug storage "using per-mount df for ${_mount}"
    _raw=$(safe_capture platform_df -kP "$_mount") || _raw=""
    _line=$(_storage_df_parse_line "$_mount" "$_raw")
    if [ -z "$_line" ] && [ -n "$_raw" ]; then
        _line=$(printf '%s\n' "$_raw" | awk 'NR > 1 && NF >= 6 {
            use = $(NF - 1)
            gsub(/%/, "", use)
            print $(NF - 3) + 0 "|" $(NF - 2) + 0 "|" (use + 0)
            exit
        }')
    fi
    [ -n "$_line" ] || return 1
    printf '%s' "$_line"
}

_storage_stat_line() {
    _mount=$1
    _line=""
    _awk_script='{
        total = $1 + 0
        free = $2 + 0
        bsize = $3 + 0
        if (total <= 0 || bsize <= 0) exit 1
        used_kb = int((total - free) * bsize / 1024)
        avail_kb = int(free * bsize / 1024)
        pct = int((total - free) * 100 / total)
        print used_kb "|" avail_kb "|" pct
    }'

    [ -n "$_mount" ] || return 1
    [ -d "$_mount" ] || return 1
    glint_trace storage "stat fallback for ${_mount}"
    _line=$(stat -f -c '%b %a %s' "$_mount" 2>/dev/null | awk "$_awk_script")
    if [ -z "$_line" ]; then
        _line=$(stat -c '%b %a %s' --file-system "$_mount" 2>/dev/null | awk "$_awk_script")
    fi
    [ -n "$_line" ] || return 1
    printf '%s' "$_line"
}

_storage_usage_line() {
    _mount=$1

    _line=$(_storage_df_line "$_mount" 2>/dev/null) || _line=""
    if [ -n "$_line" ]; then
        printf '%s' "$_line"
        return 0
    fi
    _storage_stat_line "$_mount"
}

_storage_collect_from_mounts() {
    _result=""
    _mounts_text=""
    _parsed_mounts=""

    storage_scan_reset
    GLINT_STORAGE_COLLECT_RESULT=""

    if ! _mounts_text=$(_storage_read_mounts_text); then
        GLINT_STORAGE_SCAN_PHASE=proc_mounts_unreadable
        return 1
    fi
    if [ -z "$_mounts_text" ]; then
        GLINT_STORAGE_SCAN_PHASE=proc_mounts_empty
        return 1
    fi

    _parsed_mounts=$(printf '%s\n' "$_mounts_text" | awk 'NF >= 4 { print $1, $2, $3, $4 }')
    GLINT_STORAGE_SCAN_MOUNT_LINES=$(printf '%s\n' "$_parsed_mounts" | sed '/^$/d' | wc -l | tr -d ' ')
    if [ "${GLINT_STORAGE_SCAN_MOUNT_LINES:-0}" -eq 0 ] 2>/dev/null; then
        GLINT_STORAGE_SCAN_PHASE=proc_mounts_parse_empty
        return 1
    fi

    glint_trace storage "using per-mount df"

    while read -r _dev _mount _fstype _rest || [ -n "${_dev:-}" ]; do
        [ -z "${_dev:-}" ] && [ -z "${_mount:-}" ] && continue
        GLINT_STORAGE_SCAN_TOTAL=$((GLINT_STORAGE_SCAN_TOTAL + 1))
        [ -z "$_mount" ] && continue
        if ! is_monitorable_filesystem "$_dev" "$_mount" "$_fstype"; then
            GLINT_STORAGE_SCAN_FILTERED=$((GLINT_STORAGE_SCAN_FILTERED + 1))
            if [ -z "${GLINT_STORAGE_SCAN_SAMPLE_FILTER:-}" ]; then
                GLINT_STORAGE_SCAN_SAMPLE_FILTER="${_mount}:${_fstype}"
            fi
            glint_trace storage "skipped mount ${_mount} (${_fstype})"
            continue
        fi

        _usage=$(_storage_usage_line "$_mount") || {
            GLINT_STORAGE_SCAN_USAGE_FAIL=$((GLINT_STORAGE_SCAN_USAGE_FAIL + 1))
            if [ -z "${GLINT_STORAGE_SCAN_SAMPLE_USAGE:-}" ]; then
                GLINT_STORAGE_SCAN_SAMPLE_USAGE="${_mount}:${_fstype}"
            fi
            glint_trace storage "usage unavailable for ${_mount}"
            continue
        }
        GLINT_STORAGE_SCAN_ACCEPTED=$((GLINT_STORAGE_SCAN_ACCEPTED + 1))
        glint_trace storage "accepted mount ${_mount} (${_fstype})"
        _used=${_usage%%|*}
        _rest=${_usage#*|}
        _avail=${_rest%%|*}
        _pct=${_rest#*|}
        _opts=$(_storage_read_mount_opts "$_mount" 2>/dev/null) || _opts=""
        _ro=$(_storage_ro_from_opts "$_opts")

        _result="${_result}${_mount}|${_used}|${_avail}|${_pct}|${_ro}
"
    done <<EOF
$_parsed_mounts
EOF

    GLINT_STORAGE_COLLECT_RESULT=$(printf '%s' "$_result" | sed '/^$/d')
    GLINT_STORAGE_FS="$GLINT_STORAGE_COLLECT_RESULT"
    if [ -n "$GLINT_STORAGE_COLLECT_RESULT" ]; then
        printf '%s\n' "$GLINT_STORAGE_COLLECT_RESULT"
        return 0
    fi
    return 1
}

get_storage_filesystems() {
    if [ "$(_storage_row_count "${GLINT_STORAGE_FS:-}")" -gt 0 ] 2>/dev/null; then
        printf '%s\n' "$GLINT_STORAGE_FS"
        return 0
    fi

    if _cached=$(storage_cache_read_fs 2>/dev/null); then
        _cached_count=$(_storage_row_count "$_cached")
        if [ "$_cached_count" -gt 0 ] 2>/dev/null; then
            GLINT_STORAGE_FS=$_cached
            glint_trace storage "cache hit count=$_cached_count"
            printf '%s\n' "$GLINT_STORAGE_FS"
            return 0
        fi
        glint_trace storage "cache hit without rows; re-collecting"
    elif type storage_cache_read_fs_relaxed >/dev/null 2>&1 \
        && _cached=$(storage_cache_read_fs_relaxed 2>/dev/null); then
        _cached_count=$(_storage_row_count "$_cached")
        if [ "$_cached_count" -gt 0 ] 2>/dev/null; then
            GLINT_STORAGE_FS=$_cached
            glint_trace storage "relaxed cache hit count=$_cached_count"
            printf '%s\n' "$GLINT_STORAGE_FS"
            return 0
        fi
    else
        glint_trace storage "cache miss; collecting"
    fi

    GLINT_STORAGE_FS=""
    if _storage_collect_from_mounts; then
        :
    else
        GLINT_STORAGE_FS="${GLINT_STORAGE_COLLECT_RESULT:-}"
    fi
    glint_trace storage \
        "filesystem count=$(_storage_row_count "${GLINT_STORAGE_FS:-}")"

    if [ "$(_storage_row_count "${GLINT_STORAGE_FS:-}")" -gt 0 ] 2>/dev/null; then
        storage_cache_write_fs "$GLINT_STORAGE_FS"
    fi
    printf '%s\n' "$GLINT_STORAGE_FS"
    return 0
}

get_max_disk_percent() {
    if [ -n "${GLINT_DISK_MAX:-}" ]; then
        printf '%s' "$GLINT_DISK_MAX"
        return
    fi
    GLINT_DISK_MAX=$(get_storage_filesystems | awk -F'|' '{
        p = $4 + 0
        if (p > max) max = p
    } END { print max + 0 }')
    printf '%s' "$GLINT_DISK_MAX"
}

collect_storage() {
    if [ "$(_storage_row_count "${GLINT_STORAGE_FS:-}")" -gt 0 ] 2>/dev/null; then
        storage_validate "${GLINT_STORAGE_FS}"
        return 0
    fi
    GLINT_STORAGE_FS=""
    get_storage_filesystems >/dev/null
    storage_validate "${GLINT_STORAGE_FS:-}"
}
