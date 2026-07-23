# Shared helpers for glintctl doctor (read-only) and repair (mutating).

GLINT_MAINT_PASS=0
GLINT_MAINT_WARN=0
GLINT_MAINT_FAIL=0
GLINT_REPAIR_CHANGED=0
GLINT_REPAIR_BACKEND=none

glint_maint_reset_counters() {
    GLINT_MAINT_PASS=0
    GLINT_MAINT_WARN=0
    GLINT_MAINT_FAIL=0
    GLINT_REPAIR_CHANGED=0
}

glint_maint_section() {
    printf '\n%s\n' "$1"
}

glint_maint_ok() {
    printf '  ✓ %s\n' "$1"
    GLINT_MAINT_PASS=$((GLINT_MAINT_PASS + 1))
}

glint_maint_warn() {
    printf '  ! %s\n' "$1"
    GLINT_MAINT_WARN=$((GLINT_MAINT_WARN + 1))
}

glint_maint_fail() {
    printf '  ✗ %s\n' "$1"
    GLINT_MAINT_FAIL=$((GLINT_MAINT_FAIL + 1))
}

glint_maint_reason() {
    printf '    Reason\n'
    printf '      %s\n' "$1"
}

glint_maint_suggest() {
    printf '    Suggested Fix\n'
    printf '      %s\n' "$1"
}

glint_maint_repair_ok() {
    printf '  ✓ %s\n' "$1"
}

glint_maint_repair_skip() {
    printf '  · %s\n' "$1"
}

glint_maint_repair_fail() {
    printf '  ✗ %s\n' "$1"
}

glint_maint_mark_changed() {
    GLINT_REPAIR_CHANGED=$((GLINT_REPAIR_CHANGED + 1))
}

glint_maint_is_root() {
    [ "$(id -u 2>/dev/null || printf 1)" -eq 0 ]
}

glint_maint_require_root() {
    if ! glint_maint_is_root; then
        printf 'glintctl: %s requires root privileges\n' "$1" >&2
        printf 'Try: sudo glintctl %s\n' "$1" >&2
        return 1
    fi
    return 0
}

glint_maint_web_user() {
    _user=""
    _ws=""

    if [ -n "${GLINT_WEB_USER:-}" ] && id "${GLINT_WEB_USER}" >/dev/null 2>&1; then
        printf '%s' "${GLINT_WEB_USER}"
        return 0
    fi

    # Prefer the active web server's process user (never first-match across
    # leftover accounts from prior installs — that broke SUSE Apache).
    _ws=$(detect_web_server 2>/dev/null || printf 'unknown')
    case "$_ws" in
        apache)
            if id wwwrun >/dev/null 2>&1; then
                # SUSE/openSUSE Apache
                printf 'wwwrun'
                return 0
            fi
            if id www-data >/dev/null 2>&1; then
                printf 'www-data'
                return 0
            fi
            if id apache >/dev/null 2>&1; then
                printf 'apache'
                return 0
            fi
            if id httpd >/dev/null 2>&1; then
                printf 'httpd'
                return 0
            fi
            ;;
        nginx)
            if id nginx >/dev/null 2>&1; then
                printf 'nginx'
                return 0
            fi
            if id www-data >/dev/null 2>&1; then
                printf 'www-data'
                return 0
            fi
            ;;
        lighttpd)
            if id lighttpd >/dev/null 2>&1; then
                printf 'lighttpd'
                return 0
            fi
            if id www-data >/dev/null 2>&1; then
                printf 'www-data'
                return 0
            fi
            ;;
    esac

    # Fallback when backend unknown: common process users only.
    for _user in www-data wwwrun nginx lighttpd apache httpd; do
        if id "$_user" >/dev/null 2>&1; then
            printf '%s' "$_user"
            return 0
        fi
    done
    return 1
}

glint_maint_apache_group_from_conf() {
    _conf=""
    _line=""
    _group=""

    for _conf in \
        /etc/apache2/uid.conf \
        /etc/apache2/apache2.conf \
        /etc/httpd/conf/httpd.conf \
        /etc/httpd/conf.d/userdir.conf
    do
        [ -r "$_conf" ] || continue
        _line=$(grep -E '^[[:space:]]*Group[[:space:]]+' "$_conf" 2>/dev/null | head -1) || true
        [ -n "$_line" ] || continue
        _group=$(printf '%s\n' "$_line" | awk '{
            g = $2
            gsub(/["'\'']/, "", g)
            sub(/#.*/, "", g)
            gsub(/[[:space:]]+$/, "", g)
            print g
        }')
        if [ -n "$_group" ] && getent group "$_group" >/dev/null 2>&1; then
            printf '%s' "$_group"
            return 0
        fi
    done
    return 1
}

glint_maint_web_group() {
    _user=""
    _group=""
    _ws=""

    # Apache workers often drop to Group "www" (SUSE) which differs from
    # id -gn wwwrun. AuthUserFile and data dirs must use that group or
    # Apache returns HTTP 500 on unreadable credentials.
    _ws=$(detect_web_server 2>/dev/null || printf 'unknown')
    case "$_ws" in
        apache)
            if _group=$(glint_maint_apache_group_from_conf); then
                printf '%s' "$_group"
                return 0
            fi
            if id wwwrun >/dev/null 2>&1 && getent group www >/dev/null 2>&1; then
                printf 'www'
                return 0
            fi
            ;;
    esac

    _user=$(glint_maint_web_user) || return 1
    _group=$(id -gn "$_user" 2>/dev/null) || _group=""
    if [ -z "$_group" ]; then
        _group=$_user
    fi
    printf '%s' "$_group"
    return 0
}

glint_maint_backend() {
    _ws=$(detect_web_server 2>/dev/null || printf 'unknown')
    case "$_ws" in
        lighttpd|nginx|apache) printf '%s' "$_ws" ;;
        *) printf 'none' ;;
    esac
}

glint_maint_now_ms() {
    # Best-effort millisecond clock; falls back to seconds*1000.
    if command -v date >/dev/null 2>&1; then
        _ns=$(date +%s%N 2>/dev/null || printf '')
        case "$_ns" in
            ''|*N*) printf '%s000' "$(date +%s 2>/dev/null || printf 0)" ;;
            *) printf '%s' "$((_ns / 1000000))" ;;
        esac
        return 0
    fi
    printf '0'
}

glint_maint_log() {
    _op=$1
    _resource=$2
    _result=$3
    _duration_ms=$4
    _backend=${5:-${GLINT_REPAIR_BACKEND:-none}}
    _msg=${6:-}

    if [ -z "$_msg" ]; then
        _msg="${_op} ${_resource}"
    fi

    if type glint_log_info >/dev/null 2>&1; then
        glint_log_info repair "$_resource" "$_backend" "$_op" \
            "$_result" "$_op" "$_duration_ms" "$_msg"
    fi

    if type log_activity >/dev/null 2>&1; then
        log_activity "REPAIR" "${_op} ${_resource}=${_result} backend=${_backend} duration_ms=${_duration_ms}"
    fi
}

glint_maint_ensure_selinux_lib() {
    if type selinux_glint_mode >/dev/null 2>&1; then
        return 0
    fi
    if [ -f "${GLINT_ROOT}/lib/selinux.sh" ]; then
        # shellcheck disable=SC1091
        . "${GLINT_ROOT}/lib/selinux.sh"
    fi
}

glint_maint_cgi_symlink_candidates() {
    printf '%s\n' \
        /usr/lib/cgi-bin/glint \
        /usr/lib64/cgi-bin/glint \
        /var/www/cgi-bin/glint \
        /srv/www/cgi-bin/glint
}

glint_maint_find_cgi_symlink() {
    _path=""
    while IFS= read -r _path; do
        [ -n "$_path" ] || continue
        if [ -L "$_path" ] || [ -d "$_path" ]; then
            printf '%s' "$_path"
            return 0
        fi
    done <<EOF
$(glint_maint_cgi_symlink_candidates)
EOF
    return 1
}

glint_maint_config_installed() {
    _ws=$(detect_web_server 2>/dev/null || printf 'unknown')
    case "$_ws" in
        lighttpd)
            [ -f /etc/lighttpd/conf-available/95-glint-lite.conf ] \
                || [ -f /etc/lighttpd/conf-enabled/95-glint-lite.conf ] \
                || [ -f /etc/lighttpd/conf.d/glint-lite.conf ]
            ;;
        nginx)
            [ -f /etc/nginx/snippets/glint-lite.conf ] \
                || [ -f /etc/nginx/conf.d/glint-lite.conf ]
            ;;
        apache)
            [ -f /etc/apache2/conf-available/glint-lite.conf ] \
                || [ -f /etc/apache2/conf.d/glint-lite.conf ] \
                || [ -f /etc/httpd/conf.d/glint-lite.conf ]
            ;;
        *)
            return 1
            ;;
    esac
}

glint_maint_auth_file() {
    for _f in \
        "${GLINT_ROOT}/config/htpasswd" \
        /etc/nginx/glint-lite.htpasswd \
        /etc/apache2/glint-lite.htpasswd \
        /etc/httpd/glint-lite.htpasswd \
        /etc/lighttpd/glint-lite.htpasswd
    do
        if [ -f "$_f" ]; then
            printf '%s' "$_f"
            return 0
        fi
    done
    return 1
}

glint_maint_cache_stale() {
    _file=""
    _ver=""
    _stale=0

    [ -d "${GLINT_CACHE}" ] || return 1
    for _file in "${GLINT_CACHE}"/*; do
        [ -f "$_file" ] || continue
        case "$_file" in
            *.sig|*.tmp) continue ;;
        esac
        _ver=$(sed -n '3p' "$_file" 2>/dev/null || printf '')
        if [ -n "$_ver" ] && [ "$_ver" != "${COLLECTOR_VERSION:-1}" ] 2>/dev/null; then
            _stale=1
            break
        fi
    done
    [ "$_stale" -eq 1 ]
}

glint_maint_summary() {
    printf '\nSummary\n'
    printf '  Passed   %s\n' "${GLINT_MAINT_PASS}"
    printf '  Warnings %s\n' "${GLINT_MAINT_WARN}"
    printf '  Failed   %s\n' "${GLINT_MAINT_FAIL}"
    if [ -n "${1:-}" ]; then
        printf '  Elapsed  %ss\n' "$1"
    fi
}
