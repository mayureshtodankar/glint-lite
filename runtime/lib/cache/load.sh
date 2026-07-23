# Runtime cache loader

# shellcheck disable=SC1091
. "${GLINT_ROOT}/lib/cache/core.sh"
# shellcheck disable=SC1091
. "${GLINT_ROOT}/lib/cache/registry.sh"

glint_cache_init() {
    if [ -n "${GLINT_CACHE_INITIALIZED:-}" ]; then
        return 0
    fi
    if [ -z "${GLINT_CACHE:-}" ]; then
        printf 'glint_cache_init: GLINT_CACHE is not set\n' >&2
        return 1
    fi
    mkdir -p "${GLINT_CACHE}" 2>/dev/null || true
    GLINT_CACHE_HITS=${GLINT_CACHE_HITS:-0}
    GLINT_CACHE_MISSES=${GLINT_CACHE_MISSES:-0}
    GLINT_CACHE_INITIALIZED=1
    return 0
}

# Public aliases (P1.4)
cache_init() {
    glint_cache_init
}

cache_expired() {
    _key=$1
    _ttl=${2:-${CACHE_TTL:-5}}
    if cache_valid "$_key" "$_ttl"; then
        return 1
    fi
    return 0
}

cache_cleanup() {
    _key=$1
    cache_delete "$_key"
}
