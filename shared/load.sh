# Glint Lite shared library loader.
# shellcheck shell=sh
# Generic helpers only — no runtime collectors or installer workflow logic.
# Products source this file; shared must never source runtime or installer code.

if [ -z "${GLINT_SHARED_LOADED:-}" ]; then
    if [ -z "${GLINT_SHARED_ROOT:-}" ]; then
        case "$0" in
            */shared/load.sh)
                GLINT_SHARED_ROOT=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
                ;;
            *)
                printf 'shared/load.sh: set GLINT_SHARED_ROOT before sourcing\n' >&2
                return 1 2>/dev/null || exit 1
                ;;
        esac
    fi

    # shellcheck disable=SC1091
    . "${GLINT_SHARED_ROOT}/logging/core.sh"
    # shellcheck disable=SC1091
    . "${GLINT_SHARED_ROOT}/shell/command.sh"
    # shellcheck disable=SC1091
    . "${GLINT_SHARED_ROOT}/shell/escape.sh"
    # shellcheck disable=SC1091
    . "${GLINT_SHARED_ROOT}/shell/format.sh"
    # shellcheck disable=SC1091
    . "${GLINT_SHARED_ROOT}/shell/string.sh"
    # shellcheck disable=SC1091
    . "${GLINT_SHARED_ROOT}/filesystem/paths.sh"
    # shellcheck disable=SC1091
    . "${GLINT_SHARED_ROOT}/platform/arch.sh"
    # shellcheck disable=SC1091
    . "${GLINT_SHARED_ROOT}/platform/os-detect.sh"
    # shellcheck disable=SC1091
    . "${GLINT_SHARED_ROOT}/platform/init-detect.sh"
    # shellcheck disable=SC1091
    . "${GLINT_SHARED_ROOT}/platform/pkg-detect.sh"
    # shellcheck disable=SC1091
    . "${GLINT_SHARED_ROOT}/platform/webserver-detect.sh"
    # shellcheck disable=SC1091
    . "${GLINT_SHARED_ROOT}/platform/env-detect.sh"
    # shellcheck disable=SC1091
    . "${GLINT_SHARED_ROOT}/platform/selinux-detect.sh"
    # shellcheck disable=SC1091
    . "${GLINT_SHARED_ROOT}/platform/detect.sh"

    GLINT_SHARED_LOADED=1
fi
