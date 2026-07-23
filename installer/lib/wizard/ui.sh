# Installer and glintctl terminal UI helpers (colors and formatted output).
# Not part of the shared layer — product-specific presentation only.

inst_detect_colors() {
    if [ -n "${NO_COLOR:-}" ] || ! test -t 1 || [ "${TERM:-}" = "dumb" ]; then
        C_RESET=""; C_BOLD=""; C_BLUE=""; C_GREEN=""; C_YELLOW=""; C_RED=""; C_CYAN=""; C_DIM=""
        return
    fi
    ESC=$(printf '\033')
    C_RESET="${ESC}[0m"
    C_BOLD="${ESC}[1m"
    C_BLUE="${ESC}[34m"
    C_GREEN="${ESC}[32m"
    C_YELLOW="${ESC}[33m"
    C_RED="${ESC}[31m"
    C_CYAN="${ESC}[36m"
    C_DIM="${ESC}[2m"
}

inst_separator() {
    printf '%s\n' '──────────────────────────────'
}

inst_section() {
    printf '\n%s▶ %s%s\n' "$C_BOLD$C_BLUE" "$1" "$C_RESET"
}

inst_info() {
    printf '  • %s\n' "$1"
}

inst_success() {
    printf '  %s✔ %s%s\n' "$C_GREEN" "$1" "$C_RESET"
}

inst_warn() {
    printf '  %s⚠ %s%s\n' "$C_YELLOW" "$1" "$C_RESET"
}

inst_error() {
    printf '  %s✖ %s%s\n' "$C_RED" "$1" "$C_RESET"
}

inst_success_kv() {
    _label=$1
    _value=$2
    printf '  %s✔ %-22s %s%s\n' "$C_GREEN" "$_label" "$_value" "$C_RESET"
}

inst_summary_row() {
    _label=$1
    _value=$2
    printf '%-18s %s\n' "$_label" "$_value"
}

inst_print_url_block() {
    _label=$1
    shift
    printf '%s\n' "$_label"
    while [ "$#" -gt 0 ]; do
        printf '  %s\n' "$1"
        shift
    done
}

inst_print_privacy_notice() {
    inst_separator
    inst_info "No information will be transmitted automatically."
    inst_info "Reports are generated locally."
    inst_info "You can inspect the report before sharing it."
    inst_info "Passwords, authentication credentials, private keys,"
    inst_info "and personal files are never collected."
    inst_separator
}

# Public UI aliases (installer and glintctl).
detect_colors() { inst_detect_colors; }
section() { inst_section "$@"; }
info() { inst_info "$@"; }
success() { inst_success "$@"; }
warn() { inst_warn "$@"; }
error() { inst_error "$@"; }
success_kv() { inst_success_kv "$@"; }
summary_row() { inst_summary_row "$@"; }
print_url_block() { inst_print_url_block "$@"; }
is_network_address() { shared_is_network_address "$@"; }

inst_timestamp() { shared_timestamp; }
inst_report_timestamp() { shared_report_timestamp; }

inst_log_write() { shared_log_write "$@"; }
inst_log_msg() { shared_log_info "$@"; }
inst_log_pass() { shared_log_pass "$@"; }
inst_log_warn() { shared_log_warn "$@"; }
inst_log_fail() { shared_log_fail "$@"; }

inst_sanitize_log_tail() { shared_sanitize_log_tail "$@"; }

inst_command_exists() { shared_command_exists "$@"; }
