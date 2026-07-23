# Storage gather diagnostics for doctor and validation (P4)

if [ -f "${GLINT_ROOT}/lib/security/selinux.sh" ] 2>/dev/null; then
    # shellcheck disable=SC1091
    . "${GLINT_ROOT}/lib/security/selinux.sh"
fi

storage_build_empty_message() {
    _msg="No monitorable filesystems discovered"
    _parts=""

    if [ -n "${GLINT_STORAGE_SCAN_PHASE:-}" ] && [ "$GLINT_STORAGE_SCAN_PHASE" != ok ]; then
        _parts="phase=${GLINT_STORAGE_SCAN_PHASE}"
    fi
    if type storage_scan_summary >/dev/null 2>&1; then
        _scan=$(storage_scan_summary)
        if [ -n "$_scan" ]; then
            if [ -n "$_parts" ]; then
                _parts="${_parts} ${_scan}"
            else
                _parts=$_scan
            fi
        fi
    fi
    if platform_storage_df_ok 2>/dev/null; then
        _df=ok
    else
        _df=fail
    fi
    if platform_storage_use_stat 2>/dev/null; then
        _stat=ok
    else
        _stat=fail
    fi
    _parts="${_parts} df_probe=${_df} stat_probe=${_stat}"
    if glint_cap_has SELINUX 2>/dev/null; then
        _parts="${_parts} selinux=$(getenforce 2>/dev/null || printf unknown)"
        if type selinux_glint_policy_installed >/dev/null 2>&1; then
            if selinux_glint_policy_installed 2>/dev/null; then
                _parts="${_parts} policy=installed"
            else
                _parts="${_parts} policy=missing"
            fi
        fi
    fi
    _parts=$(printf '%s' "$_parts" | sed 's/^ //')
    if [ -n "$_parts" ]; then
        printf '%s (%s)' "$_msg" "$_parts"
    else
        printf '%s' "$_msg"
    fi
}

storage_diag_footer() {
    printf '      Runtime:    collector v%s\n' "${COLLECTOR_VERSION:-?}"
    printf '      Cache:      %s\n' "${GLINT_CACHE:-unknown}"
    if platform_storage_df_ok 2>/dev/null; then
        printf '      DF probe:   ok\n'
    else
        printf '      DF probe:   fail'
        if glint_cap_has SELINUX 2>/dev/null \
            && [ "$(getenforce 2>/dev/null)" = "Enforcing" ]; then
            printf ' (check SELinux AVC / glint-lite policy)'
        fi
        printf '\n'
    fi
    if platform_storage_use_stat 2>/dev/null; then
        printf '      STAT probe: ok\n'
    else
        printf '      STAT probe: fail\n'
    fi
    if glint_cap_has SELINUX 2>/dev/null; then
        printf '      SELinux:    %s' "$(getenforce 2>/dev/null || printf unknown)"
        if type selinux_glint_policy_installed >/dev/null 2>&1; then
            if selinux_glint_policy_installed 2>/dev/null; then
                printf ' (glint-lite policy installed)\n'
            else
                printf ' (glint-lite policy missing)\n'
            fi
        else
            printf '\n'
        fi
    fi
}
