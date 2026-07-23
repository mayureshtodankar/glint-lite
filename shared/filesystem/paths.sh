# Shared filesystem helpers.

shared_mkdir_p() {
    _dir=$1
    [ -n "$_dir" ] || return 1
    mkdir -p "$_dir" 2>/dev/null || return 1
}

shared_atomic_write() {
    _target=$1
    _content=$2
    _fs_tmp="${_target}.tmp.$$"
    printf '%s' "$_content" > "$_fs_tmp" 2>/dev/null || return 1
    mv "$_fs_tmp" "$_target" 2>/dev/null
}

shared_atomic_write_lines() {
    _target=$1
    shift
    _fs_tmp="${_target}.tmp.$$"
    : > "$_fs_tmp" 2>/dev/null || return 1
    while [ "$#" -gt 0 ]; do
        printf '%s\n' "$1" >> "$_fs_tmp" 2>/dev/null || return 1
        shift
    done
    mv "$_fs_tmp" "$_target" 2>/dev/null
}

shared_first_existing_dir() {
    _dir=""
    for _dir in "$@"; do
        if [ -d "$_dir" ]; then
            printf '%s' "$_dir"
            return 0
        fi
    done
    return 1
}

shared_has_proc() {
    [ -r /proc/stat ] 2>/dev/null
}

shared_has_sys() {
    [ -d /sys/class ] 2>/dev/null
}
