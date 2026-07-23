# Safe execution helpers for Glint Lite runtime
# Trace/debug: see runtime/lib/bootstrap/trace.sh (single definition)

glint_debug_enabled() {
    [ "${DEBUG:-0}" = 1 ] || [ "${GLINT_DEBUG:-0}" = 1 ]
}

safe_read() {
    _path=$1
    [ -n "$_path" ] && [ -r "$_path" ] || return 1
    cat "$_path" 2>/dev/null
}

safe_exec() {
    "$@" 2>/dev/null
}

safe_command() {
    safe_exec "$@" || true
}

safe_capture() {
    safe_exec "$@"
}
