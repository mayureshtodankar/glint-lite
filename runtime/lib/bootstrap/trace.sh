# Central trace and debug implementation (GLINT_TRACE=1 / GLINT_DEBUG=1)

glint_trace_enabled() {
    [ "${GLINT_TRACE:-0}" = 1 ] || [ "${DEBUG:-0}" = 1 ] || [ "${GLINT_DEBUG:-0}" = 1 ]
}

glint_debug_enabled() {
    [ "${DEBUG:-0}" = 1 ] || [ "${GLINT_DEBUG:-0}" = 1 ]
}

glint_trace() {
    _component=${1:-runtime}
    shift
    glint_trace_enabled || return 0
    printf 'glint-trace [%s]: %s\n' "$_component" "$*" >&2
}

glint_debug() {
    _component=${1:-runtime}
    shift
    glint_debug_enabled || return 0
    printf 'glint-debug [%s]: %s\n' "$_component" "$*" >&2
}
