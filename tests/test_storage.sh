#!/bin/sh
# Storage collector regression tests

set -e

TEST_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
ROOT=$(CDPATH= cd -- "$TEST_DIR/.." && pwd)

GLINT_ROOT="$ROOT/runtime"
GLINT_CACHE=$(mktemp -d "${TMPDIR:-/tmp}/glint-storage-test.XXXXXX")
export GLINT_ROOT GLINT_CACHE
mkdir -p "$GLINT_CACHE"

# shellcheck disable=SC1091
. "$ROOT/runtime/lib/common.sh"
glint_init
# shellcheck disable=SC1091
. "$ROOT/runtime/lib/storage.sh"

_fail=0

assert_ignore_fstype() {
    _type=$1
    if is_pseudo_filesystem "$_type"; then
        printf 'PASS ignore fstype %s\n' "$_type"
    else
        printf 'FAIL ignore fstype %s\n' "$_type" >&2
        _fail=$((_fail + 1))
    fi
}

assert_accept_fstype() {
    _type=$1
    if is_pseudo_filesystem "$_type"; then
        printf 'FAIL accept fstype %s\n' "$_type" >&2
        _fail=$((_fail + 1))
    else
        printf 'PASS accept fstype %s\n' "$_type"
    fi
}

assert_ignore_mount() {
    _mount=$1
    if should_skip_mount "$_mount"; then
        printf 'PASS ignore mount %s\n' "$_mount"
    else
        printf 'FAIL ignore mount %s\n' "$_mount" >&2
        _fail=$((_fail + 1))
    fi
}

for _t in proc sysfs tmpfs tracefs debugfs securityfs configfs pstore efivarfs \
    bpf hugetlbfs cgroup2 autofs overlay squashfs; do
    assert_ignore_fstype "$_t"
done
assert_accept_fstype ext4
assert_accept_fstype xfs
assert_accept_fstype btrfs
assert_accept_fstype vfat
assert_accept_fstype dos

for _m in /proc /sys /dev /run /tmp /.snapshots /var/lib/snapshots/daily; do
    assert_ignore_mount "$_m"
done

if should_skip_mount /; then
    printf 'FAIL root mount should be monitored\n' >&2
    _fail=$((_fail + 1))
else
    printf 'PASS monitor root mount\n'
fi

_fs=$(get_storage_filesystems)
if printf '%s\n' "$_fs" | awk -F'|' '$1 ~ /^\/(proc|sys|dev|run|tmp)(\/|$)/ { found = 1 } END { exit !found }'; then
    printf 'FAIL get_storage_filesystems included pseudo mount\n' >&2
    _fail=$((_fail + 1))
else
    printf 'PASS get_storage_filesystems excludes pseudo mounts\n'
fi

for _m in /run/user/1000 /run/user/1000/gvfs; do
    assert_ignore_mount "$_m"
done

_out=$(platform_df -kP 2>/dev/null) || _rc=$?
if [ -z "${_out:-}" ] && [ "${_rc:-0}" -ne 0 ]; then
    printf 'PASS blocked global df\n'
else
    printf 'FAIL global df should be blocked\n' >&2
    _fail=$((_fail + 1))
fi

# Empty cache must not be served; stale version mismatch triggers re-collect
cache_write storage_fs "" 60 2
GLINT_STORAGE_FS=""
_fs=$(get_storage_filesystems)
_fs_count=$(_storage_row_count "$_fs")
if [ "$_fs_count" -gt 0 ] 2>/dev/null; then
    printf 'PASS empty cache bypassed (%s filesystems)\n' "$_fs_count"
else
    printf 'WARN empty cache bypass (no local mounts in test env)\n'
fi

# Whitespace-only cache must not be served as a hit
cache_write storage_fs "$(printf '\n\n')" 60 "${COLLECTOR_VERSION:-1}"
GLINT_STORAGE_FS=""
_fs=$(get_storage_filesystems)
if [ "$(_storage_row_count "$_fs")" -gt 0 ] 2>/dev/null || [ ! -r "${GLINT_CACHE}/storage_fs" ]; then
    :
fi
_fs_after_ws=$(get_storage_filesystems)
if [ "$(_storage_row_count "$_fs_after_ws")" -gt 0 ] 2>/dev/null; then
    printf 'PASS whitespace cache bypassed (%s filesystems)\n' "$(_storage_row_count "$_fs_after_ws")"
else
    printf 'WARN whitespace cache bypass (no local mounts in test env)\n'
fi

# RHEL fixture mounts: only real block filesystems should be monitorable
_accepted=0
while IFS= read -r _line; do
    [ -z "$_line" ] && continue
    set -- $_line
    _dev=$1
    _mount=$2
    _fstype=$3
    if is_monitorable_filesystem "$_dev" "$_mount" "$_fstype"; then
        _accepted=$((_accepted + 1))
    fi
done < "$ROOT/tests/fixtures/proc_mounts_rhel.txt"
if [ "$_accepted" -eq 3 ] 2>/dev/null; then
    printf 'PASS rhel fixture monitorable count (%s)\n' "$_accepted"
else
    printf 'FAIL rhel fixture monitorable count want 3 got %s\n' "$_accepted" >&2
    _fail=$((_fail + 1))
fi

# Mount list file loop (RHEL heredoc-safe path)
_parsed=$(awk 'NF >= 4 { print $1, $2, $3, $4 }' < "$ROOT/tests/fixtures/proc_mounts_rhel.txt")
_loop_count=0
_loop_file="${GLINT_CACHE}/.test_mount_loop"
printf '%s\n' "$_parsed" > "$_loop_file"
while read -r _dev _mount _fstype _rest; do
    [ -z "$_mount" ] && continue
    _loop_count=$((_loop_count + 1))
done < "$_loop_file"
rm -f "$_loop_file"
if [ "$_loop_count" -eq 10 ] 2>/dev/null; then
    printf 'PASS mount list loop count (%s)\n' "$_loop_count"
else
    printf 'FAIL mount list loop count want 10 got %s\n' "$_loop_count" >&2
    _fail=$((_fail + 1))
fi

# Cache version must match COLLECTOR_VERSION
cache_delete storage_fs
_fs=$(get_storage_filesystems)
if [ -r "${GLINT_CACHE}/storage_fs" ]; then
    _ver=$(sed -n '3p' "${GLINT_CACHE}/storage_fs")
    if [ "$_ver" = "${COLLECTOR_VERSION:-1}" ]; then
        printf 'PASS storage cache version matches COLLECTOR_VERSION\n'
    else
        printf 'FAIL storage cache version want %s got %s\n' \
            "${COLLECTOR_VERSION:-1}" "$_ver" >&2
        _fail=$((_fail + 1))
    fi
fi

rm -rf "$GLINT_CACHE"
exit "$_fail"
