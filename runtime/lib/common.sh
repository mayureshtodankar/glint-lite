# Glint Lite runtime common entry — bootstrap, cache, render, platform.
# Collectors are loaded separately by CGI scripts and glintctl.

if [ -z "${GLINT_ROOT:-}" ]; then
    return 0 2>/dev/null || true
fi

# shellcheck disable=SC1091
. "${GLINT_ROOT}/lib/bootstrap/load.sh"
# shellcheck disable=SC1091
. "${GLINT_ROOT}/lib/cache/load.sh"
# shellcheck disable=SC1091
. "${GLINT_ROOT}/lib/context/load.sh"
# shellcheck disable=SC1091
. "${GLINT_ROOT}/lib/state/load.sh"
# shellcheck disable=SC1091
. "${GLINT_ROOT}/lib/logging/load.sh"
# shellcheck disable=SC1091
. "${GLINT_ROOT}/lib/security/load.sh"
# shellcheck disable=SC1091
. "${GLINT_ROOT}/lib/render/load.sh"
