# Shared filesystem filtering for Glint Lite collectors

is_pseudo_filesystem() {
    case "$1" in
        proc|sysfs|devtmpfs|tmpfs|devpts|tracefs|debugfs|securityfs|configfs|\
        pstore|efivarfs|bpf|hugetlbfs|cgroup|cgroup2|autofs|rpc_pipefs|overlay|\
        squashfs|fusectl|nsfs|binfmt_misc|mqueue|cpuset|ramfs|rootfs|selinuxfs|\
        systemd-1|devfs|sockfs|pipefs|anon_inodefs|fuse.*|fuseblk|nfsd|\
        psm|bdev|zram|binder|functionfs)
            return 0
            ;;
    esac
    return 1
}

should_skip_mount() {
    case "$1" in
        /proc|/proc/*|/sys|/sys/*|/dev|/dev/*|/run|/run/*|/run/user|/run/user/*|/tmp|/tmp/*)
            return 0
            ;;
        */.snapshots|*/.snapshots/*|/.snapshots|/.snapshots/*)
            return 0
            ;;
        /var/lib/snapshots|/var/lib/snapshots/*)
            return 0
            ;;
        /var/lib/docker/*|/var/lib/containers/*|/snap/*)
            return 0
            ;;
    esac
    return 1
}

should_skip_device() {
    case "$1" in
        tmpfs|devtmpfs|proc|sysfs|tracefs|debugfs|securityfs|configfs|pstore|\
        bpf|overlay|squashfs|none|udev|cgroup*|fuse*|efivarfs|hugetlbfs|\
        autofs|rpc_pipefs|nsfs|shm|ramfs|rootfs|selinuxfs|systemd-1|\
        /dev/loop*|/dev/dm-*snapshot*)
            return 0
            ;;
    esac
    case "$1" in
        *snapshot*|*snapper*)
            return 0
            ;;
    esac
    return 1
}

is_monitorable_filesystem() {
    _dev=$1
    _mount=$2
    _fstype=$3

    [ -n "$_mount" ] || return 1
    case "$_mount" in
        /*) ;;
        *) return 1 ;;
    esac

    if is_pseudo_filesystem "$_fstype"; then
        glint_debug storage "skipped pseudo fstype ${_fstype} on ${_mount}"
        return 1
    fi
    if should_skip_mount "$_mount"; then
        glint_debug storage "skipped mount ${_mount}"
        return 1
    fi
    if should_skip_device "$_dev"; then
        glint_debug storage "skipped device ${_dev} on ${_mount}"
        return 1
    fi
    return 0
}

filesystem_filter_awk_pattern() {
    printf '%s' \
'function ignore_fstype(t) {
    return t ~ /^(proc|sysfs|devtmpfs|tmpfs|devpts|tracefs|debugfs|securityfs|configfs|pstore|efivarfs|bpf|hugetlbfs|cgroup2?|autofs|rpc_pipefs|overlay|squashfs|fusectl|nsfs|ramfs|rootfs|selinuxfs)$/
}
function ignore_mount(m) {
    if (m !~ /^\//) return 1
    if (m ~ /^\/(proc|sys|dev|run|tmp)(\/|$)/) return 1
    if (m ~ /\/\.snapshots(\/|$)/) return 1
    if (m ~ /^\/var\/lib\/snapshots(\/|$)/) return 1
    if (m ~ /^\/var\/lib\/(docker|containers)(\/|$)/) return 1
    if (m ~ /^\/snap(\/|$)/) return 1
    return 0
}
function ignore_dev(d) {
    return d ~ /^(tmpfs|devtmpfs|proc|sysfs|tracefs|debugfs|securityfs|configfs|pstore|bpf|overlay|squashfs|none|udev|fuse)/
        || d ~ /snapshot/
}'
}
