# Glint Lite bootstrap helpers — config and path accessors

glint_root() {
    printf '%s' "${GLINT_ROOT:-}"
}

load_config() {
    REFRESH_INTERVAL=30
    CACHE_TTL=5
    STATIC_URL="/glint/static"
    POWER_ACTIONS=0
    MONITOR_SERVICES=""
    AUTO_DETECT_SERVICES=1
    HTTP_AUTH=0
    LAN_ONLY=0
    CRITICAL_SERVICES=""
    ABOUT_GITHUB_URL="https://github.com/mayureshtodankar/glint-lite"
    ABOUT_DOCS_URL="https://mayureshtodankar.com/glint"
    ABOUT_DONATE_URL=""
    CPU_WARN=70
    CPU_CRIT=90
    MEM_WARN=80
    MEM_CRIT=95
    DISK_WARN=80
    DISK_CRIT=90
    TEMP_WARN=70
    TEMP_CRIT=80

    if [ -r "${GLINT_CONFIG}" ]; then
        # shellcheck disable=SC1090
        . "${GLINT_CONFIG}"
    fi

    if [ -n "${GLINT_VERSION_OVERRIDE:-}" ]; then
        GLINT_VERSION="$GLINT_VERSION_OVERRIDE"
    fi
}
