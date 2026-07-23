# Glint Lite platform library — compatibility facade for runtime and installer.
# Detection lives in shared/; UI lives in lib/ui.sh.
# Runtime must never source installer/ (except this file sources wizard UI for glintctl).

PLATFORM_LOADED=1
INST_VERSION="${INST_VERSION:-unknown}"
INST_GLIB_VERSION="${INST_GLIB_VERSION:-unknown}"
INST_REPO_ROOT="${INST_REPO_ROOT:-.}"
INST_LOG_FILE="${INST_LOG_FILE:-/tmp/glint-platform.log}"
INST_STAGE="${INST_STAGE:-unknown}"
INST_FAILURE_REASON="${INST_FAILURE_REASON:-}"
INST_COMPAT_TIER="${INST_COMPAT_TIER:-unknown}"
INST_PKG_MANAGER_STATUS="${INST_PKG_MANAGER_STATUS:-UNKNOWN}"
INST_PKG_CAP_INSTALL=0
INST_PKG_CAP_REMOVE=0
INST_PKG_CAP_UPDATE=0
INST_PKG_CAP_QUERY=0
INST_PKG_CAP_SEARCH=0
INST_ARCH=""
INST_KERNEL=""
INST_SHELL_PATH=""
INST_BUSYBOX_VERSION=""
INST_OS_VERSION=""
INST_CGI_DIR=""
INST_WS_LIST=""
INST_DETECTED_COMMANDS=""
INST_INCLUDE_HOSTNAME=0
OS_NAME="${OS_NAME:-}"
OS_ID="${OS_ID:-}"
INIT_SYSTEM="${INIT_SYSTEM:-}"
PKG_MANAGER="${PKG_MANAGER:-}"

_PLATFORM_REPO_ROOT=""
if [ -n "${REPO_ROOT:-}" ]; then
    _PLATFORM_REPO_ROOT="$REPO_ROOT"
elif [ -n "${GLINT_ROOT:-}" ]; then
    _PLATFORM_REPO_ROOT="$GLINT_ROOT"
else
    case "$0" in
        */lib/platform.sh)
            _PLATFORM_LIB_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
            _PLATFORM_REPO_ROOT=$(CDPATH= cd -- "$_PLATFORM_LIB_DIR/.." && pwd)
            ;;
        *)
            printf 'lib/platform.sh: set REPO_ROOT or GLINT_ROOT before sourcing\n' >&2
            return 1 2>/dev/null || exit 1
            ;;
    esac
fi

GLINT_SHARED_ROOT="${_PLATFORM_REPO_ROOT}/shared"
if [ -n "${GLINT_ROOT:-}" ] && [ -f "${GLINT_ROOT}/shared/load.sh" ]; then
    GLINT_SHARED_ROOT="${GLINT_ROOT}/shared"
elif [ -f "${_PLATFORM_REPO_ROOT}/shared/load.sh" ]; then
    GLINT_SHARED_ROOT="${_PLATFORM_REPO_ROOT}/shared"
fi

_PLATFORM_UI_ROOT="${GLINT_ROOT:-${_PLATFORM_REPO_ROOT}/runtime}"
if [ ! -f "${_PLATFORM_UI_ROOT}/lib/ui.sh" ] && [ -f "${_PLATFORM_REPO_ROOT}/runtime/lib/ui.sh" ]; then
    _PLATFORM_UI_ROOT="${_PLATFORM_REPO_ROOT}/runtime"
fi

# shellcheck disable=SC1091
. "${GLINT_SHARED_ROOT}/load.sh"
# shellcheck disable=SC1091
. "${_PLATFORM_UI_ROOT}/lib/ui.sh"

# --- Detection aliases (delegate to shared) ---

inst_detect_architecture() { platform_detect_architecture; }
inst_detect_kernel() { platform_detect_kernel; }
inst_detect_shell() { platform_detect_shell; }
inst_detect_busybox() { platform_detect_busybox; }
inst_detect_os_full() { platform_detect_os; }
inst_detect_init_full() { platform_detect_init_system; }
inst_pkg_probe_capabilities() { platform_pkg_probe_capabilities "$@"; }
inst_detect_pkg_manager_full() { platform_detect_package_manager; }
inst_detect_webservers_list() { platform_detect_webservers; }
inst_detect_cgi_directory() { platform_detect_cgi_directory; }
inst_collect_detected_commands() { platform_collect_detected_commands; }
inst_run_full_detection() { platform_detect_all; }

inst_compat_label() { platform_compat_label; }
inst_pkg_status_label() { platform_pkg_status_label; }
inst_is_officially_supported() { platform_is_officially_supported; }
inst_can_auto_install_deps() { platform_can_auto_install_deps; }
inst_mem_total_mb() { platform_mem_total_mb; }
inst_cpu_model() { platform_cpu_model; }

# --- Compatibility and support reports (installer / glintctl) ---

inst_generate_compatibility_report() {
    _ts=$(inst_report_timestamp)
    _out="${1:-./glint-compatibility-report-${_ts}.txt}"
    _hostname_line="(not included — privacy default)"
    if [ "$INST_INCLUDE_HOSTNAME" -eq 1 ]; then
        _hostname_line=$(hostname 2>/dev/null || printf 'unknown')
    fi
    {
        printf 'Glint Lite Compatibility Report\n'
        printf 'Generated: %s\n\n' "$(inst_timestamp)"
        printf 'Installer Version: %s\n' "$INST_VERSION"
        printf 'Glint Version: %s\n' "$INST_GLIB_VERSION"
        printf 'OS Name: %s\n' "$OS_NAME"
        printf 'OS ID: %s\n' "$OS_ID"
        printf 'OS Version: %s\n' "${INST_OS_VERSION:-unknown}"
        printf 'Kernel: %s\n' "$INST_KERNEL"
        printf 'Architecture: %s\n' "$INST_ARCH"
        printf 'Init System: %s\n' "$INIT_SYSTEM"
        printf 'Shell: %s\n' "$INST_SHELL_PATH"
        printf 'BusyBox: %s\n' "${INST_BUSYBOX_VERSION:-none}"
        printf 'Hostname: %s\n' "$_hostname_line"
        printf 'Package Manager: %s\n' "${PKG_MANAGER:-none}"
        printf 'Package Manager Status: %s\n' "$INST_PKG_MANAGER_STATUS"
        printf 'PM Install: %s\n' "$INST_PKG_CAP_INSTALL"
        printf 'PM Remove: %s\n' "$INST_PKG_CAP_REMOVE"
        printf 'PM Update: %s\n' "$INST_PKG_CAP_UPDATE"
        printf 'PM Query: %s\n' "$INST_PKG_CAP_QUERY"
        printf 'PM Search: %s\n' "$INST_PKG_CAP_SEARCH"
        printf 'Detected Web Server: %s\n' "$INST_WS_LIST"
        printf 'Filesystem Layout: /proc=%s\n' "$([ -d /proc ] && printf yes || printf no)"
        printf 'CGI Directory: %s\n' "$INST_CGI_DIR"
        printf 'Installation Prefix: %s\n' "${GLINT_INSTALL_DIR:-${INSTALL_DIR:-/opt/glint-lite}}"
        printf 'Compatibility Tier: %s\n' "$(inst_compat_label)"
        printf 'Detected Commands: %s\n' "$INST_DETECTED_COMMANDS"
        printf 'Installer Stage: %s\n' "$INST_STAGE"
        printf 'Failure Reason: %s\n' "${INST_FAILURE_REASON:-none}"
        printf 'SELinux: %s (%s)\n' "${PLATFORM_SELINUX_MODE:-Not Present}" \
            "${PLATFORM_SELINUX_PRESENT:-0}"
        printf 'Init Backend: %s\n' "${PLATFORM_INIT_BACKEND:-unknown}"
        printf 'OS Family: %s\n' "$(platform_os_family)"
        printf '\n--- Recent Installer Log ---\n'
        inst_sanitize_log_tail "$INST_LOG_FILE" 120
        printf '\n--- User Notes ---\n'
        printf '(none)\n'
    } > "$_out"
    inst_success "Compatibility report: $_out"
    inst_log_pass "Compatibility report generated: $_out"
    printf '%s' "$_out"
}

inst_github_issue_template() {
    cat <<'EOF'
## Compatibility Report

**OS:**
**Version:**
**Kernel:**
**Architecture:**
**Package Manager:**
**Web Server:**

**Problem:**

**Expected:**

**Actual:**

**Installer Log:** (attach glint-support-*.tar.gz)

**Additional Notes:**
EOF
}

inst_show_github_issue_helper() {
    _report=${1:-}
    inst_separator
    inst_success "Compatibility report generated."
    [ -n "$_report" ] && inst_info "$_report"
    inst_info "To help improve Glint Lite support:"
    inst_info "1) Save report only"
    inst_info "2) Open GitHub Issues: https://github.com/glint-lite/glint-lite/issues"
    inst_info "3) Use the template below"
    inst_info "4) Exit when done"
    inst_separator
    inst_github_issue_template
    inst_separator
    inst_print_privacy_notice
}

inst_generate_support_bundle() {
    _ts=$(inst_report_timestamp)
    _dir=$(mktemp -d "/tmp/glint-support.XXXXXX" 2>/dev/null) || return 1
    _bundle="./glint-support-${_ts}.tar.gz"
    _compat="${_dir}/compatibility.txt"
    _envf="${_dir}/environment.txt"
    _fs="${_dir}/filesystem.txt"
    _ver="${_dir}/versions.txt"
    _issue="${_dir}/github-issue-template.md"
    _logcopy="${_dir}/installer.log"

    inst_generate_compatibility_report "$_compat" >/dev/null
    {
        printf 'OS_NAME=%s\n' "$OS_NAME"
        printf 'OS_ID=%s\n' "$OS_ID"
        printf 'ARCH=%s\n' "$INST_ARCH"
        printf 'KERNEL=%s\n' "$INST_KERNEL"
        printf 'INIT=%s\n' "$INIT_SYSTEM"
        printf 'PKG_MANAGER=%s\n' "${PKG_MANAGER:-none}"
        printf 'PKG_STATUS=%s\n' "$INST_PKG_MANAGER_STATUS"
        printf 'SHELL=%s\n' "$INST_SHELL_PATH"
        printf 'BUSYBOX=%s\n' "${INST_BUSYBOX_VERSION:-none}"
        printf 'COMPAT=%s\n' "$(inst_compat_label)"
    } > "$_envf"
    {
        printf '/proc: %s\n' "$([ -d /proc ] && printf present || printf missing)"
        printf 'CGI dir: %s\n' "$INST_CGI_DIR"
        printf 'Install prefix: %s\n' "${GLINT_INSTALL_DIR:-${INSTALL_DIR:-/opt/glint-lite}}"
        printf 'Commands: %s\n' "$INST_DETECTED_COMMANDS"
    } > "$_fs"
    {
        printf 'Glint: %s\n' "$INST_GLIB_VERSION"
        printf 'Installer lib: %s\n' "$INST_VERSION"
        command -v lighttpd >/dev/null 2>&1 && lighttpd -v 2>&1 | head -1
        command -v nginx >/dev/null 2>&1 && nginx -v 2>&1 | head -1
        command -v apache2 >/dev/null 2>&1 && apache2 -v 2>&1 | head -1
    } > "$_ver" 2>/dev/null || true
    inst_github_issue_template > "$_issue"
    inst_sanitize_log_tail "$INST_LOG_FILE" 500 > "$_logcopy" 2>/dev/null || true

    if tar -czf "$_bundle" -C "$_dir" . 2>/dev/null; then
        inst_success "Support bundle: $_bundle"
        inst_log_pass "Support bundle: $_bundle"
        rm -rf "$_dir" 2>/dev/null || true
        printf '%s' "$_bundle"
        return 0
    fi
    rm -rf "$_dir" 2>/dev/null || true
    inst_error "Unable to create support bundle"
    return 1
}

inst_compat_stars() {
    _score=$1
    _i=1
    _out=""
    while [ "$_i" -le 5 ]; do
        if [ "$_i" -le "$_score" ]; then
            _out="${_out}★"
        else
            _out="${_out}☆"
        fi
        _i=$((_i + 1))
    done
    printf '%s' "$_out"
}

inst_compat_score() {
    _score=5
    case "$INST_COMPAT_TIER" in
        official) ;;
        community) _score=$((_score - 1)) ;;
        experimental) _score=$((_score - 2)) ;;
        best_effort) _score=$((_score - 2)) ;;
        *) _score=$((_score - 3)) ;;
    esac
    case "$INST_PKG_MANAGER_STATUS" in
        SUPPORTED) ;;
        PARTIALLY_SUPPORTED) _score=$((_score - 1)) ;;
        *) _score=$((_score - 2)) ;;
    esac
    if ! inst_command_exists lighttpd && ! inst_command_exists nginx \
        && ! inst_command_exists apache2 && ! inst_command_exists httpd; then
        _score=$((_score - 1))
    fi
    [ "$_score" -lt 1 ] && _score=1
    printf '%s' "$_score"
}

inst_print_compatibility_summary() {
    _score=$(inst_compat_score)
    _cgi_status="Supported"
    if ! inst_command_exists lighttpd && ! inst_command_exists nginx \
        && ! inst_command_exists apache2 && ! inst_command_exists httpd; then
        _cgi_status="Unknown"
    fi
    printf 'Compatibility Summary\n'
    printf '%s\n\n' "$(inst_compat_stars "$_score")"
    inst_summary_row "Operating System" "$OS_NAME"
    inst_summary_row "" "$(inst_compat_label)"
    inst_summary_row "Package Manager" "${PKG_MANAGER:-none}"
    inst_summary_row "" "$(inst_pkg_status_label)"
    inst_summary_row "Web Server" "$INST_WS_LIST"
    inst_summary_row "Filesystem" "$([ -d /proc ] && printf Supported || printf Unknown)"
    inst_summary_row "CGI" "$_cgi_status"
    printf '\n'
    if [ "$_score" -ge 4 ]; then
        printf 'Result\nFully Compatible\n'
    elif [ "$_score" -ge 3 ]; then
        printf 'Result\nLikely Compatible\n'
        printf '\nRecommendation\nWorks but not officially validated.\n'
    else
        printf 'Result\nCompatibility Uncertain\n'
        printf '\nRecommendation\nGenerate a report: glintctl report\n'
    fi
}

inst_generate_system_report() {
    _out="${1:-/tmp/glint-lite-system-report.txt}"
    _mem=$(inst_mem_total_mb)
    _cpu=$(inst_cpu_model)

    {
        printf 'Glint Lite System Report\n'
        printf 'Date: %s\n\n' "$(inst_timestamp)"
        printf 'Installer Version: %s\n' "$INST_VERSION"
        printf 'Glint Version: %s\n' "$INST_GLIB_VERSION"
        printf 'OS: %s (%s)\n' "$OS_NAME" "$OS_ID"
        printf 'Kernel: %s\n' "$INST_KERNEL"
        printf 'Architecture: %s\n' "$INST_ARCH"
        printf 'Init: %s\n' "$INIT_SYSTEM"
        printf 'Package Manager: %s (%s)\n' "${PKG_MANAGER:-none}" "$INST_PKG_MANAGER_STATUS"
        printf 'Web Server: %s\n' "$INST_WS_LIST"
        printf 'Shell: %s\n' "$INST_SHELL_PATH"
        printf 'BusyBox: %s\n' "${INST_BUSYBOX_VERSION:-none}"
        printf 'Filesystem: /proc=%s\n' "$([ -d /proc ] && printf yes || printf no)"
        printf 'CGI Directory: %s\n' "$INST_CGI_DIR"
        printf 'Install Prefix: %s\n' "${INSTALL_DIR:-/opt/glint-lite}"
        printf 'Detected Commands: %s\n' "$INST_DETECTED_COMMANDS"
        printf 'CPU: %s\n' "$_cpu"
        printf 'Memory: %s\n' "$_mem"
        printf '\n--- Package Versions ---\n'
        command -v lighttpd >/dev/null 2>&1 && lighttpd -v 2>&1 | head -1
        command -v nginx >/dev/null 2>&1 && nginx -v 2>&1 | head -1
        command -v apache2 >/dev/null 2>&1 && apache2 -v 2>&1 | head -1
        command -v httpd >/dev/null 2>&1 && httpd -v 2>&1 | head -1
        printf '\n--- Installer Log (sanitized) ---\n'
        inst_sanitize_log_tail "$INST_LOG_FILE" 80
    } > "$_out"
    inst_success "System report: $_out"
    printf '%s' "$_out"
}

# platform_detect_* API is provided by shared/platform/*.sh (loaded above).

platform_init() {
    _ver=${1:-unknown}
    _root=${2:-.}
    INST_GLIB_VERSION="$_ver"
    INST_REPO_ROOT="$_root"
    INST_VERSION="${INST_VERSION:-$_ver}"
    INST_LOG_FILE="${INST_LOG_FILE:-/tmp/glint-platform.log}"
    : >> "$INST_LOG_FILE" 2>/dev/null || INST_LOG_FILE="/tmp/glint-platform.log"
    inst_detect_colors
}

platform_print_compatibility_summary() { inst_print_compatibility_summary; }
platform_print_privacy_notice() { inst_print_privacy_notice; }
platform_generate_support_bundle() { inst_generate_support_bundle "$@"; }
platform_show_github_issue_helper() { inst_show_github_issue_helper "$@"; }

# Shared helper aliases for gradual migration from lib/common.sh.
html_escape() { shared_html_escape "$@"; }
html_attr_escape() { shared_html_attr_escape "$@"; }
json_escape() { shared_json_escape "$@"; }
format_bytes() { shared_format_bytes "$@"; }
format_uptime() { shared_format_uptime "$@"; }
format_architecture() { shared_format_architecture_label "$@"; }
