# Shared formatting helpers.

shared_format_bytes() {
    _bytes=$1
    if [ -z "$_bytes" ] || [ "$_bytes" -lt 0 ] 2>/dev/null; then
        printf '—'
        return
    fi
    if [ "$_bytes" -lt 1024 ]; then
        printf '%s B' "$_bytes"
    elif [ "$_bytes" -lt 1048576 ]; then
        printf '%s KB' $((_bytes / 1024))
    elif [ "$_bytes" -lt 1073741824 ]; then
        printf '%s MB' $((_bytes / 1048576))
    else
        printf '%s GB' $((_bytes / 1073741824))
    fi
}

shared_format_uptime() {
    _secs=$1
    if [ -z "$_secs" ] || [ "$_secs" -lt 0 ] 2>/dev/null; then
        printf '—'
        return
    fi
    _days=$((_secs / 86400))
    _hours=$(( (_secs % 86400) / 3600 ))
    _mins=$(( (_secs % 3600) / 60 ))
    _secs_rem=$(( _secs % 60 ))
    if [ "$_days" -gt 0 ] 2>/dev/null; then
        printf '%dd %dh %dm' "$_days" "$_hours" "$_mins"
        return
    fi
    if [ "$_hours" -gt 0 ] 2>/dev/null; then
        if [ "$_secs_rem" -gt 0 ] 2>/dev/null; then
            printf '%dh %dm %ds' "$_hours" "$_mins" "$_secs_rem"
        else
            printf '%dh %dm' "$_hours" "$_mins"
        fi
        return
    fi
    if [ "$_mins" -gt 0 ] 2>/dev/null; then
        if [ "$_secs_rem" -gt 0 ] 2>/dev/null; then
            printf '%dm %ds' "$_mins" "$_secs_rem"
        else
            printf '%dm' "$_mins"
        fi
        return
    fi
    printf '%ds' "$_secs_rem"
}

shared_format_architecture_label() {
    _arch=$1
    if [ -z "$_arch" ]; then
        _arch=$(uname -m 2>/dev/null)
    fi
    case "$_arch" in
        armv6l|armv6) printf 'ARMv6' ;;
        armv7l|armv7) printf 'ARMv7' ;;
        aarch64|arm64) printf 'ARM64' ;;
        x86_64|amd64) printf 'x86_64' ;;
        i686|i386) printf 'x86' ;;
        riscv64) printf 'RISC-V 64' ;;
        riscv32) printf 'RISC-V 32' ;;
        *)
            if [ -n "$_arch" ]; then
                printf '%s' "$_arch"
            else
                printf 'Unknown'
            fi
            ;;
    esac
}
