# Shared helpers for Glint Lite release pipeline (POSIX sh).
# shellcheck shell=sh
# Callers must set RELEASE_ROOT and RELEASE_DIR before sourcing, or call
# release_lib_init with the path to tools/release/.

release_lib_init() {
    _here=${1:-}
    if [ -n "$_here" ]; then
        RELEASE_DIR=$(CDPATH= cd -- "$_here" && pwd)
        RELEASE_ROOT=$(CDPATH= cd -- "${RELEASE_DIR}/../.." && pwd)
    fi
    RELEASE_DIR=${RELEASE_DIR:-}
    RELEASE_ROOT=${RELEASE_ROOT:-}
    if [ -z "$RELEASE_ROOT" ] || [ -z "$RELEASE_DIR" ]; then
        printf 'release_lib_init: RELEASE_ROOT/RELEASE_DIR not set\n' >&2
        return 1
    fi
    RELEASE_OUT=${RELEASE_OUT:-${RELEASE_ROOT}/release}
    RELEASE_LOG=${RELEASE_LOG:-${RELEASE_OUT}/release.log}
    RELEASE_STAGE_RESULTS=${RELEASE_STAGE_RESULTS:-${RELEASE_OUT}/.stage-results.tmp}
    mkdir -p "$RELEASE_OUT" 2>/dev/null || true
}

release_version() {
    _ver=""
    if [ -f "${RELEASE_ROOT}/runtime/lib/bootstrap/version.sh" ]; then
        _ver=$(awk -F= '/^GLINT_VERSION=/{
            gsub(/"/, "", $2)
            gsub(/'\''/, "", $2)
            print $2
            exit
        }' "${RELEASE_ROOT}/runtime/lib/bootstrap/version.sh")
    fi
    if [ -z "$_ver" ] && [ -f "${RELEASE_ROOT}/installer/install.sh" ]; then
        _ver=$(awk -F= '/^GLINT_VERSION=/{
            gsub(/"/, "", $2)
            gsub(/'\''/, "", $2)
            print $2
            exit
        }' "${RELEASE_ROOT}/installer/install.sh")
    fi
    printf '%s' "${_ver:-unknown}"
}

release_now() {
    date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || printf 'unknown'
}

release_epoch() {
    date +%s 2>/dev/null || printf '0'
}

release_log() {
    _msg=$*
    printf '[%s] %s\n' "$(release_now)" "$_msg" >> "${RELEASE_LOG}" 2>/dev/null || true
}

release_stage_begin() {
    RELEASE_STAGE_NAME=$1
    RELEASE_STAGE_START=$(release_epoch)
    release_log "STAGE START: ${RELEASE_STAGE_NAME}"
    printf '\n── %s ──\n' "$RELEASE_STAGE_NAME"
}

release_stage_end() {
    _status=$1
    _rc=${2:-0}
    _end=$(release_epoch)
    _dur=$((_end - RELEASE_STAGE_START))
    if [ "$_dur" -lt 0 ] 2>/dev/null; then
        _dur=0
    fi
    release_log "STAGE END: ${RELEASE_STAGE_NAME} status=${_status} rc=${_rc} duration=${_dur}s"
    printf '  Result: %s (%ss, rc=%s)\n' "$_status" "$_dur" "$_rc"
    printf '%s|%s|%s|%s\n' "$RELEASE_STAGE_NAME" "$_status" "$_rc" "$_dur" \
        >> "${RELEASE_STAGE_RESULTS}"
}

release_fail() {
    printf '  FAIL  %s\n' "$1" >&2
    release_log "FAIL: $1"
}

release_pass() {
    printf '  PASS  %s\n' "$1"
    release_log "PASS: $1"
}

release_warn() {
    printf '  WARN  %s\n' "$1"
    release_log "WARN: $1"
}

release_skip() {
    printf '  SKIP  %s\n' "$1"
    release_log "SKIP: $1"
}

# True if path is an approved location for package-manager / init / SELinux tools.
release_platform_path_ok() {
    _rel=$1
    case "$_rel" in
        runtime/lib/platform/*|runtime/lib/security/*|runtime/lib/capabilities/*) return 0 ;;
        runtime/lib/collectors/services/*|runtime/lib/diagnostics/*|runtime/lib/maintenance/*) return 0 ;;
        installer/lib/system/*|installer/lib/web/backends/*) return 0 ;;
        installer/lib/web/webserver.sh|installer/lib/web/auth.sh) return 0 ;;
        installer/lib/workflow/*|installer/install.sh|installer/uninstall.sh) return 0 ;;
        extras/*|tools/*|tests/*|shared/*) return 0 ;;
        runtime/glintctl) return 0 ;;
        *) return 1 ;;
    esac
}
