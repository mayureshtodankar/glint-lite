# Glint Lite Internal Release Audit — shared helpers (POSIX sh)
# Internal developer tool only. Not part of the runtime product.

AUDIT_TOOL_VERSION="1.1.0"

# Expect AUDIT_DIR and AUDIT_ROOT to be set by audit.sh before sourcing.

audit_init() {
    AUDIT_TS=${AUDIT_TS:-$(date '+%Y%m%d-%H%M%S' 2>/dev/null || printf 'unknown')}
    AUDIT_DATE=${AUDIT_DATE:-$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || printf 'unknown')}
    AUDIT_VERSION=${AUDIT_VERSION:-unknown}
    AUDIT_MODE=${AUDIT_MODE:-full}
    AUDIT_RESULTS=${AUDIT_RESULTS:-${AUDIT_DIR}/reports/.audit-results-$$.tmp}
    AUDIT_STATS=${AUDIT_STATS:-${AUDIT_DIR}/reports/.audit-stats-$$.tmp}
    AUDIT_META=${AUDIT_META:-${AUDIT_DIR}/reports/.audit-meta-$$.tmp}
    AUDIT_CURRENT_CHECK=""
    AUDIT_CURRENT_STATUS="PASS"
    AUDIT_PASS_COUNT=0
    AUDIT_WARN_COUNT=0
    AUDIT_FAIL_COUNT=0
    AUDIT_CHECK_TOTAL=0
    AUDIT_START_EPOCH=${AUDIT_START_EPOCH:-$(date +%s 2>/dev/null || printf '0')}

    : > "$AUDIT_RESULTS"
    : > "$AUDIT_STATS"
    : > "$AUDIT_META"
}

audit_meta() {
    printf '%s|%s\n' "$1" "$2" >> "$AUDIT_META"
}

audit_collect_metadata() {
    _shell=${SHELL:-/bin/sh}
    _host=$(hostname 2>/dev/null || printf 'unknown')
    _os=$(uname -s 2>/dev/null || printf 'unknown')
    _kern=$(uname -r 2>/dev/null || printf 'unknown')
    _git_commit="n/a"
    _git_branch="n/a"

    if command -v git >/dev/null 2>&1 && git -C "$AUDIT_ROOT" rev-parse --git-dir >/dev/null 2>&1; then
        _git_commit=$(git -C "$AUDIT_ROOT" rev-parse --short HEAD 2>/dev/null || printf 'n/a')
        _git_branch=$(git -C "$AUDIT_ROOT" rev-parse --abbrev-ref HEAD 2>/dev/null || printf 'n/a')
    fi

    audit_meta "Audit Tool Version" "$AUDIT_TOOL_VERSION"
    audit_meta "Project Version" "${AUDIT_VERSION:-unknown}"
    audit_meta "Audit Mode" "${AUDIT_MODE:-full}"
    audit_meta "Git Commit" "$_git_commit"
    audit_meta "Git Branch" "$_git_branch"
    audit_meta "Hostname" "$_host"
    audit_meta "OS" "$_os"
    audit_meta "Kernel" "$_kern"
    audit_meta "Shell" "$_shell"
    audit_meta "Date" "$AUDIT_DATE"
    audit_meta "Project Root" "$AUDIT_ROOT"
}

audit_finalize_metadata() {
    _end=$(date +%s 2>/dev/null || printf '0')
    _dur=0
    if [ "$_end" -ge "$AUDIT_START_EPOCH" ] 2>/dev/null; then
        _dur=$((_end - AUDIT_START_EPOCH))
    fi
    audit_meta "Duration (seconds)" "$_dur"
}

audit_detect_version() {
    _ver=""

    if [ -r "${AUDIT_ROOT}/lib/common.sh" ]; then
        _ver=$(grep '^GLINT_VERSION=' "${AUDIT_ROOT}/lib/common.sh" 2>/dev/null \
            | head -n 1 \
            | sed 's/^GLINT_VERSION=//;s/"//g;s/'"'"'//g')
    fi
    if [ -z "$_ver" ] && [ -r "${AUDIT_ROOT}/install.sh" ]; then
        _ver=$(grep '^GLINT_VERSION=' "${AUDIT_ROOT}/install.sh" 2>/dev/null \
            | head -n 1 \
            | sed 's/^GLINT_VERSION=//;s/"//g;s/'"'"'//g')
    fi
    AUDIT_VERSION=${_ver:-unknown}
}

audit_check_begin() {
    AUDIT_CURRENT_CHECK=$1
    AUDIT_CURRENT_STATUS="PASS"
}

audit_detail() {
    _status=$1
    _msg=$2

    printf 'DETAIL|%s|%s|%s\n' "$AUDIT_CURRENT_CHECK" "$_status" "$_msg" >> "$AUDIT_RESULTS"

    case "$_status" in
        FAIL)
            AUDIT_CURRENT_STATUS="FAIL"
            ;;
        WARN)
            if [ "$AUDIT_CURRENT_STATUS" != "FAIL" ]; then
                AUDIT_CURRENT_STATUS="WARN"
            fi
            ;;
    esac
}

audit_pass() {
    audit_detail PASS "$1"
}

audit_warn() {
    audit_detail WARN "$1"
}

audit_fail() {
    audit_detail FAIL "$1"
}

audit_check_end() {
    [ -n "$AUDIT_CURRENT_CHECK" ] || return 0
    printf 'CHECK|%s|%s|\n' "$AUDIT_CURRENT_CHECK" "$AUDIT_CURRENT_STATUS" >> "$AUDIT_RESULTS"
    AUDIT_CURRENT_CHECK=""
    AUDIT_CURRENT_STATUS="PASS"
}

audit_aggregate_results() {
    AUDIT_PASS_COUNT=0
    AUDIT_WARN_COUNT=0
    AUDIT_FAIL_COUNT=0
    AUDIT_CHECK_TOTAL=0

    while IFS='|' read -r _type _name _status _rest; do
        [ "$_type" = "CHECK" ] || continue
        AUDIT_CHECK_TOTAL=$((AUDIT_CHECK_TOTAL + 1))
        case "$_status" in
            PASS) AUDIT_PASS_COUNT=$((AUDIT_PASS_COUNT + 1)) ;;
            WARN) AUDIT_WARN_COUNT=$((AUDIT_WARN_COUNT + 1)) ;;
            FAIL) AUDIT_FAIL_COUNT=$((AUDIT_FAIL_COUNT + 1)) ;;
        esac
    done < "$AUDIT_RESULTS"
}

audit_stat() {
    printf '%s|%s\n' "$1" "$2" >> "$AUDIT_STATS"
}

audit_find_scripts() {
    _root=${1:-$AUDIT_ROOT}
    find "$_root" -type f \( -name '*.sh' -o -name 'glintctl' -o -name 'install.sh' -o -name 'uninstall.sh' \) \
        ! -path '*/tools/audit/*' \
        ! -path '*/.git/*' \
        2>/dev/null | LC_ALL=C sort
}

audit_find_cgi_scripts() {
    _root=${1:-$AUDIT_ROOT}
    find "${_root}/cgi-bin" -type f -name '*.sh' 2>/dev/null | LC_ALL=C sort
}

audit_find_source_files() {
    _root=${1:-$AUDIT_ROOT}
    find "$_root" -type f \
        ! -path '*/tools/audit/*' \
        ! -path '*/.git/*' \
        ! -path '*/data/cache/*' \
        ! -path '*/data/*.log' \
        2>/dev/null | LC_ALL=C sort
}

audit_is_ignored_git_path() {
    _path=$1
    case "$_path" in
        tools/audit/reports/*|tools/audit/reports) return 0 ;;
        */tools/audit/reports/*|*/tools/audit/reports) return 0 ;;
    esac
    return 1
}

audit_is_production_git_path() {
    _path=$1
    audit_is_ignored_git_path "$_path" && return 1
    case "$_path" in
        tools/audit/*) return 1 ;;
        data/cache/*|data/*.log|data/csrf*) return 1 ;;
    esac
    return 0
}

audit_check_modes() {
    _script=$1
    _modes=""

    _modes=$(grep '^# audit-modes:' "$_script" 2>/dev/null | head -n 1 | sed 's/^# audit-modes:[[:space:]]*//')
    if [ -z "$_modes" ]; then
        _modes="full"
    fi
    printf '%s' "$_modes"
}

audit_check_matches_mode() {
    _script=$1
    _mode=${2:-full}
    _modes=$(audit_check_modes "$_script")

    case "$_modes" in
        *"$_mode"*) return 0 ;;
    esac
    return 1
}

audit_score() {
    _total=$1
    _pass=$2
    _warn=$3

    if [ "$_total" -eq 0 ] 2>/dev/null; then
        printf '0'
        return
    fi

    _points=$((_pass * 100 + _warn * 80))
    _score=$((_points / _total))
    printf '%s' "$_score"
}

audit_confidence_stars() {
    _score=$1
    _fail=$2

    if [ "$_fail" -gt 0 ] 2>/dev/null; then
        printf '★☆☆☆☆'
        return
    fi
    if [ "$_score" -ge 98 ] 2>/dev/null; then
        printf '★★★★★'
    elif [ "$_score" -ge 95 ] 2>/dev/null; then
        printf '★★★★☆'
    elif [ "$_score" -ge 90 ] 2>/dev/null; then
        printf '★★★☆☆'
    elif [ "$_score" -ge 80 ] 2>/dev/null; then
        printf '★★☆☆☆'
    else
        printf '★☆☆☆☆'
    fi
}

audit_readiness_label() {
    _fail=$1
    _warn=$2

    if [ "$_fail" -gt 0 ] 2>/dev/null; then
        printf 'NOT READY FOR RELEASE'
        return
    fi
    if [ "$_warn" -gt 0 ] 2>/dev/null; then
        printf 'READY WITH WARNINGS'
        return
    fi
    printf 'READY FOR RELEASE'
}

audit_html_escape() {
    printf '%s' "$1" | sed \
        -e 's/&/\&amp;/g' \
        -e 's/</\&lt;/g' \
        -e 's/>/\&gt;/g' \
        -e 's/"/\&quot;/g'
}

audit_status_pad() {
    _status=$1
    case "$_status" in
        PASS) printf 'PASS ' ;;
        WARN) printf 'WARN ' ;;
        FAIL) printf 'FAIL ' ;;
        *) printf '%-5s' "$_status" ;;
    esac
}

audit_discover_checks() {
    _dir=${1:-${AUDIT_DIR}/checks}
    _mode=${2:-${AUDIT_MODE:-full}}

    [ -d "$_dir" ] || return 1

    find "$_dir" -maxdepth 1 -type f 2>/dev/null \
        | while IFS= read -r _path; do
            [ -n "$_path" ] || continue
            [ -x "$_path" ] || continue
            if audit_check_matches_mode "$_path" "$_mode"; then
                printf '%s\n' "$_path"
            fi
        done \
        | LC_ALL=C sort
}

audit_check_name_from_script() {
    _script=$1
    _name=""

    _name=$(grep '^audit_check_begin ' "$_script" 2>/dev/null | head -n 1 \
        | sed 's/.*audit_check_begin //;s/"//g;s/'"'"'//g')
    if [ -z "$_name" ]; then
        _name=$(basename "$_script")
        _name=${_name%.sh}
    fi
    printf '%s' "$_name"
}

audit_meta_value() {
    _key=$1
    _default=${2:-}
    _val=""

    [ -r "$AUDIT_META" ] || {
        printf '%s' "$_default"
        return
    }
    _val=$(awk -F'|' -v k="$_key" '$1 == k { print $2; exit }' "$AUDIT_META" 2>/dev/null)
    if [ -n "$_val" ]; then
        printf '%s' "$_val"
    else
        printf '%s' "$_default"
    fi
}

audit_print_metadata_header() {
    printf 'Audit Tool:  %s\n' "$(audit_meta_value 'Audit Tool Version' "$AUDIT_TOOL_VERSION")"
    printf 'Project:     %s\n' "$(audit_meta_value 'Project Version' "$AUDIT_VERSION")"
    printf 'Mode:        %s\n' "$(audit_meta_value 'Audit Mode' "$AUDIT_MODE")"
    printf 'Git:         %s (%s)\n' \
        "$(audit_meta_value 'Git Commit' 'n/a')" \
        "$(audit_meta_value 'Git Branch' 'n/a')"
    printf 'Host:        %s (%s %s)\n' \
        "$(audit_meta_value 'Hostname' 'unknown')" \
        "$(audit_meta_value 'OS' 'unknown')" \
        "$(audit_meta_value 'Kernel' '')"
    printf 'Shell:       %s\n' "$(audit_meta_value 'Shell' '/bin/sh')"
    printf 'Date:        %s\n' "$(audit_meta_value 'Date' "$AUDIT_DATE")"
}

audit_render_cgi_script() {
    _src=$1
    _dest=$2

    sed "s|@@GLINT_INSTALL_DIR@@|${AUDIT_ROOT}|g" "$_src" > "$_dest" 2>/dev/null
}
