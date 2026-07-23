# Environment detection (kernel, shell, busybox, CGI paths).

PLATFORM_KERNEL=""
PLATFORM_SHELL_PATH=""
PLATFORM_BUSYBOX_VERSION=""
PLATFORM_CGI_DIR=""
PLATFORM_DETECTED_COMMANDS=""

platform_detect_kernel() {
    PLATFORM_KERNEL=$(uname -r 2>/dev/null || printf 'unknown')
    INST_KERNEL="$PLATFORM_KERNEL"
}

platform_detect_shell() {
    PLATFORM_SHELL_PATH="${SHELL:-/bin/sh}"
    if [ -L "$PLATFORM_SHELL_PATH" ] 2>/dev/null; then
        PLATFORM_SHELL_PATH=$(readlink "$PLATFORM_SHELL_PATH" 2>/dev/null \
            || printf '%s' "$PLATFORM_SHELL_PATH")
    fi
    if [ -z "$PLATFORM_SHELL_PATH" ] || [ ! -x "$PLATFORM_SHELL_PATH" ] 2>/dev/null; then
        PLATFORM_SHELL_PATH="/bin/sh"
    fi
    INST_SHELL_PATH="$PLATFORM_SHELL_PATH"
}

platform_detect_busybox() {
    PLATFORM_BUSYBOX_VERSION=""
    if shared_command_exists busybox; then
        PLATFORM_BUSYBOX_VERSION=$(busybox 2>/dev/null | head -1)
        [ -n "$PLATFORM_BUSYBOX_VERSION" ] || PLATFORM_BUSYBOX_VERSION="present"
    fi
    INST_BUSYBOX_VERSION="$PLATFORM_BUSYBOX_VERSION"
}

platform_detect_cgi_directory() {
    _dir=""
    PLATFORM_CGI_DIR="/usr/lib/cgi-bin"
    _dir=$(shared_first_existing_dir \
        /usr/lib/cgi-bin \
        /var/www/localhost/cgi-bin \
        /srv/www/cgi-bin) || true
    if [ -n "$_dir" ]; then
        PLATFORM_CGI_DIR="$_dir"
    fi
    INST_CGI_DIR="$PLATFORM_CGI_DIR"
}

platform_collect_detected_commands() {
    _cmds=""
    _c=""
    for _c in sh awk sed grep curl wget lighttpd nginx apache2 httpd caddy \
        systemctl rc-service fcgiwrap openssl htpasswd; do
        if shared_command_exists "$_c"; then
            _cmds="${_cmds}${_cmds:+, }${_c}"
        fi
    done
    PLATFORM_DETECTED_COMMANDS="$_cmds"
    INST_DETECTED_COMMANDS="$_cmds"
}

platform_mem_total_mb() {
    if [ -r /proc/meminfo ]; then
        awk '/MemTotal:/ { printf "%d MB\n", $2 / 1024 }' /proc/meminfo 2>/dev/null
        return 0
    fi
    printf 'unknown\n'
}

platform_cpu_model() {
    if [ -r /proc/cpuinfo ]; then
        awk -F: '/model name/ { print $2; exit }' /proc/cpuinfo 2>/dev/null \
            | sed 's/^[[:space:]]*//' || printf 'unknown\n'
        return 0
    fi
    printf 'unknown\n'
}
