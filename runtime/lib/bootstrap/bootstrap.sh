# Glint Lite runtime bootstrap — single lifecycle entry (P1.1+)

glint_boot_trace() {
    [ "${GLINT_TRACE:-0}" = 1 ] || return 0
    printf '[BOOT] %s\n' "$*" >&2
}

glint_platform_init() {
    platform_load
}

glint_runtime_bootstrap() {
    if [ -n "${GLINT_RUNTIME_BOOTSTRAPPED:-}" ]; then
        glint_boot_trace 'runtime bootstrap (already done)'
        return 0
    fi
    if [ -z "${GLINT_ROOT:-}" ]; then
        printf 'glint_runtime_bootstrap: GLINT_ROOT is not set\n' >&2
        return 1
    fi

    glint_boot_trace 'runtime bootstrap'

    # shellcheck disable=SC1091
    . "${GLINT_ROOT}/lib/platform/load.sh"
    glint_boot_trace 'platform'
    glint_platform_init || return 1

    glint_boot_trace 'context'
    glint_context_init || return 1

    # shellcheck disable=SC1091
    . "${GLINT_ROOT}/lib/capabilities/load.sh"
    glint_boot_trace 'capabilities'
    glint_capability_init || return 1

    glint_boot_trace 'cache'
    glint_cache_init || return 1

    glint_boot_trace 'state'
    glint_state_init || return 1

    glint_boot_trace 'logger'
    glint_logger_init || return 1

    glint_boot_trace 'security'
    runtime_security_init || return 1

    GLINT_RUNTIME_BOOTSTRAPPED=1
    glint_boot_trace 'done'
    return 0
}

glint_init() {
    if [ -n "${GLINT_INITIALIZED:-}" ]; then
        glint_boot_trace 'glint_init() (already initialized)'
        return 0
    fi
    if [ -z "${GLINT_ROOT:-}" ]; then
        printf 'glint_init: GLINT_ROOT is not set\n' >&2
        exit 1
    fi

    glint_boot_trace 'glint_init()'

    GLINT_CONFIG="${GLINT_CONFIG:-${GLINT_ROOT}/config/glint-lite.conf}"
    GLINT_DATA="${GLINT_DATA:-${GLINT_ROOT}/data}"
    GLINT_CACHE="${GLINT_CACHE:-${GLINT_DATA}/cache}"
    GLINT_CACHE_HITS=${GLINT_CACHE_HITS:-0}
    GLINT_CACHE_MISSES=${GLINT_CACHE_MISSES:-0}
    GLINT_CMD_COUNT=${GLINT_CMD_COUNT:-0}
    GLINT_PERF_SECTIONS=${GLINT_PERF_SECTIONS:-}

    mkdir -p "${GLINT_DATA}" "${GLINT_CACHE}" 2>/dev/null || true
    load_config

    glint_runtime_bootstrap || exit 1

    GLINT_INITIALIZED=1
    return 0
}
