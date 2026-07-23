# Runtime Security Status — single source of truth (read-only).
# Probe once at bootstrap; pages and doctor consume runtime_security_status().

GLINT_SEC_NAME=""
GLINT_SEC_STATUS=""
GLINT_SEC_REASON=""
GLINT_SEC_DETAILS=""
GLINT_SEC_BACKEND=""
GLINT_SEC_LABEL=""
GLINT_SEC_POLICY=""
GLINT_SEC_CONTEXT=""
GLINT_SEC_RUNTIME=""
GLINT_SEC_RECOMMENDATION=""

_runtime_security_now_ms() {
    if type perf_now_ms >/dev/null 2>&1; then
        perf_now_ms
        return
    fi
    printf '0'
}

_runtime_security_bin() {
    _rs_name=$1
    eval "_rs_bin=\${GLINT_CAP_${_rs_name}_BIN:-\${GLINT_HAS_${_rs_name}_BIN:-}}"
    if [ -n "$_rs_bin" ] && [ -x "$_rs_bin" ]; then
        printf '%s' "$_rs_bin"
        return 0
    fi
    return 1
}

_runtime_security_sysfs() {
    # Optional test override: GLINT_SECURITY_TEST_ROOT simulates host sysfs/config.
    _base=${GLINT_SECURITY_TEST_ROOT:-}
    if [ -n "$_base" ]; then
        printf '%s%s' "$_base" "$1"
        return 0
    fi
    printf '%s' "$1"
}

_runtime_security_selinux_policy() {
    _pol=""
    _cfg=$(_runtime_security_sysfs /etc/selinux/config)
    if [ -r "$_cfg" ]; then
        _pol=$(awk -F= '
            /^[[:space:]]*SELINUXTYPE=/ {
                gsub(/[[:space:]]/, "", $2)
                gsub(/"/, "", $2)
                print $2
                exit
            }
        ' "$_cfg" 2>/dev/null) || _pol=""
    fi
    if [ -n "$_pol" ]; then
        printf '%s' "$_pol"
        return 0
    fi
    printf 'unknown'
}

_runtime_security_selinux_contexts() {
    if type selinux_glint_path_labels_ok >/dev/null 2>&1 \
        && [ -n "${GLINT_ROOT:-}" ]; then
        if selinux_glint_path_labels_ok "$GLINT_ROOT" 2>/dev/null; then
            printf 'Valid'
            return 0
        fi
        printf 'Invalid'
        return 0
    fi
    printf 'Not checked'
}

_runtime_security_set() {
    GLINT_SEC_NAME=$1
    GLINT_SEC_STATUS=$2
    GLINT_SEC_REASON=$3
    GLINT_SEC_DETAILS=$4
    GLINT_SEC_BACKEND=$5
    GLINT_SEC_POLICY=${6:-}
    GLINT_SEC_CONTEXT=${7:-}
    GLINT_SEC_RUNTIME=${8:-}
    GLINT_SEC_RECOMMENDATION=${9:-}

    case "$GLINT_SEC_NAME" in
        None)
            GLINT_SEC_LABEL="None"
            ;;
        *)
            GLINT_SEC_LABEL="${GLINT_SEC_NAME} ${GLINT_SEC_STATUS}"
            ;;
    esac

    GLINT_SECURITY="${GLINT_SEC_NAME}:${GLINT_SEC_STATUS}"
    # Compact legacy form used by older diagnostics text
    case "$GLINT_SEC_NAME" in
        SELinux)
            case "$GLINT_SEC_STATUS" in
                Enforcing) GLINT_SECURITY="selinux:enforcing" ;;
                Permissive) GLINT_SECURITY="selinux:permissive" ;;
                Disabled) GLINT_SECURITY="selinux:disabled" ;;
                "Not Installed") GLINT_SECURITY="selinux:not_installed" ;;
                Unsupported) GLINT_SECURITY="selinux:unsupported" ;;
                "Permission Denied") GLINT_SECURITY="selinux:permission_denied" ;;
                *) GLINT_SECURITY="selinux:unknown" ;;
            esac
            ;;
        AppArmor)
            case "$GLINT_SEC_STATUS" in
                Enabled) GLINT_SECURITY="apparmor:enabled" ;;
                Disabled) GLINT_SECURITY="apparmor:disabled" ;;
                "Not Installed") GLINT_SECURITY="apparmor:not_installed" ;;
                Unsupported) GLINT_SECURITY="apparmor:unsupported" ;;
                "Permission Denied") GLINT_SECURITY="apparmor:permission_denied" ;;
                *) GLINT_SECURITY="apparmor:unknown" ;;
            esac
            ;;
        None)
            GLINT_SECURITY="none"
            ;;
        *)
            GLINT_SECURITY="unknown"
            ;;
    esac
}

_runtime_security_commit_state() {
    _dur=${1:-0}
    _now=$(date +%s 2>/dev/null || printf '0')

    if ! type glint_state_set >/dev/null 2>&1; then
        return 0
    fi

    glint_state_set SECURITY NAME "$GLINT_SEC_NAME"
    glint_state_set SECURITY STATUS "$GLINT_SEC_STATUS"
    glint_state_set SECURITY REASON "$GLINT_SEC_REASON"
    glint_state_set SECURITY DETAILS "$GLINT_SEC_DETAILS"
    glint_state_set SECURITY BACKEND "$GLINT_SEC_BACKEND"
    glint_state_set SECURITY MESSAGE "$GLINT_SEC_LABEL"
    glint_state_set SECURITY UPDATED "$_now"
    glint_state_set SECURITY DURATION_MS "$_dur"
    glint_state_set SECURITY CACHE none
    glint_state_set SECURITY DATA "${GLINT_SEC_POLICY}|${GLINT_SEC_CONTEXT}|${GLINT_SEC_RUNTIME}|${GLINT_SEC_RECOMMENDATION}"
    glint_state_set SECURITY COLLECTOR_VERSION "${COLLECTOR_VERSION:-1}"
}

_runtime_security_log_failure() {
    _dur=$1
    if type glint_log_warn >/dev/null 2>&1; then
        glint_log_warn security status "$GLINT_SEC_BACKEND" mac \
            "$GLINT_SEC_STATUS" "$GLINT_SEC_REASON" "$_dur" \
            "$GLINT_SEC_DETAILS"
    fi
}

_runtime_security_probe_selinux() {
    _ge_bin=""
    _mode_raw=""
    _err=""
    _pol=""
    _ctx="Not checked"
    _enforce=$(_runtime_security_sysfs /sys/fs/selinux/enforce)
    _selinux_dir=$(_runtime_security_sysfs /sys/fs/selinux)
    _selinux_cfg_dir=$(_runtime_security_sysfs /etc/selinux)

    if [ -e "$_enforce" ]; then
        if [ -r "$_enforce" ]; then
            _mode_raw=$(cat "$_enforce" 2>/dev/null) || _mode_raw=""
            case "$_mode_raw" in
                1)
                    _pol=$(_runtime_security_selinux_policy)
                    _ctx=$(_runtime_security_selinux_contexts)
                    _runtime_security_set "SELinux" "Enforcing" "selinux_enforcing" \
                        "Kernel enforcing mode via selinuxfs" "sysfs" \
                        "$_pol" "$_ctx" "Healthy" ""
                    return 0
                    ;;
                0)
                    _pol=$(_runtime_security_selinux_policy)
                    _ctx=$(_runtime_security_selinux_contexts)
                    _runtime_security_set "SELinux" "Permissive" "selinux_permissive" \
                        "Kernel permissive mode via selinuxfs" "sysfs" \
                        "$_pol" "$_ctx" "Healthy" ""
                    return 0
                    ;;
                "")
                    _runtime_security_set "SELinux" "Permission Denied" \
                        "selinux_enforce_unreadable" \
                        "selinuxfs enforce node present but unreadable" "sysfs" \
                        "unknown" "Unavailable" "Degraded" \
                        "Verify SELinux policy allows the web-server context to read /sys/fs/selinux/enforce"
                    return 0
                    ;;
                *)
                    _runtime_security_set "SELinux" "Unknown" "selinux_enforce_unexpected" \
                        "Unexpected selinuxfs enforce value" "sysfs" \
                        "unknown" "Unavailable" "Degraded" ""
                    return 0
                    ;;
            esac
        else
            _runtime_security_set "SELinux" "Permission Denied" \
                "selinux_enforce_denied" \
                "Cannot read /sys/fs/selinux/enforce" "sysfs" \
                "unknown" "Unavailable" "Degraded" \
                "Verify SELinux policy allows the web-server context to read /sys/fs/selinux/enforce"
            return 0
        fi
    fi

    if [ -z "${GLINT_SECURITY_TEST_ROOT:-}" ] && _ge_bin=$(_runtime_security_bin GETENFORCE); then
        _mode_raw=$("$_ge_bin" 2>/dev/null) || _err=$?
        case "$_mode_raw" in
            Enforcing|enforcing)
                _pol=$(_runtime_security_selinux_policy)
                _ctx=$(_runtime_security_selinux_contexts)
                _runtime_security_set "SELinux" "Enforcing" "selinux_enforcing" \
                    "Reported by getenforce" "getenforce" \
                    "$_pol" "$_ctx" "Healthy" ""
                return 0
                ;;
            Permissive|permissive)
                _pol=$(_runtime_security_selinux_policy)
                _ctx=$(_runtime_security_selinux_contexts)
                _runtime_security_set "SELinux" "Permissive" "selinux_permissive" \
                    "Reported by getenforce" "getenforce" \
                    "$_pol" "$_ctx" "Healthy" ""
                return 0
                ;;
            Disabled|disabled)
                _pol=$(_runtime_security_selinux_policy)
                _runtime_security_set "SELinux" "Disabled" "selinux_disabled" \
                    "SELinux is installed but disabled" "getenforce" \
                    "$_pol" "N/A" "Healthy" ""
                return 0
                ;;
            "")
                if [ -n "$_err" ]; then
                    _runtime_security_set "SELinux" "Permission Denied" \
                        "getenforce_denied" \
                        "getenforce failed without output" "getenforce" \
                        "unknown" "Unavailable" "Degraded" \
                        "Verify the web-server user can execute getenforce, or that SELinux policy permits runtime status detection"
                    return 0
                fi
                _runtime_security_set "SELinux" "Unknown" "getenforce_empty" \
                    "getenforce returned empty output" "getenforce" \
                    "unknown" "Unavailable" "Degraded" ""
                return 0
                ;;
            *)
                _runtime_security_set "SELinux" "Unknown" "getenforce_unexpected" \
                    "Unexpected getenforce output" "getenforce" \
                    "unknown" "Unavailable" "Degraded" ""
                return 0
                ;;
        esac
    fi

    if [ -d "$_selinux_cfg_dir" ] 2>/dev/null && [ ! -d "$_selinux_dir" ]; then
        _pol=$(_runtime_security_selinux_policy)
        _runtime_security_set "SELinux" "Disabled" "selinux_config_no_fs" \
            "SELinux config present but selinuxfs not mounted" "config" \
            "$_pol" "N/A" "Healthy" ""
        return 0
    fi

    if [ -z "${GLINT_SECURITY_TEST_ROOT:-}" ] \
        && { [ "${GLINT_HAS_SELINUX:-0}" -eq 1 ] || [ "${GLINT_CAP_SELINUX:-0}" -eq 1 ]; }; then
        _runtime_security_set "SELinux" "Unknown" "selinux_tools_no_mode" \
            "SELinux tools present but mode could not be determined" "tools" \
            "unknown" "Unavailable" "Degraded" ""
        return 0
    fi

    return 1
}

_runtime_security_probe_apparmor() {
    _aa_dir=0
    _aa_enabled=""
    _profiles="Unavailable"
    _aa_root=$(_runtime_security_sysfs /sys/kernel/security/apparmor)
    _aa_param=$(_runtime_security_sysfs /sys/module/apparmor/parameters/enabled)

    if [ -d "$_aa_root" ] 2>/dev/null; then
        _aa_dir=1
    fi

    if [ "$_aa_dir" -eq 0 ] && [ "${GLINT_CAP_APPARMOR:-0}" -ne 1 ]; then
        return 1
    fi

    if [ "$_aa_dir" -eq 1 ]; then
        if [ -r "$_aa_param" ]; then
            _aa_enabled=$(cat "$_aa_param" 2>/dev/null) || _aa_enabled=""
            case "$_aa_enabled" in
                Y|y|1)
                    if [ -r "${_aa_root}/profiles" ]; then
                        _profiles="Loaded"
                    else
                        _profiles="Unavailable"
                    fi
                    _runtime_security_set "AppArmor" "Enabled" "apparmor_enabled" \
                        "AppArmor LSM present and enabled" "sysfs" \
                        "$_profiles" "N/A" "Healthy" ""
                    GLINT_SEC_POLICY="$_profiles"
                    return 0
                    ;;
                N|n|0)
                    _runtime_security_set "AppArmor" "Disabled" "apparmor_disabled" \
                        "AppArmor LSM present but disabled" "sysfs" \
                        "N/A" "N/A" "Healthy" ""
                    return 0
                    ;;
            esac
        fi

        if [ -d "$_aa_root" ] && [ ! -r "$_aa_root" ]; then
            _runtime_security_set "AppArmor" "Permission Denied" \
                "apparmor_sysfs_denied" \
                "AppArmor sysfs present but unreadable" "sysfs" \
                "Unavailable" "Unavailable" "Degraded" \
                "Verify the web-server user can read AppArmor securityfs under /sys/kernel/security/apparmor"
            return 0
        fi

        if [ -r "${_aa_root}/profiles" ]; then
            _profiles="Loaded"
            _runtime_security_set "AppArmor" "Enabled" "apparmor_profiles_present" \
                "AppArmor profiles interface is readable" "sysfs" \
                "$_profiles" "N/A" "Healthy" ""
            GLINT_SEC_POLICY="$_profiles"
            return 0
        fi

        _runtime_security_set "AppArmor" "Enabled" "apparmor_present" \
            "AppArmor securityfs present" "sysfs" \
            "Unknown" "N/A" "Healthy" ""
        return 0
    fi

    if [ -z "${GLINT_SECURITY_TEST_ROOT:-}" ] && [ "${GLINT_CAP_APPARMOR:-0}" -eq 1 ]; then
        _runtime_security_set "AppArmor" "Unknown" "apparmor_cap_no_sysfs" \
            "AppArmor capability set but securityfs missing" "capability" \
            "Unavailable" "Unavailable" "Degraded" ""
        return 0
    fi

    return 1
}

runtime_security_probe() {
    _start=$(_runtime_security_now_ms)
    _end=0
    _dur=0

    if ! _runtime_security_probe_selinux; then
        if ! _runtime_security_probe_apparmor; then
            _runtime_security_set "None" "None" "no_mac_framework" \
                "No SELinux or AppArmor framework detected" "none" \
                "N/A" "N/A" "Healthy" ""
        fi
    fi

    _end=$(_runtime_security_now_ms)
    if [ "$_start" -gt 0 ] 2>/dev/null && [ "$_end" -ge "$_start" ] 2>/dev/null; then
        _dur=$((_end - _start))
    fi

    _runtime_security_commit_state "$_dur"

    case "$GLINT_SEC_STATUS" in
        Unknown|"Permission Denied")
            _runtime_security_log_failure "$_dur"
            ;;
    esac

    GLINT_SECURITY_READY=1
    return 0
}

runtime_security_init() {
    if [ -n "${GLINT_SECURITY_READY:-}" ]; then
        return 0
    fi
    # Soft-load SELinux helpers for optional context label checks (read-only).
    if [ -n "${GLINT_ROOT:-}" ] && [ -f "${GLINT_ROOT}/lib/security/selinux.sh" ]; then
        # shellcheck disable=SC1091
        . "${GLINT_ROOT}/lib/security/selinux.sh" 2>/dev/null || true
    fi
    runtime_security_probe
}

# Public API — display label for About / compact UI ("SELinux Enforcing").
runtime_security_status() {
    if [ -z "${GLINT_SECURITY_READY:-}" ]; then
        runtime_security_init
    fi
    printf '%s' "${GLINT_SEC_LABEL:-None}"
}

# Public API — field accessor for Diagnostics / doctor.
# Fields: name status reason details backend label policy context runtime recommendation
runtime_security_field() {
    _field=$1
    if [ -z "${GLINT_SECURITY_READY:-}" ]; then
        runtime_security_init
    fi
    case "$_field" in
        name) printf '%s' "${GLINT_SEC_NAME:-}" ;;
        status|mode) printf '%s' "${GLINT_SEC_STATUS:-}" ;;
        reason) printf '%s' "${GLINT_SEC_REASON:-}" ;;
        details) printf '%s' "${GLINT_SEC_DETAILS:-}" ;;
        backend) printf '%s' "${GLINT_SEC_BACKEND:-}" ;;
        label) printf '%s' "${GLINT_SEC_LABEL:-}" ;;
        policy) printf '%s' "${GLINT_SEC_POLICY:-}" ;;
        context) printf '%s' "${GLINT_SEC_CONTEXT:-}" ;;
        runtime) printf '%s' "${GLINT_SEC_RUNTIME:-}" ;;
        recommendation) printf '%s' "${GLINT_SEC_RECOMMENDATION:-}" ;;
        *) return 1 ;;
    esac
}

# Pipe record: name|status|reason|details|backend|label|policy|context|runtime|recommendation
runtime_security_record() {
    if [ -z "${GLINT_SECURITY_READY:-}" ]; then
        runtime_security_init
    fi
    printf '%s|%s|%s|%s|%s|%s|%s|%s|%s|%s' \
        "${GLINT_SEC_NAME:-}" \
        "${GLINT_SEC_STATUS:-}" \
        "${GLINT_SEC_REASON:-}" \
        "${GLINT_SEC_DETAILS:-}" \
        "${GLINT_SEC_BACKEND:-}" \
        "${GLINT_SEC_LABEL:-}" \
        "${GLINT_SEC_POLICY:-}" \
        "${GLINT_SEC_CONTEXT:-}" \
        "${GLINT_SEC_RUNTIME:-}" \
        "${GLINT_SEC_RECOMMENDATION:-}"
}
