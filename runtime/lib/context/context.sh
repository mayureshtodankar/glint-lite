# Runtime context — set once at init; read-only thereafter (P1.2)

_glint_context_security_mode() {
    # Placeholder until runtime_security_init runs after capabilities/logger.
    # Prefer selinuxfs without spawning tools (contracts: detection in context).
    if [ -r /sys/fs/selinux/enforce ] 2>/dev/null; then
        _v=$(cat /sys/fs/selinux/enforce 2>/dev/null) || _v=""
        case "$_v" in
            1) printf 'selinux:enforcing' ;;
            0) printf 'selinux:permissive' ;;
            *) printf 'selinux:unknown' ;;
        esac
        return 0
    fi
    if [ -d /sys/kernel/security/apparmor ] 2>/dev/null; then
        printf 'apparmor:present'
        return 0
    fi
    printf 'none'
}

_glint_context_arch() {
    uname -m 2>/dev/null || printf 'unknown'
}

glint_context_init() {
    if [ -n "${GLINT_CONTEXT_READY:-}" ]; then
        return 0
    fi

    GLINT_RUNTIME_ROOT="${GLINT_ROOT:-}"
    GLINT_RUNTIME_ETC="${GLINT_CONFIG:-${GLINT_ROOT}/config/glint-lite.conf}"
    GLINT_RUNTIME_VAR="${GLINT_DATA:-${GLINT_ROOT}/data}"
    GLINT_RUNTIME_CACHE="${GLINT_CACHE:-${GLINT_RUNTIME_VAR}/cache}"
    GLINT_RUNTIME_WEBROOT="${GLINT_ROOT}/static"
    GLINT_RUNTIME_SESSION="${GLINT_SESSION_ID:-${REMOTE_ADDR:-}}"
    GLINT_RUNTIME_REQUEST_ID="${GLINT_REQUEST_ID:-${REQUEST_ID:-$$}}"

    GLINT_PLATFORM=$(platform_os_pretty 2>/dev/null) || GLINT_PLATFORM=unknown
    GLINT_PLATFORM_ID=$(platform_os_id 2>/dev/null) || GLINT_PLATFORM_ID=unknown
    GLINT_ARCH=$(_glint_context_arch)
    GLINT_INIT=$(init_detect 2>/dev/null) || GLINT_INIT=unknown
    GLINT_SECURITY=$(_glint_context_security_mode)
    GLINT_RUNTIME_USER=$(id -un 2>/dev/null) || GLINT_RUNTIME_USER=${USER:-unknown}
    GLINT_PKG_MANAGER=$(platform_pkg_manager 2>/dev/null) || GLINT_PKG_MANAGER=unknown

    GLINT_CONTEXT_READY=1
    return 0
}

glint_context_get() {
    _key=$1
    case "$_key" in
        root) printf '%s' "${GLINT_RUNTIME_ROOT:-}" ;;
        etc) printf '%s' "${GLINT_RUNTIME_ETC:-}" ;;
        var) printf '%s' "${GLINT_RUNTIME_VAR:-}" ;;
        cache) printf '%s' "${GLINT_RUNTIME_CACHE:-}" ;;
        webroot) printf '%s' "${GLINT_RUNTIME_WEBROOT:-}" ;;
        platform) printf '%s' "${GLINT_PLATFORM:-}" ;;
        arch) printf '%s' "${GLINT_ARCH:-}" ;;
        init) printf '%s' "${GLINT_INIT:-}" ;;
        security) printf '%s' "${GLINT_SECURITY:-}" ;;
        user) printf '%s' "${GLINT_RUNTIME_USER:-}" ;;
        *) return 1 ;;
    esac
}
