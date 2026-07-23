# Glint Lite installer — Lighttpd-specific configuration.

LIGHTTPD_CGI_ROOT="${GLINT_LIGHTTPD_CGI_ROOT:-/usr/lib/cgi-bin}"
LIGHTTPD_CGI_SYMLINK="${LIGHTTPD_CGI_ROOT}/glint"
LIGHTTPD_CGI_URL_PREFIX="/cgi-bin/glint"
LIGHTTPD_CGI_CONF_NAME="15-glint-cgi.conf"
LIGHTTPD_CGI_CONF_AVAILABLE="/etc/lighttpd/conf-available/${LIGHTTPD_CGI_CONF_NAME}"
LIGHTTPD_CGI_CONF_ENABLED="/etc/lighttpd/conf-enabled/${LIGHTTPD_CGI_CONF_NAME}"
LIGHTTPD_CONF_NAME="95-glint-lite.conf"
LIGHTTPD_CONF_AVAILABLE="/etc/lighttpd/conf-available/${LIGHTTPD_CONF_NAME}"
LIGHTTPD_CONF_ENABLED="/etc/lighttpd/conf-enabled/${LIGHTTPD_CONF_NAME}"
LIGHTTPD_SUSE_MODULES_CONF="/etc/lighttpd/conf.d/10-glint-lite-modules.conf"
LIGHTTPD_CONF_ENABLED_PLACEHOLDER="/etc/lighttpd/conf-enabled/00-glint-lite-empty.conf"
GLINT_LTPD_CGI_SOURCE=""
GLINT_LTPD_CGI_MANAGED=0
LIGHTTPD_MAIN_CONF_BACKUP=""
GLINT_LIGHTTPD_VALIDATE_OUTPUT=""
GLINT_LIGHTTPD_VALIDATE_WARNINGS=""
GLINT_LIGHTTPD_WARN_PENDING=0

# Layout detection results (set by lighttpd_detect_layout). Decisions that
# affect files/modules/config must use these — not OS_ID / lighttpd_is_suse.
# Values: conf-enabled | modules-conf | conf.d | direct | unknown
LIGHTTPD_LAYOUT="${LIGHTTPD_LAYOUT:-}"
LIGHTTPD_MAIN_CONF="${LIGHTTPD_MAIN_CONF:-/etc/lighttpd/lighttpd.conf}"
LIGHTTPD_MODULES_FILE="${LIGHTTPD_MODULES_FILE:-}"
LIGHTTPD_SNIPPET_DIR="${LIGHTTPD_SNIPPET_DIR:-}"

# Atomic replace that refuses identical source/destination (POSIX sh globals
# have previously caused mv "$tmp" "$tmp" after nested helpers clobbered _conf).
# Prefer cat-overwrite over mv so a clobber cannot invoke GNU "same file" mv.
# Always restore SELinux labels afterward — cat> clears file contexts and then
# confined lighttpd -tt (systemd ExecStartPre) fails with Permission denied.
lighttpd_safe_mv() {
    _lsm_src=$1
    _lsm_dst=$2

    if [ -z "$_lsm_src" ] || [ -z "$_lsm_dst" ]; then
        return 1
    fi
    if [ "$_lsm_src" = "$_lsm_dst" ]; then
        warn "lighttpd_safe_mv: refusing identical path ($_lsm_src)"
        log_msg "lighttpd_safe_mv: refusing identical path $_lsm_src"
        return 1
    fi
    if ! cat "$_lsm_src" > "$_lsm_dst" 2>/dev/null; then
        return 1
    fi
    rm -f "$_lsm_src" 2>/dev/null || true
    if type security_restore_context >/dev/null 2>&1; then
        security_restore_context "$_lsm_dst"
    elif command -v restorecon >/dev/null 2>&1; then
        restorecon -F "$_lsm_dst" 2>/dev/null || true
    fi
    return 0
}

detect_lighttpd_cgi_root() {
    _dir=""

    if [ -n "${GLINT_LIGHTTPD_CGI_ROOT:-}" ]; then
        return 0
    fi
    for _dir in /usr/lib/cgi-bin /var/www/localhost/cgi-bin /srv/www/cgi-bin; do
        if [ -d "$_dir" ]; then
            LIGHTTPD_CGI_ROOT="$_dir"
            LIGHTTPD_CGI_SYMLINK="${LIGHTTPD_CGI_ROOT}/glint"
            log_msg "Detected Lighttpd CGI root: $LIGHTTPD_CGI_ROOT"
            return 0
        fi
    done
    if is_alpine; then
        LIGHTTPD_CGI_ROOT="/var/www/localhost/cgi-bin"
        LIGHTTPD_CGI_SYMLINK="${LIGHTTPD_CGI_ROOT}/glint"
        log_msg "Using Alpine Lighttpd CGI root default: $LIGHTTPD_CGI_ROOT"
    fi
}

# OS identity helper — informational only. Never use for config decisions.
lighttpd_is_suse() {
    _id="${OS_ID:-}"

    if [ -z "$_id" ] && [ -r /etc/os-release ]; then
        # shellcheck disable=SC1091
        . /etc/os-release
        _id="${ID:-}"
    fi

    case "$_id" in
        opensuse*|sles*) return 0 ;;
        *) return 1 ;;
    esac
}

lighttpd_uses_modules_conf() {
    _lum_base="${1:-/etc/lighttpd}"
    [ -f "${_lum_base}/modules.conf" ] \
        && grep -q 'server\.modules' "${_lum_base}/modules.conf" 2>/dev/null
}

# Inspect the active lighttpd.conf (and nearby files) to determine how this
# installation loads modules and snippets. Does not consult OS_ID.
lighttpd_detect_layout() {
    _ld_main="${1:-${LIGHTTPD_MAIN_CONF:-/etc/lighttpd/lighttpd.conf}}"
    _ld_base=""
    _ld_has_modules_inc=0
    _ld_has_ce=0
    _ld_has_confd_glob=0
    _ld_has_direct=0

    LIGHTTPD_MAIN_CONF="$_ld_main"
    _ld_base=$(dirname "$_ld_main")
    LIGHTTPD_LAYOUT=unknown
    LIGHTTPD_MODULES_FILE=""
    LIGHTTPD_SNIPPET_DIR=""

    if [ -f "$_ld_main" ]; then
        if [ -f "${_ld_base}/modules.conf" ] \
            && grep -Eq '^[[:space:]]*include[[:space:]].*modules\.conf' \
                "$_ld_main" 2>/dev/null; then
            _ld_has_modules_inc=1
        fi
        if lighttpd_conf_loads_conf_enabled "$_ld_main"; then
            _ld_has_ce=1
        fi
        if grep -Eq '^[[:space:]]*include[[:space:]].*conf\.d/\*\.conf' \
            "$_ld_main" 2>/dev/null; then
            _ld_has_confd_glob=1
        fi
        if grep -q 'server\.modules' "$_ld_main" 2>/dev/null; then
            _ld_has_direct=1
        fi
    fi

    # modules.conf as the module authority wins even when a stock conf-enabled
    # include is also present (SLES / openSUSE / EPEL conflict case).
    if [ "$_ld_has_modules_inc" -eq 1 ] \
        || lighttpd_uses_modules_conf "$_ld_base"; then
        LIGHTTPD_LAYOUT=modules-conf
        LIGHTTPD_MODULES_FILE="${_ld_base}/modules.conf"
        LIGHTTPD_SNIPPET_DIR="${_ld_base}/conf.d"
    elif [ "$_ld_has_ce" -eq 1 ] \
        || { [ -d "${_ld_base}/conf-available" ] \
            && [ -d "${_ld_base}/conf-enabled" ] \
            && command -v lighty-enable-mod >/dev/null 2>&1; }; then
        LIGHTTPD_LAYOUT=conf-enabled
        LIGHTTPD_SNIPPET_DIR="${_ld_base}/conf-enabled"
        if [ -f "${_ld_base}/modules.conf" ]; then
            LIGHTTPD_MODULES_FILE="${_ld_base}/modules.conf"
        else
            LIGHTTPD_MODULES_FILE="$_ld_main"
        fi
    elif [ "$_ld_has_confd_glob" -eq 1 ] || [ -d "${_ld_base}/conf.d" ]; then
        LIGHTTPD_LAYOUT=conf.d
        LIGHTTPD_SNIPPET_DIR="${_ld_base}/conf.d"
        LIGHTTPD_MODULES_FILE="$_ld_main"
    elif [ "$_ld_has_direct" -eq 1 ]; then
        LIGHTTPD_LAYOUT=direct
        LIGHTTPD_MODULES_FILE="$_ld_main"
    elif [ -d "${_ld_base}/conf-available" ] && [ -d "${_ld_base}/conf-enabled" ]; then
        LIGHTTPD_LAYOUT=conf-enabled
        LIGHTTPD_SNIPPET_DIR="${_ld_base}/conf-enabled"
    fi

    log_msg "Lighttpd layout: ${LIGHTTPD_LAYOUT} (main=${LIGHTTPD_MAIN_CONF})"
    return 0
}

# True when Glint should enable modules via modules.conf / selective conf.d
# (no lighty-enable-mod Debian tooling).
lighttpd_needs_suse_module_setup() {
    if command -v lighty-enable-mod >/dev/null 2>&1; then
        return 1
    fi
    if [ -z "${LIGHTTPD_LAYOUT:-}" ]; then
        lighttpd_detect_layout "${LIGHTTPD_MAIN_CONF:-/etc/lighttpd/lighttpd.conf}" \
            2>/dev/null || true
    fi
    case "${LIGHTTPD_LAYOUT:-}" in
        modules-conf|conf.d|direct)
            return 0
            ;;
        conf-enabled)
            return 1
            ;;
        *)
            # Directory probe fallback when main conf is missing/unreadable.
            if lighttpd_uses_modules_conf || [ -d /etc/lighttpd/conf.d ]; then
                return 0
            fi
            return 1
            ;;
    esac
}

lighttpd_layout_is_modules_conf() {
    if [ -z "${LIGHTTPD_LAYOUT:-}" ]; then
        lighttpd_detect_layout 2>/dev/null || true
    fi
    [ "${LIGHTTPD_LAYOUT:-}" = "modules-conf" ]
}

# Where Glint writes snippet files (CGI / app). modules-conf and conf.d layouts
# ship without conf-available/; rendering into that path fails with ENOENT.
lighttpd_glint_snippet_path() {
    _glint_snip=$1

    [ -n "${_glint_snip:-}" ] || return 1
    if lighttpd_needs_suse_module_setup; then
        printf '/etc/lighttpd/conf.d/%s\n' "$_glint_snip"
    else
        printf '/etc/lighttpd/conf-available/%s\n' "$_glint_snip"
    fi
}

lighttpd_ensure_conf_d_included() {
    _conf="/etc/lighttpd/lighttpd.conf"

    [ -f "$_conf" ] || return 0

    # modules-conf layouts selectively include conf.d entries — never blanket.
    if lighttpd_uses_modules_conf; then
        lighttpd_strip_glint_blanket_conf_d_include || true
        return 0
    fi

    if grep -Fq 'conf.d/' "$_conf" 2>/dev/null \
        || grep -Fq 'conf.d/*.conf' "$_conf" 2>/dev/null; then
        return 0
    fi

    lighttpd_backup_main_conf || return 1
    {
        printf '\n# Glint Lite: include conf.d snippets\n'
        printf 'include "conf.d/*.conf"\n'
    } >> "$_conf"
    log_msg "Added conf.d include to lighttpd.conf"
    return 0
}

# Strip a prior Glint conf-enabled include that breaks SUSE (empty glob) or
# duplicates a stock Debian/Ubuntu conf-enabled include.
# Optional arg: lighttpd.conf path (tests).
lighttpd_strip_glint_conf_enabled_include() {
    _conf="${1:-/etc/lighttpd/lighttpd.conf}"
    _tmp=""

    [ -f "$_conf" ] || return 0
    if ! grep -Fq 'Glint Lite: include enabled configuration snippets' "$_conf" 2>/dev/null; then
        return 0
    fi

    lighttpd_backup_conf_file "$_conf" || return 1
    _tmp=$(mktemp /tmp/glint_ltpd_strip_ce.XXXXXX 2>/dev/null) || return 1
    awk '
        /# Glint Lite: include enabled configuration snippets/ { skip = 1; next }
        skip && /^[[:space:]]*include[[:space:]].*conf-enabled/ {
            skip = 0
            next
        }
        skip && /^[[:space:]]*$/ { next }
        { skip = 0; print }
    ' "$_conf" > "$_tmp" || {
        rm -f "$_tmp" 2>/dev/null || true
        return 1
    }
    if ! lighttpd_safe_mv "$_tmp" "$_conf"; then
        rm -f "$_tmp" 2>/dev/null || true
        return 1
    fi
    log_msg "Removed Glint conf-enabled include from lighttpd.conf"
    return 0
}

# Remove a prior Glint blanket conf.d include that breaks SUSE modules.conf layouts.
lighttpd_strip_glint_blanket_conf_d_include() {
    _conf="/etc/lighttpd/lighttpd.conf"
    _tmp=""

    [ -f "$_conf" ] || return 0
    if ! grep -Fq 'Glint Lite: include conf.d snippets' "$_conf" 2>/dev/null \
        && ! grep -Eq '^[[:space:]]*include[[:space:]]+"conf\.d/\*\.conf"' \
            "$_conf" 2>/dev/null; then
        return 0
    fi

    # Only strip the Glint-managed marker block, or a lone Glint-style include
    # immediately after our comment.
    if ! grep -Fq 'Glint Lite: include conf.d snippets' "$_conf" 2>/dev/null; then
        return 0
    fi

    lighttpd_backup_main_conf || return 1
    _tmp=$(mktemp /tmp/glint_ltpd_strip.XXXXXX 2>/dev/null) || return 1
    awk '
        /# Glint Lite: include conf\.d snippets/ { skip = 1; next }
        skip && /^[[:space:]]*include[[:space:]]+"conf\.d\/\*\.conf"/ { skip = 0; next }
        skip && /^[[:space:]]*$/ { next }
        { skip = 0; print }
    ' "$_conf" > "$_tmp" || {
        rm -f "$_tmp" 2>/dev/null || true
        return 1
    }
    if ! lighttpd_safe_mv "$_tmp" "$_conf"; then
        rm -f "$_tmp" 2>/dev/null || true
        return 1
    fi
    log_msg "Removed Glint blanket conf.d include from lighttpd.conf"
    return 0
}

# Ensure a specific conf.d snippet is included (modules.conf preferred on SUSE).
lighttpd_ensure_conf_d_file_included() {
    _base=$1
    _conf=""
    _path="conf.d/${_base}"

    [ -n "$_base" ] || return 1
    [ -f "/etc/lighttpd/conf.d/${_base}" ] || return 1

    if lighttpd_uses_modules_conf; then
        _conf="/etc/lighttpd/modules.conf"
        if grep -Eq "^[[:space:]]*include[[:space:]].*${_base}" "$_conf" 2>/dev/null; then
            return 0
        fi
        if lighttpd_enable_modules_conf_include "$_path" "$_conf"; then
            return 0
        fi
        lighttpd_backup_conf_file "$_conf" || return 1
        {
            printf '\n# Glint Lite: include %s\n' "$_path"
            printf 'include "%s"\n' "$_path"
        } >> "$_conf"
        log_msg "Appended include for ${_path} to modules.conf"
        return 0
    fi

    _conf="/etc/lighttpd/lighttpd.conf"
    [ -f "$_conf" ] || return 1
    if grep -Eq "include[[:space:]].*${_base}" "$_conf" 2>/dev/null \
        || grep -Fq 'conf.d/*.conf' "$_conf" 2>/dev/null; then
        return 0
    fi
    lighttpd_backup_main_conf || return 1
    {
        printf '\n# Glint Lite: include %s\n' "$_path"
        printf 'include "%s"\n' "$_path"
    } >> "$_conf"
    log_msg "Appended include for ${_path} to lighttpd.conf"
    return 0
}

lighttpd_server_modules_config_file() {
    if lighttpd_uses_modules_conf; then
        printf '/etc/lighttpd/modules.conf'
        return 0
    fi
    printf '/etc/lighttpd/lighttpd.conf'
}

# Uncomment a quoted module entry in modules.conf, e.g. #  "mod_alias",
lighttpd_uncomment_modules_conf_module() {
    _modname=$1
    _conf="${2:-/etc/lighttpd/modules.conf}"
    _tmp=""

    [ -n "$_modname" ] || return 1
    [ -f "$_conf" ] || return 1

    if grep -Eq "^[[:space:]]*\"${_modname}\"" "$_conf" 2>/dev/null; then
        return 0
    fi
    if ! grep -Eq "^[[:space:]]*#[[:space:]]*\"${_modname}\"" "$_conf" 2>/dev/null; then
        return 1
    fi

    lighttpd_backup_conf_file "$_conf" || return 1
    _tmp=$(mktemp /tmp/glint_ltpd_mod.XXXXXX 2>/dev/null) || return 1
    sed -E "s/^([[:space:]]*)#([[:space:]]*\"${_modname}\")/\\1\\2/" \
        "$_conf" > "$_tmp" || {
        rm -f "$_tmp" 2>/dev/null || true
        return 1
    }
    if ! grep -Eq "^[[:space:]]*\"${_modname}\"" "$_tmp" 2>/dev/null; then
        rm -f "$_tmp" 2>/dev/null || true
        return 1
    fi
    if ! lighttpd_safe_mv "$_tmp" "$_conf"; then
        rm -f "$_tmp" 2>/dev/null || true
        return 1
    fi
    log_msg "Uncommented ${_modname} in $(basename "$_conf")"
    return 0
}

# Uncomment a selective conf.d include in modules.conf.
# Handles both: #include "conf.d/cgi.conf"
# and:          #include conf_dir + "/conf.d/cgi.conf"
lighttpd_enable_modules_conf_include() {
    _snippet=$1
    _conf="${2:-/etc/lighttpd/modules.conf}"
    _tmp=""
    _base=""

    [ -n "$_snippet" ] || return 1
    [ -f "$_conf" ] || return 1
    _base=$(basename "$_snippet")

    if grep -Eq "^[[:space:]]*include[[:space:]].*${_base}" "$_conf" 2>/dev/null; then
        return 0
    fi
    if ! grep -Eq "^[[:space:]]*#[[:space:]]*include[[:space:]].*${_base}" \
        "$_conf" 2>/dev/null; then
        return 1
    fi

    lighttpd_backup_conf_file "$_conf" || return 1
    _tmp=$(mktemp /tmp/glint_ltpd_inc.XXXXXX 2>/dev/null) || return 1
    sed -E "s/^([[:space:]]*)#([[:space:]]*include[[:space:]].*${_base}.*)/\\1\\2/" \
        "$_conf" > "$_tmp" || {
        rm -f "$_tmp" 2>/dev/null || true
        return 1
    }
    if ! grep -Eq "^[[:space:]]*include[[:space:]].*${_base}" "$_tmp" 2>/dev/null; then
        rm -f "$_tmp" 2>/dev/null || true
        return 1
    fi
    if ! lighttpd_safe_mv "$_tmp" "$_conf"; then
        rm -f "$_tmp" 2>/dev/null || true
        return 1
    fi
    log_msg "Enabled include for ${_snippet} in $(basename "$_conf")"
    return 0
}

# If a prior install enabled conf.d/auth.conf while also uncommenting
# mod_auth in modules.conf, lighttpd can abort on duplicate plugin load.
lighttpd_disable_duplicate_auth_conf_include() {
    _auth_mod_conf="/etc/lighttpd/modules.conf"
    _tmp=""

    [ -f "$_auth_mod_conf" ] || return 0
    if ! grep -Eq '^[[:space:]]*"mod_auth"' "$_auth_mod_conf" 2>/dev/null; then
        return 0
    fi
    if ! grep -Eq '^[[:space:]]*include[[:space:]].*auth\.conf' "$_auth_mod_conf" 2>/dev/null; then
        return 0
    fi

    lighttpd_backup_conf_file "$_auth_mod_conf" || return 1
    _tmp=$(mktemp /tmp/glint_ltpd_authinc.XXXXXX 2>/dev/null) || return 1
    awk '
        /^[[:space:]]*include[[:space:]].*auth\.conf/ {
            if (!done) {
                print "# Glint Lite: disabled auth.conf include (mod_auth already in modules.conf)"
                done = 1
            }
            print "#" $0
            next
        }
        { print }
    ' "$_auth_mod_conf" > "$_tmp" || {
        rm -f "$_tmp" 2>/dev/null || true
        return 1
    }
    mv "$_tmp" "$_auth_mod_conf" || {
        rm -f "$_tmp" 2>/dev/null || true
        return 1
    }
    info "Disabled duplicate Lighttpd auth.conf include"
    log_msg "Disabled conf.d/auth.conf include to avoid duplicate mod_auth"
    return 0
}

lighttpd_suse_enable_module() {
    _mod=$1
    _modname="mod_${_mod}"
    _updated=0

    if lighttpd_mod_loaded "$_mod"; then
        return 0
    fi

    if lighttpd_uses_modules_conf; then
        case "$_mod" in
            auth|authn_file)
                # Do NOT enable conf.d/auth.conf — it does
                # server.modules += ("mod_auth") and duplicates the modules.conf
                # entry (lighttpd may abort: plugin loaded more than once).
                ;;
            cgi)
                if [ -f /etc/lighttpd/conf.d/cgi.conf ]; then
                    if lighttpd_enable_modules_conf_include "conf.d/cgi.conf"; then
                        _updated=1
                    fi
                fi
                ;;
        esac
        if lighttpd_uncomment_modules_conf_module "$_modname"; then
            _updated=1
        fi
        if [ "$_updated" -eq 1 ]; then
            if lighttpd_mod_loaded "$_mod"; then
                return 0
            fi
            # Config updated; caller verifies via lighttpd -p after siblings load.
            return 0
        fi
    fi

    if lighttpd_add_server_module "$_modname"; then
        return 0
    fi
    return 1
}

lighttpd_suse_enable_required_modules() {
    _dest="$LIGHTTPD_SUSE_MODULES_CONF"
    _mod=""
    _ok=0

    if lighttpd_mod_loaded alias && lighttpd_mod_loaded cgi && lighttpd_mod_loaded rewrite; then
        log_msg "Required Lighttpd modules already active (SUSE/RPM layout)"
        return 0
    fi

    # Preferred path: uncomment stock modules.conf entries (openSUSE/SLES).
    if lighttpd_uses_modules_conf; then
        for _mod in alias rewrite cgi; do
            if lighttpd_suse_enable_module "$_mod"; then
                _ok=$((_ok + 1))
            fi
        done
        if [ "$_ok" -gt 0 ]; then
            log_msg "Enabled Lighttpd modules via modules.conf (SUSE/RPM layout)"
            return 0
        fi
    fi

    # Fallback when modules.conf is missing or has no commented entries:
    # write a dedicated conf.d snippet and include only that file.
    mkdir -p /etc/lighttpd/conf.d 2>/dev/null || return 1

    cat > "$_dest" <<'EOF'
# Glint Lite — required Lighttpd modules (managed by install.sh)
server.modules += (
    "mod_alias",
    "mod_rewrite",
    "mod_cgi"
)
EOF
    lighttpd_ensure_conf_d_file_included "$(basename "$_dest")" || true
    log_msg "Installed Lighttpd module snippet for SUSE/RPM layout: $_dest"
    return 0
}

lighttpd_suse_link_conf_to_conf_d() {
    _available=$1
    _base=""
    _dest=""

    [ -f "$_available" ] || return 0
    _base=$(basename "$_available")
    _dest="/etc/lighttpd/conf.d/${_base}"

    if [ -L "$_dest" ] || [ -f "$_dest" ]; then
        :
    else
        ln -sf "$_available" "$_dest" 2>/dev/null \
            || cp "$_available" "$_dest" 2>/dev/null \
            || return 1
        log_msg "Linked Lighttpd config into conf.d: $_dest"
    fi
    lighttpd_ensure_conf_d_file_included "$_base" || true
    return 0
}

# lighttpd rejects include ".../conf-enabled/*.conf" when the glob matches
# nothing. Worse: once the glob matches, lighttpd may resolve later relative
# includes (e.g. "modules.conf") against conf-enabled/ — breaking SUSE layouts.
lighttpd_conf_enabled_has_conf() {
    _f=""

    [ -d /etc/lighttpd/conf-enabled ] || return 1
    for _f in /etc/lighttpd/conf-enabled/*.conf; do
        [ -e "$_f" ] || [ -L "$_f" ] || continue
        return 0
    done
    return 1
}

lighttpd_conf_includes_conf_enabled_glob() {
    _ltpd_probe="${1:-/etc/lighttpd/lighttpd.conf}"

    [ -f "$_ltpd_probe" ] || return 1
    # Relative or absolute glob, quoted or conf_dir concatenation.
    grep -Eq '^[[:space:]]*include[[:space:]].*conf-enabled.*/?\*\.conf' \
        "$_ltpd_probe" 2>/dev/null \
        || grep -Eq '^[[:space:]]*include[[:space:]].*conf-enabled' \
            "$_ltpd_probe" 2>/dev/null
}

# Single-pass repair for the SLES failure mode:
#   include "conf-enabled/*.conf"   # shifts include basedir when glob matches
#   include "modules.conf"          # → conf-enabled/modules.conf (missing)
#
# Strategy: disable conf-enabled includes and KEEP relative modules.conf.
# Absolutizing modules.conf is unnecessary once conf-enabled is off, and
# rewriting files without restorecon previously caused SELinux Permission denied
# on modules.conf under systemd ExecStartPre.
# Uses only _lrp_* names — never _conf/_tmp — so nested probes cannot clobber.
lighttpd_repair_conf_enabled_modules_basedir() {
    _lrp_conf="${1:-${LIGHTTPD_MAIN_CONF:-/etc/lighttpd/lighttpd.conf}}"
    _lrp_tmp=""
    _lrp_base=""
    _lrp_modules=""
    _lrp_need=0
    _lrp_abs_modules=0

    [ -f "$_lrp_conf" ] || return 0
    _lrp_base=$(dirname "$_lrp_conf")
    if [ -f "${_lrp_base}/modules.conf" ]; then
        _lrp_modules="${_lrp_base}/modules.conf"
    else
        _lrp_modules="/etc/lighttpd/modules.conf"
    fi

    if lighttpd_conf_includes_conf_enabled_glob "$_lrp_conf"; then
        _lrp_need=1
    fi
    # Prior Glint runs may have left an absolute modules.conf include; if
    # conf-enabled is already disabled, still restore relative form + labels.
    if grep -Eq '^[[:space:]]*include[[:space:]]+"/etc/lighttpd/modules\.conf"' \
        "$_lrp_conf" 2>/dev/null \
        || grep -Fq "include \"${_lrp_modules}\"" "$_lrp_conf" 2>/dev/null; then
        _lrp_abs_modules=1
        _lrp_need=1
    fi
    [ "$_lrp_need" -eq 1 ] || return 0

    lighttpd_backup_conf_file "$_lrp_conf" || return 1
    _lrp_tmp=$(mktemp /tmp/glint_ltpd_repair.XXXXXX 2>/dev/null) || return 1

    awk -v abs_modules="$_lrp_abs_modules" '
        /^[[:space:]]*include[[:space:]].*conf-enabled/ {
            if (!ce_done) {
                print "# Glint Lite: disabled conf-enabled include (layout repair)"
                print "# Keep relative include \"modules.conf\" (basedir stays /etc/lighttpd)"
                ce_done = 1
            }
            print "# " $0
            next
        }
        # Revert prior absolute modules.conf includes back to relative.
        /^[[:space:]]*include[[:space:]]+"\/etc\/lighttpd\/modules\.conf"/ {
            print "include \"modules.conf\""
            next
        }
        abs_modules && /^[[:space:]]*include[[:space:]]+".*\/modules\.conf"/ {
            print "include \"modules.conf\""
            next
        }
        { print }
    ' "$_lrp_conf" > "$_lrp_tmp" || {
        rm -f "$_lrp_tmp" 2>/dev/null || true
        return 1
    }

    if lighttpd_conf_includes_conf_enabled_glob "$_lrp_tmp"; then
        rm -f "$_lrp_tmp" 2>/dev/null || true
        return 1
    fi
    if ! lighttpd_safe_mv "$_lrp_tmp" "$_lrp_conf"; then
        rm -f "$_lrp_tmp" 2>/dev/null || true
        return 1
    fi
    rm -f "$LIGHTTPD_CONF_ENABLED_PLACEHOLDER" 2>/dev/null || true
    # Restore labels on both main conf and modules.conf (module edits use safe_mv).
    if type security_restore_context >/dev/null 2>&1; then
        security_restore_context "$_lrp_conf" "$_lrp_modules"
    elif command -v restorecon >/dev/null 2>&1; then
        restorecon -F "$_lrp_conf" "$_lrp_modules" 2>/dev/null || true
    fi
    info "Repaired Lighttpd include basedir (conf-enabled disabled; modules.conf relative)"
    log_msg "lighttpd_repair_conf_enabled_modules_basedir applied to $_lrp_conf"
    return 0
}

# When modules-conf is the authority, disable stock conf-enabled/*.conf includes.
# They either fail when empty or shift the include basedir so relative
# modules.conf resolves under conf-enabled/ (SLES failure mode).
lighttpd_disable_conf_enabled_include_suse() {
    # Prefer the combined repair (disable + absolutize) — one write, no clobber.
    lighttpd_repair_conf_enabled_modules_basedir \
        "${1:-${LIGHTTPD_MAIN_CONF:-/etc/lighttpd/lighttpd.conf}}"
}

# Rewrite relative modules.conf include to an absolute path (standalone helper).
lighttpd_absolutize_modules_conf_include() {
    _lab_conf="${1:-/etc/lighttpd/lighttpd.conf}"
    _lab_tmp=""
    _lab_modules="/etc/lighttpd/modules.conf"

    [ -f "$_lab_conf" ] || return 0
    [ -f "$_lab_modules" ] || return 0

    if grep -Eq '^[[:space:]]*include[[:space:]]+"/etc/lighttpd/modules\.conf"' \
        "$_lab_conf" 2>/dev/null; then
        return 0
    fi
    if ! grep -Eq '^[[:space:]]*include[[:space:]]+"?modules\.conf"?' \
        "$_lab_conf" 2>/dev/null; then
        return 0
    fi

    lighttpd_backup_conf_file "$_lab_conf" || return 1
    _lab_tmp=$(mktemp /tmp/glint_ltpd_absinc.XXXXXX 2>/dev/null) || return 1
    awk -v modules="$_lab_modules" '
        /^[[:space:]]*include[[:space:]]+"modules\.conf"/ {
            printf "include \"%s\"\n", modules
            next
        }
        /^[[:space:]]*include[[:space:]]+modules\.conf([[:space:]]*(#.*)?)?$/ {
            printf "include \"%s\"\n", modules
            next
        }
        { print }
    ' "$_lab_conf" > "$_lab_tmp" || {
        rm -f "$_lab_tmp" 2>/dev/null || true
        return 1
    }
    if ! grep -Eq '^[[:space:]]*include[[:space:]]+"/etc/lighttpd/modules\.conf"' \
        "$_lab_tmp" 2>/dev/null; then
        rm -f "$_lab_tmp" 2>/dev/null || true
        return 1
    fi
    if ! lighttpd_safe_mv "$_lab_tmp" "$_lab_conf"; then
        rm -f "$_lab_tmp" 2>/dev/null || true
        return 1
    fi
    log_msg "Rewrote relative modules.conf include to /etc/lighttpd/modules.conf"
    return 0
}

lighttpd_ensure_conf_enabled_glob_safe() {
    _legs_conf="${1:-${LIGHTTPD_MAIN_CONF:-/etc/lighttpd/lighttpd.conf}}"

    [ -f "$_legs_conf" ] || return 0

    if [ -z "${LIGHTTPD_LAYOUT:-}" ]; then
        lighttpd_detect_layout "$_legs_conf" 2>/dev/null || true
    fi

    # modules-conf / selective conf.d: never keep an active conf-enabled glob.
    if lighttpd_needs_suse_module_setup; then
        lighttpd_repair_conf_enabled_modules_basedir "$_legs_conf" || true
        return 0
    fi

    # Even on conf-enabled layouts, relative modules.conf after a glob is fatal
    # once the glob matches — always absolutize when modules.conf exists.
    lighttpd_absolutize_modules_conf_include "$_legs_conf" || true

    lighttpd_conf_includes_conf_enabled_glob "$_legs_conf" || return 0

    mkdir -p /etc/lighttpd/conf-enabled 2>/dev/null || return 1
    if ! lighttpd_conf_enabled_has_conf; then
        cat > "$LIGHTTPD_CONF_ENABLED_PLACEHOLDER" <<'EOF'
# Glint Lite — placeholder so conf-enabled/*.conf include is valid when empty
EOF
        log_msg "Created conf-enabled placeholder for empty include glob"
    fi
    return 0
}

# Comment out active includes of missing conf.d snippets.
# EPEL/RHEL lighttpd often ships modules.conf with an active fastcgi.conf
# include while lighttpd-fastcgi is not installed. Glint uses mod_cgi, so
# disabling the broken include is correct. Same logic is safe on SUSE: only
# missing targets are commented; present snippets stay active.
# Optional arg: Lighttpd config base dir (default /etc/lighttpd) for tests.
lighttpd_disable_missing_conf_d_includes() {
    _base_dir="${1:-/etc/lighttpd}"
    _dmi_conf=""
    _dmi_tmp=""
    _dmi_changed=0
    _dmi_line=""
    _dmi_base=""
    _dmi_path=""
    _dmi_abs=""
    _dmi_disabled=""

    for _dmi_conf in "${_base_dir}/modules.conf" "${_base_dir}/lighttpd.conf"; do
        [ -f "$_dmi_conf" ] || continue
        _dmi_tmp=$(mktemp /tmp/glint_ltpd_missinc.XXXXXX 2>/dev/null) || return 1
        _dmi_changed=0
        _dmi_disabled=""

        while IFS= read -r _dmi_line || [ -n "$_dmi_line" ]; do
            _dmi_base=""
            _dmi_path=""
            _dmi_abs=""
            case "$_dmi_line" in
                \#*)
                    printf '%s\n' "$_dmi_line"
                    continue
                    ;;
            esac
            # Active include of a conf.d snippet:
            #   include "conf.d/fastcgi.conf"
            #   include conf_dir + "/conf.d/fastcgi.conf"
            #   include "/etc/lighttpd/conf.d/fastcgi.conf"
            if printf '%s\n' "$_dmi_line" \
                | grep -Eq '^[[:space:]]*include[[:space:]].*conf\.d/[^"/[:space:]]+\.conf'; then
                _dmi_base=$(printf '%s\n' "$_dmi_line" \
                    | sed -n 's/.*conf\.d\/\([^"/[:space:]]*\.conf\).*/\1/p' \
                    | head -1)
                _dmi_abs=$(printf '%s\n' "$_dmi_line" \
                    | sed -n 's/.*include[[:space:]]*"\(\/[^"]*conf\.d\/[^"]*\.conf\)".*/\1/p' \
                    | head -1)
                if [ -n "$_dmi_abs" ]; then
                    _dmi_path="$_dmi_abs"
                elif [ -n "$_dmi_base" ]; then
                    _dmi_path="${_base_dir}/conf.d/${_dmi_base}"
                fi
                if [ -n "$_dmi_path" ] \
                    && [ ! -f "$_dmi_path" ] && [ ! -L "$_dmi_path" ]; then
                    [ -n "$_dmi_base" ] || _dmi_base=$(basename "$_dmi_path")
                    printf '# Glint Lite: disabled missing include (%s)\n' "$_dmi_base"
                    printf '#%s\n' "$_dmi_line"
                    _dmi_changed=1
                    if [ -z "$_dmi_disabled" ]; then
                        _dmi_disabled="$_dmi_base"
                    else
                        _dmi_disabled="${_dmi_disabled}, ${_dmi_base}"
                    fi
                    continue
                fi
            fi
            printf '%s\n' "$_dmi_line"
        done < "$_dmi_conf" > "$_dmi_tmp" || {
            rm -f "$_dmi_tmp" 2>/dev/null || true
            return 1
        }

        if [ "$_dmi_changed" -eq 1 ]; then
            # Backup is best-effort — never skip the fix if backup fails.
            lighttpd_backup_conf_file "$_dmi_conf" || true
            if ! lighttpd_safe_mv "$_dmi_tmp" "$_dmi_conf"; then
                rm -f "$_dmi_tmp" 2>/dev/null || true
                error "Unable to rewrite ${_dmi_conf} to disable missing includes"
                return 1
            fi
            info "Disabled missing Lighttpd include(s) in $(basename "$_dmi_conf"): ${_dmi_disabled}"
            log_msg "Disabled missing Lighttpd include(s) in ${_dmi_conf}: ${_dmi_disabled}"
        else
            rm -f "$_dmi_tmp" 2>/dev/null || true
        fi
    done
    return 0
}

# EPEL lighttpd.service ships PIDFile=/run/lighttpd.pid, but stock
# lighttpd.conf writes /run/lighttpd/lighttpd.pid (under a lighttpd-owned dir).
# Changing conf to /run/lighttpd.pid makes initial start work (as root) but
# graceful reload (USR1) fails when the lighttpd user cannot rewrite the pid
# in /run — the process then exits and nothing listens on :80.
#
# Fix: keep (or restore) the stock pid path under /run/lighttpd/, and point
# systemd at it via a drop-in.
LIGHTTPD_SYSTEMD_DROPDIN_DIR="/etc/systemd/system/lighttpd.service.d"
LIGHTTPD_SYSTEMD_PID_DROPIN="${LIGHTTPD_SYSTEMD_DROPDIN_DIR}/glint-lite-pid.conf"
LIGHTTPD_RUNTIME_PID="/run/lighttpd/lighttpd.pid"

# Undo a prior Glint pid-file rewrite that used bare state_dir (resolves to
# var.state_dir). On Debian/Ubuntu that variable is often undefined → lighttpd -tt
# fails with "Undefined config variable: var.state_dir".
lighttpd_repair_debian_pidfile_damage() {
    _conf="${1:-/etc/lighttpd/lighttpd.conf}"
    _dropin="${2:-$LIGHTTPD_SYSTEMD_PID_DROPIN}"
    _tmp=""
    _changed=0

    [ -f "$_conf" ] || return 0

    if grep -Eq 'server\.pid-file[[:space:]]*=[[:space:]]*state_dir[[:space:]]*\+' \
        "$_conf" 2>/dev/null \
        || grep -Fq 'Glint Lite: pid under /run/lighttpd' "$_conf" 2>/dev/null; then
        lighttpd_backup_conf_file "$_conf" || return 1
        _tmp=$(mktemp /tmp/glint_ltpd_pid.XXXXXX 2>/dev/null) || return 1
        awk '
            /^[[:space:]]*# Glint Lite: aligned with systemd PIDFile/ { next }
            /^[[:space:]]*# Glint Lite: pid under \/run\/lighttpd/ { next }
            /^[[:space:]]*server\.pid-file[[:space:]]*=/ {
                if (!done) {
                    print "server.pid-file = \"/run/lighttpd.pid\""
                    done = 1
                }
                next
            }
            { print }
        ' "$_conf" > "$_tmp" || {
            rm -f "$_tmp" 2>/dev/null || true
            return 1
        }
        if ! lighttpd_safe_mv "$_tmp" "$_conf"; then
            rm -f "$_tmp" 2>/dev/null || true
            return 1
        fi
        info "Restored Debian/Ubuntu Lighttpd server.pid-file to /run/lighttpd.pid"
        log_msg "Repaired Debian pid-file (removed state_dir expression)"
        _changed=1
    fi

    if [ -f "$_dropin" ]; then
        rm -f "$_dropin" 2>/dev/null || true
        if [ ! -f "$_dropin" ]; then
            log_msg "Removed EPEL-only Lighttpd PID drop-in on Debian layout: $_dropin"
            _changed=1
        fi
        # Remove empty drop-in directory we created.
        rmdir "$(dirname "$_dropin")" 2>/dev/null || true
    fi

    if [ "$_changed" -eq 1 ]; then
        if type platform_service_daemon_reload >/dev/null 2>&1; then
            platform_service_daemon_reload
        fi
    fi
    return 0
}

# Optional args (tests): lighttpd.conf path, drop-in path.
lighttpd_align_systemd_pidfile() {
    _conf="${1:-/etc/lighttpd/lighttpd.conf}"
    _dropin="${2:-$LIGHTTPD_SYSTEMD_PID_DROPIN}"
    _tmp=""
    _unit_pid=""
    _unit=""
    _need_daemon_reload=0

    [ -f "$_conf" ] || return 0

    # Debian/Ubuntu (lighty-enable-mod): stock pid is /run/lighttpd.pid and
    # var.state_dir is usually undefined. Never rewrite to state_dir + … — that
    # breaks lighttpd -tt and makes every module look "not loaded".
    if command -v lighty-enable-mod >/dev/null 2>&1; then
        lighttpd_repair_debian_pidfile_damage "$_conf" "$_dropin" || true
        return 0
    fi

    # EPEL/RHEL: restore conf if a prior Glint run forced PIDFile=/run/lighttpd.pid.
    if grep -Eq '^[[:space:]]*server\.pid-file[[:space:]]*=[[:space:]]*"/run/lighttpd\.pid"' \
        "$_conf" 2>/dev/null; then
        lighttpd_backup_conf_file "$_conf" || return 1
        _tmp=$(mktemp /tmp/glint_ltpd_pid.XXXXXX 2>/dev/null) || return 1
        # Prefer literal runtime path (works even when var.state_dir is absent).
        # Fall back to state_dir expression only when the conf already defines it.
        if grep -Eq '^[[:space:]]*var\.state_dir[[:space:]]*=' "$_conf" 2>/dev/null \
            || grep -Eq '^[[:space:]]*state_dir[[:space:]]*=' "$_conf" 2>/dev/null; then
            awk '
                /^[[:space:]]*# Glint Lite: aligned with systemd PIDFile/ { next }
                /^[[:space:]]*# Glint Lite: pid under \/run\/lighttpd/ { next }
                /^[[:space:]]*server\.pid-file[[:space:]]*=/ {
                    if (!done) {
                        print "server.pid-file = state_dir + \"/lighttpd.pid\""
                        print "# Glint Lite: pid under /run/lighttpd (writable after setuid)"
                        done = 1
                    }
                    next
                }
                { print }
            ' "$_conf" > "$_tmp" || {
                rm -f "$_tmp" 2>/dev/null || true
                return 1
            }
            log_msg "Restored server.pid-file to state_dir + /lighttpd.pid"
        else
            awk '
                /^[[:space:]]*# Glint Lite: aligned with systemd PIDFile/ { next }
                /^[[:space:]]*# Glint Lite: pid under \/run\/lighttpd/ { next }
                /^[[:space:]]*server\.pid-file[[:space:]]*=/ {
                    if (!done) {
                        print "server.pid-file = \"/run/lighttpd/lighttpd.pid\""
                        print "# Glint Lite: pid under /run/lighttpd (writable after setuid)"
                        done = 1
                    }
                    next
                }
                { print }
            ' "$_conf" > "$_tmp" || {
                rm -f "$_tmp" 2>/dev/null || true
                return 1
            }
            log_msg "Restored server.pid-file to ${LIGHTTPD_RUNTIME_PID}"
        fi
        if ! lighttpd_safe_mv "$_tmp" "$_conf"; then
            rm -f "$_tmp" 2>/dev/null || true
            return 1
        fi
        info "Restored Lighttpd server.pid-file under /run/lighttpd/"
        _need_daemon_reload=1
    fi

    # Detect vendor unit PIDFile (informational; drop-in overrides it).
    for _unit in /etc/systemd/system/lighttpd.service \
        /usr/lib/systemd/system/lighttpd.service \
        /lib/systemd/system/lighttpd.service; do
        [ -f "$_unit" ] || continue
        _unit_pid=$(grep -E '^[[:space:]]*PIDFile=' "$_unit" 2>/dev/null \
            | head -1 \
            | sed -n 's/^[[:space:]]*PIDFile=//p')
        [ -n "$_unit_pid" ] && break
    done

    # No systemd and using the production drop-in path → nothing more to do.
    if [ -z "$_unit_pid" ] \
        && [ ! -d /run/systemd/system ] \
        && [ "$_dropin" = "$LIGHTTPD_SYSTEMD_PID_DROPIN" ]; then
        return 0
    fi

    if [ -f "$_dropin" ] \
        && grep -Fq "PIDFile=${LIGHTTPD_RUNTIME_PID}" "$_dropin" 2>/dev/null; then
        lighttpd_ensure_runtime_dirs || true
        return 0
    fi

    # Only skip drop-in when vendor already matches runtime path.
    if [ -n "$_unit_pid" ] && [ "$_unit_pid" = "$LIGHTTPD_RUNTIME_PID" ]; then
        lighttpd_ensure_runtime_dirs || true
        return 0
    fi

    mkdir -p "$(dirname "$_dropin")" 2>/dev/null || return 1
    cat > "$_dropin" <<EOF
# Glint Lite — align systemd PIDFile with lighttpd.conf
# Stock EPEL unit uses ${_unit_pid:-/run/lighttpd.pid}; lighttpd writes
# ${LIGHTTPD_RUNTIME_PID} (directory owned by lighttpd for reload/USR1).
[Service]
PIDFile=${LIGHTTPD_RUNTIME_PID}
EOF
    info "Installed systemd drop-in for Lighttpd PIDFile (${LIGHTTPD_RUNTIME_PID})"
    log_msg "Installed ${_dropin} PIDFile=${LIGHTTPD_RUNTIME_PID}"
    _need_daemon_reload=1

    lighttpd_ensure_runtime_dirs || true

    if [ "$_need_daemon_reload" -eq 1 ]; then
        if type platform_service_daemon_reload >/dev/null 2>&1; then
            platform_service_daemon_reload
        fi
    fi
    return 0
}

lighttpd_ensure_runtime_dirs() {
    if command -v systemd-tmpfiles >/dev/null 2>&1; then
        systemd-tmpfiles --create /usr/lib/tmpfiles.d/lighttpd.conf \
            2>/dev/null || true
    fi
    # Best-effort fallbacks when tmpfiles snippet is missing.
    mkdir -p /run/lighttpd /var/log/lighttpd /var/cache/lighttpd 2>/dev/null || true
    if command -v getent >/dev/null 2>&1 && getent passwd lighttpd >/dev/null 2>&1; then
        chown lighttpd:lighttpd /run/lighttpd /var/log/lighttpd \
            2>/dev/null || true
        chmod 0750 /run/lighttpd 2>/dev/null || true
    fi
    return 0
}

# Stop other HTTP daemons so Lighttpd can bind :80.
lighttpd_stop_port_competitors() {
    _other=""
    _stopped=0

    for _other in httpd apache2 nginx; do
        if service_is_active "$_other" 2>/dev/null; then
            info "Stopping ${_other} so Lighttpd can use port 80"
            log_msg "Stopping competing web server: ${_other}"
            stop_service "$_other" 2>/dev/null || true
            _stopped=1
        fi
    done
    if [ "$_stopped" -eq 1 ]; then
        # Clear failed state from earlier bind races.
        platform_service_reset_failed lighttpd
    fi
    return 0
}

# True when lighttpd.conf already loads conf-enabled (Debian include_shell or
# a direct include). Ubuntu 26.04 uses:
#   include "/etc/lighttpd/conf-enabled/*.conf"
# Older Debian used include_shell ".../include-conf-enabled.pl".
# Probe must not clobber caller _conf/_tmp (POSIX sh globals).
lighttpd_conf_loads_conf_enabled() {
    _ltpd_ce_probe="${1:-/etc/lighttpd/lighttpd.conf}"

    [ -f "$_ltpd_ce_probe" ] || return 1
    if grep -Eq '^[[:space:]]*include[[:space:]].*conf-enabled' \
        "$_ltpd_ce_probe" 2>/dev/null; then
        return 0
    fi
    if grep -Fq 'include-conf-enabled' "$_ltpd_ce_probe" 2>/dev/null; then
        return 0
    fi
    return 1
}

# Count active (non-comment) conf-enabled loaders in lighttpd.conf.
lighttpd_count_conf_enabled_includes() {
    _ltpd_ce_probe="${1:-/etc/lighttpd/lighttpd.conf}"
    _n=0

    [ -f "$_ltpd_ce_probe" ] || {
        printf '0'
        return 0
    }
    _n=$(grep -Ec '^[[:space:]]*include[[:space:]].*conf-enabled' \
        "$_ltpd_ce_probe" 2>/dev/null || printf '0')
    if grep -Eq '^[[:space:]]*include_shell[[:space:]].*include-conf-enabled' \
        "$_ltpd_ce_probe" 2>/dev/null; then
        _n=$((_n + 1))
    fi
    printf '%s' "$_n"
}

# Remove redundant conf-enabled includes that double-load 10-cgi.conf and fail
# with "Duplicate config variable ... cgi.assign" (lighttpd 1.4.82+).
#
# Cases:
#   1) Stock absolute include + Glint relative include (Ubuntu 26.04)
#   2) include-conf-enabled.pl + Glint relative include (older Debian)
#   3) Any two active conf-enabled includes — drop the Glint-marked one
#   4) modules.conf wrongly gained a conf-enabled include (_conf clobber bug)
lighttpd_strip_redundant_conf_enabled_include() {
    _conf="${1:-/etc/lighttpd/lighttpd.conf}"
    _tmp=""
    _count=0
    _has_stock=0
    _main="/etc/lighttpd/lighttpd.conf"

    [ -f "$_conf" ] || return 0

    # modules.conf must never load conf-enabled when lighttpd.conf already does
    # (prior installer bug appended include here after _conf was clobbered).
    case "$_conf" in
        */modules.conf)
            if lighttpd_conf_loads_conf_enabled "$_main" 2>/dev/null \
                && grep -Eq '^[[:space:]]*include[[:space:]].*conf-enabled' \
                    "$_conf" 2>/dev/null; then
                lighttpd_backup_conf_file "$_conf" || return 1
                _tmp=$(mktemp /tmp/glint_ltpd_modce.XXXXXX 2>/dev/null) || return 1
                awk '
                    /# Glint Lite: include enabled configuration snippets/ { next }
                    /^[[:space:]]*include[[:space:]].*conf-enabled/ { next }
                    { print }
                ' "$_conf" > "$_tmp" || {
                    rm -f "$_tmp" 2>/dev/null || true
                    return 1
                }
                if ! lighttpd_safe_mv "$_tmp" "$_conf"; then
                    rm -f "$_tmp" 2>/dev/null || true
                    return 1
                fi
                log_msg "Removed erroneous conf-enabled include from modules.conf"
                info "Removed duplicate conf-enabled include from modules.conf"
                return 0
            fi
            ;;
    esac

    # Always drop a Glint-marked include when any other conf-enabled loader exists.
    _count=$(lighttpd_count_conf_enabled_includes "$_conf")
    if grep -Eq '^[[:space:]]*include[[:space:]]+"/etc/lighttpd/conf-enabled' \
        "$_conf" 2>/dev/null \
        || grep -Fq 'include-conf-enabled' "$_conf" 2>/dev/null; then
        _has_stock=1
    fi

    if [ "$_has_stock" -eq 1 ] \
        || [ "$_count" -gt 1 ]; then
        if grep -Fq 'Glint Lite: include enabled configuration snippets' \
            "$_conf" 2>/dev/null; then
            lighttpd_strip_glint_conf_enabled_include "$_conf" || true
        fi
    fi

    # Also drop an unmarked relative include "conf-enabled/*.conf" when an
    # absolute /etc/lighttpd/conf-enabled include (or include_shell helper)
    # is already present — leftover from older Glint / manual edits.
    _count=$(lighttpd_count_conf_enabled_includes "$_conf")
    if [ "$_count" -gt 1 ] \
        && grep -Eq '^[[:space:]]*include[[:space:]]+"/etc/lighttpd/conf-enabled' \
            "$_conf" 2>/dev/null \
        && grep -Eq '^[[:space:]]*include[[:space:]]+"conf-enabled/\*\.conf"' \
            "$_conf" 2>/dev/null; then
        lighttpd_backup_conf_file "$_conf" || return 1
        _tmp=$(mktemp /tmp/glint_ltpd_dedupe_ce.XXXXXX 2>/dev/null) || return 1
        awk '
            /^[[:space:]]*include[[:space:]]+"conf-enabled\/\*\.conf"/ { next }
            { print }
        ' "$_conf" > "$_tmp" || {
            rm -f "$_tmp" 2>/dev/null || true
            return 1
        }
        if ! lighttpd_safe_mv "$_tmp" "$_conf"; then
            rm -f "$_tmp" 2>/dev/null || true
            return 1
        fi
        log_msg "Removed redundant relative conf-enabled include (absolute include present)"
        info "Removed duplicate conf-enabled include from lighttpd.conf"
    fi

    return 0
}

lighttpd_ensure_conf_layout() {
    # Dedicated name — helpers (disable_missing, auth include, align) all clobber
    # the shared _conf global (POSIX sh has no locals). Never reuse _conf here.
    _layout_conf="${LIGHTTPD_MAIN_CONF:-/etc/lighttpd/lighttpd.conf}"

    lighttpd_detect_layout "$_layout_conf" 2>/dev/null || true
    _layout_conf="${LIGHTTPD_MAIN_CONF:-$_layout_conf}"

    case "${LIGHTTPD_LAYOUT:-}" in
        conf-enabled)
            mkdir -p /etc/lighttpd/conf-available /etc/lighttpd/conf-enabled \
                2>/dev/null || return 1
            ;;
        modules-conf|conf.d)
            mkdir -p /etc/lighttpd/conf.d 2>/dev/null || return 1
            # Do not create conf-enabled unless the active config already uses it;
            # creating empty dirs + later globs causes relative modules.conf failures.
            ;;
        *)
            mkdir -p /etc/lighttpd/conf.d 2>/dev/null || true
            ;;
    esac

    [ -f "$_layout_conf" ] || return 0

    # Repair conf-enabled / modules.conf include conflicts first (layout-driven).
    lighttpd_ensure_conf_enabled_glob_safe "$_layout_conf" || true

    # EPEL/RHEL: modules.conf may actively include conf.d/fastcgi.conf even when
    # lighttpd-fastcgi is not installed. Comment those out so -tt can succeed.
    lighttpd_disable_missing_conf_d_includes || true

    # EPEL: systemd PIDFile path often disagrees with server.pid-file.
    lighttpd_align_systemd_pidfile || true
    lighttpd_ensure_runtime_dirs || true
    lighttpd_disable_duplicate_auth_conf_include || true

    # modules-conf / selective conf.d: never inject Debian-style conf-enabled.
    if lighttpd_needs_suse_module_setup; then
        return 0
    fi

    # conf-enabled layouts: stock already loads conf-enabled (absolute include or
    # include_shell). Strip any Glint/relative duplicate first, then never add.
    lighttpd_strip_redundant_conf_enabled_include "$_layout_conf" || true
    lighttpd_strip_redundant_conf_enabled_include /etc/lighttpd/modules.conf || true
    if lighttpd_conf_loads_conf_enabled "$_layout_conf"; then
        return 0
    fi

    lighttpd_backup_conf_file "$_layout_conf" || return 1
    {
        printf '\n# Glint Lite: include enabled configuration snippets\n'
        printf 'include "conf-enabled/*.conf"\n'
    } >> "$_layout_conf"
    log_msg "Added conf-enabled include to lighttpd.conf"
    lighttpd_ensure_conf_enabled_glob_safe "$_layout_conf" || true
    return 0
}

lighttpd_conf_available_for_mod() {
    _mod=$1
    _dir=""
    _name=""

    for _dir in /etc/lighttpd/conf-available /etc/lighttpd/mods-available; do
        [ -d "$_dir" ] || continue

        for _name in "${_mod}.conf" "10-${_mod}.conf"; do
            if [ -f "${_dir}/${_name}" ]; then
                printf '%s' "${_dir}/${_name}"
                return 0
            fi
        done

        for _file in "${_dir}"/*"${_mod}"*.conf; do
            [ -f "$_file" ] || continue
            printf '%s' "$_file"
            return 0
        done
    done

    if [ -f /etc/lighttpd/modules.conf ] \
        && grep -Eq "mod_${_mod}|\"mod_${_mod}\"" /etc/lighttpd/modules.conf 2>/dev/null; then
        printf '/etc/lighttpd/modules.conf'
        return 0
    fi

    return 1
}

lighttpd_mod_binary_available() {
    _mod=$1
    _path=""

    for _path in \
        "/usr/lib64/lighttpd/mod_${_mod}.so" \
        "/usr/lib/lighttpd/mod_${_mod}.so" \
        "/usr/libexec/lighttpd/mod_${_mod}.so" \
        "/usr/local/lib/lighttpd/mod_${_mod}.so"; do
        if [ -f "$_path" ]; then
            return 0
        fi
    done

    lighttpd_conf_available_for_mod "$_mod" >/dev/null 2>&1 \
        && return 0

    command -v lighttpd >/dev/null 2>&1
}

lighttpd_effective_output() {
    if ! command -v lighttpd >/dev/null 2>&1; then
        return 1
    fi
    if [ ! -f /etc/lighttpd/lighttpd.conf ]; then
        return 1
    fi
    lighttpd_ensure_conf_enabled_glob_safe 2>/dev/null || true
    if command -v timeout >/dev/null 2>&1; then
        timeout 15 lighttpd -p -f /etc/lighttpd/lighttpd.conf 2>/dev/null
        return $?
    fi
    lighttpd -p -f /etc/lighttpd/lighttpd.conf 2>/dev/null
}

lighttpd_module_in_effective_config() {
    _mod=$1
    _out=""

    _out=$(lighttpd_effective_output) || return 1
    if printf '%s' "$_out" | grep -Eq "\"mod_${_mod}\""; then
        return 0
    fi
    if printf '%s' "$_out" | grep -Eq "(^|[[:space:]])mod_${_mod}([[:space:]]|$|\.so)"; then
        return 0
    fi
    return 1
}

lighttpd_output_has_rejected_directives() {
    _output=$1

    printf '%s' "$_output" | grep -Fiq 'unknown config-key'
}

lighttpd_report_rejected_directives() {
    _output=$1

    if printf '%s' "$_output" | grep -Fiq 'unknown config-key: cgi.assign'; then
        error "Required module mod_cgi is not enabled."
        info "Lighttpd rejected cgi.assign — mod_cgi is missing or not loaded."
    fi
    if printf '%s' "$_output" | grep -Fiq 'unknown config-key: alias.url'; then
        error "Required module mod_alias is not enabled."
        info "Lighttpd rejected alias.url — mod_alias is missing or not loaded."
    fi
    if printf '%s' "$_output" | grep -Fiq 'unknown config-key: url.rewrite'; then
        error "Required module mod_rewrite is not enabled."
        info "Lighttpd rejected url.rewrite — mod_rewrite is missing or not loaded."
    fi
    if printf '%s' "$_output" | grep -Fiq 'unknown config-key: auth.'; then
        error "Required Lighttpd authentication modules are not enabled."
        info "Lighttpd rejected auth directives — enable mod_auth and mod_authn_file."
    fi
    if lighttpd_output_has_rejected_directives "$_output"; then
        info "Rejected configuration output:"
        printf '%s\n' "$_output" \
            | grep -Fi 'unknown config-key' \
            | sed 's/^/    /' || true
    fi
}

lighttpd_mod_loaded() {
    _mod=$1

    if lighttpd_module_in_effective_config "$_mod"; then
        return 0
    fi
    # Fallback when lighttpd -p fails (broken conf): check static config text.
    # Avoids cascading "module not loaded" while -tt is failing for other reasons.
    if lighttpd_conf_has_server_module "mod_${_mod}" 2>/dev/null; then
        return 0
    fi
    if [ -d /etc/lighttpd/conf-enabled ]; then
        if grep -REq "^[[:space:]]*server\.modules[[:space:]]*\+=.*\"mod_${_mod}\"" \
            /etc/lighttpd/conf-enabled/ 2>/dev/null; then
            return 0
        fi
        if grep -REq "\"mod_${_mod}\"" /etc/lighttpd/conf-enabled/ 2>/dev/null \
            | grep -Eq "server\.modules"; then
            return 0
        fi
        # Enabled snippet named for the module (10-cgi.conf, etc.)
        if [ -e "/etc/lighttpd/conf-enabled/${_mod}.conf" ] \
            || [ -e "/etc/lighttpd/conf-enabled/10-${_mod}.conf" ] \
            || [ -L "/etc/lighttpd/conf-enabled/${_mod}.conf" ] \
            || [ -L "/etc/lighttpd/conf-enabled/10-${_mod}.conf" ]; then
            return 0
        fi
    fi
    return 1
}

lighttpd_require_modules_loaded() {
    _mod=""
    _fail=0

    for _mod in alias cgi rewrite; do
        if lighttpd_mod_loaded "$_mod"; then
            continue
        fi
        _fail=$((_fail + 1))
        case "$_mod" in
            cgi)
                error "Required module mod_cgi is not enabled."
                info "Enable mod_cgi via lighty-enable-mod, conf-enabled symlink, or server.modules."
                ;;
            alias)
                error "Required module mod_alias is not enabled."
                info "Enable mod_alias via lighty-enable-mod, conf-enabled symlink, or server.modules."
                ;;
            rewrite)
                error "Required module mod_rewrite is not enabled."
                info "Enable mod_rewrite via lighty-enable-mod, conf-enabled symlink, or server.modules."
                ;;
        esac
    done

    if [ "$_fail" -gt 0 ]; then
        log_msg "Lighttpd required modules not loaded (${_fail} missing)"
        return 1
    fi
    return 0
}

lighttpd_mod_in_conf_files() {
    _mod=$1
    _file=""
    _pattern="mod_${_mod}"

    if [ -d /etc/lighttpd/conf-enabled ]; then
        for _file in /etc/lighttpd/conf-enabled/*; do
            [ -f "$_file" ] || continue
            if grep -Fq "$_pattern" "$_file" 2>/dev/null; then
                return 0
            fi
        done
    fi

    if [ -d /etc/lighttpd/conf.d ]; then
        for _file in /etc/lighttpd/conf.d/*; do
            [ -f "$_file" ] || continue
            if grep -Fq "$_pattern" "$_file" 2>/dev/null; then
                return 0
            fi
        done
    fi

    if [ -f /etc/lighttpd/lighttpd.conf ]; then
        if grep -Fq "$_pattern" /etc/lighttpd/lighttpd.conf 2>/dev/null; then
            return 0
        fi
    fi

    return 1
}

lighttpd_conf_has_server_module() {
    _modname=$1
    _base_dir="${2:-/etc/lighttpd}"
    _file=""
    _base=""

    # Prefer the active server.modules file. On SUSE/RPM, orphan conf.d snippets
    # are not loaded unless modules.conf includes them.
    if lighttpd_uses_modules_conf "$_base_dir"; then
        _file="${_base_dir}/modules.conf"
        if [ -f "$_file" ] \
            && grep -Fq "\"${_modname}\"" "$_file" 2>/dev/null \
            && ! grep -Eq "^[[:space:]]*#[[:space:]]*\"${_modname}\"" "$_file" 2>/dev/null; then
            return 0
        fi
        for _file in "${_base_dir}/conf.d"/*; do
            [ -f "$_file" ] || continue
            _base=$(basename "$_file")
            if ! grep -Eq "^[[:space:]]*include[[:space:]].*${_base}" \
                "${_base_dir}/modules.conf" 2>/dev/null; then
                continue
            fi
            if grep -Fq "\"${_modname}\"" "$_file" 2>/dev/null \
                && ! grep -Eq "^[[:space:]]*#[[:space:]]*\"${_modname}\"" \
                    "$_file" 2>/dev/null; then
                return 0
            fi
        done
        return 1
    fi

    # Debian/Ubuntu conf-enabled: only count actively loaded paths.
    # conf-available ships inert snippets until lighty-enable-mod links them
    # into conf-enabled. Scanning conf-available made Ubuntu 26.04 skip
    # enabling mod_rewrite (url.rewrite-once → unknown config-key).
    for _file in "${_base_dir}/modules.conf" \
        "${_base_dir}/lighttpd.conf" \
        "${_base_dir}/conf-enabled"/*; do
        [ -f "$_file" ] || [ -L "$_file" ] || continue
        if grep -Fq "\"${_modname}\"" "$_file" 2>/dev/null \
            && ! grep -Eq "^[[:space:]]*#[[:space:]]*\"${_modname}\"" "$_file" 2>/dev/null; then
            return 0
        fi
    done
    return 1
}

lighttpd_backup_main_conf() {
    lighttpd_backup_conf_file "/etc/lighttpd/lighttpd.conf"
}

lighttpd_backup_conf_file() {
    _lbc_conf=$1
    _lbc_backup=""

    [ -f "$_lbc_conf" ] || return 1
    if [ "$_lbc_conf" = "/etc/lighttpd/lighttpd.conf" ] \
        && [ -n "$LIGHTTPD_MAIN_CONF_BACKUP" ]; then
        return 0
    fi
    _lbc_backup="${_lbc_conf}.glint-backup.$$"
    cp "$_lbc_conf" "$_lbc_backup" 2>/dev/null || return 1
    if [ "$_lbc_conf" = "/etc/lighttpd/lighttpd.conf" ] \
        || [ "$_lbc_conf" = "${LIGHTTPD_MAIN_CONF:-}" ]; then
        LIGHTTPD_MAIN_CONF_BACKUP="$_lbc_backup"
    fi
    log_msg "Backed up $(basename "$_lbc_conf"): $_lbc_backup"
    return 0
}

lighttpd_add_server_module() {
    _modname=$1
    _conf=""
    _tmp=""
    _short=""

    _conf=$(lighttpd_server_modules_config_file)
    [ -f "$_conf" ] || return 1
    if lighttpd_conf_has_server_module "$_modname"; then
        return 0
    fi

    _short=${_modname#mod_}

    lighttpd_backup_conf_file "$_conf" || return 1
    _tmp=$(mktemp /tmp/glint_ltpd_mod.XXXXXX 2>/dev/null) || return 1

    LTPD_MOD_TO_ADD="$_modname" awk '
BEGIN { in_block = 0; depth = 0; added = 0; mod = ENVIRON["LTPD_MOD_TO_ADD"] }
/server\.modules[[:space:]]*(\+=|=)[[:space:]]*\(/ {
    print
    in_block = 1
    line = $0
    opens = gsub(/\(/, "(", line)
    closes = gsub(/\)/, ")", line)
    depth = opens - closes
    if (depth <= 0 && !added) {
        printf "    \"%s\",\n", mod
        added = 1
        in_block = 0
    }
    next
}
in_block {
    line = $0
    opens = gsub(/\(/, "(", line)
    closes = gsub(/\)/, ")", line)
    depth += opens - closes
    if (depth <= 0) {
        if (!added) {
            printf "    \"%s\",\n", mod
            added = 1
        }
        in_block = 0
    }
    print
    next
}
{ print }
' "$_conf" > "$_tmp" || {
        rm -f "$_tmp" 2>/dev/null || true
        return 1
    }

    if ! grep -Fq "\"${_modname}\"" "$_tmp" 2>/dev/null; then
        rm -f "$_tmp" 2>/dev/null || true
        if grep -q 'server\.modules' "$_conf" 2>/dev/null; then
            log_msg "Unable to add ${_modname} to server.modules (block not found in ${_conf})"
            return 1
        fi
        {
            printf '\n# Glint Lite: server modules\n'
            printf 'server.modules += (\n'
            printf '    "%s"\n' "$_modname"
            printf ')\n'
        } >> "$_conf"
        log_msg "Created server.modules block with ${_modname} in $(basename "$_conf")"
        return 0
    fi

    if ! lighttpd_safe_mv "$_tmp" "$_conf"; then
        rm -f "$_tmp" 2>/dev/null || true
        return 1
    fi
    log_msg "Added ${_modname} to server.modules in $(basename "$_conf")"
    return 0
}

lighttpd_ensure_auth_server_modules() {
    _mod=""
    _changed=0

    [ "${INSTALL_HTTP_AUTH:-0}" = "1" ] || return 0
    [ -f /etc/lighttpd/lighttpd.conf ] || return 0

    if lighttpd_needs_suse_module_setup; then
        for _mod in auth authn_file; do
            if lighttpd_mod_loaded "$_mod"; then
                continue
            fi
            if lighttpd_suse_enable_module "$_mod"; then
                _changed=$((_changed + 1))
            fi
        done
    fi

    for _mod in mod_auth mod_authn_file; do
        if lighttpd_conf_has_server_module "$_mod"; then
            continue
        fi
        if lighttpd_add_server_module "$_mod"; then
            _changed=$((_changed + 1))
        fi
    done

    [ "$_changed" -gt 0 ]
}

lighttpd_mod_symlink_enabled() {
    _mod=$1
    _avail=""
    _base=""
    _enabled=""

    _avail=$(lighttpd_conf_available_for_mod "$_mod") || return 1
    _base=$(basename "$_avail")
    _enabled="/etc/lighttpd/conf-enabled/${_base}"

    if [ -L "$_enabled" ] || [ -f "$_enabled" ]; then
        return 0
    fi

    for _enabled in \
        "/etc/lighttpd/conf-enabled/${_mod}.conf" \
        "/etc/lighttpd/conf-enabled/10-${_mod}.conf"
    do
        if [ -L "$_enabled" ] || [ -f "$_enabled" ]; then
            return 0
        fi
    done

    return 1
}

lighttpd_mod_active_in_config() {
    _mod=$1

    lighttpd_mod_loaded "$_mod"
}

lighttpd_mod_enabled() {
    _mod=$1

    if lighttpd_mod_loaded "$_mod"; then
        return 0
    fi

    if lighttpd_conf_has_server_module "mod_${_mod}"; then
        return 0
    fi

    if lighttpd_mod_symlink_enabled "$_mod"; then
        return 0
    fi

    return 1
}

lighttpd_auth_effective_ok() {
    _out=""

    [ "${INSTALL_HTTP_AUTH:-0}" = "1" ] || return 0
    _out=$(lighttpd_effective_config) || return 1
    if ! printf '%s' "$_out" | grep -Fq 'auth.require'; then
        return 1
    fi
    if ! printf '%s' "$_out" | grep -Fq 'auth.backend'; then
        return 1
    fi
    return 0
}

lighttpd_output_has_authn_file_warning() {
    _output=$1

    printf '%s' "$_output" | grep -Fiq 'mod_authn_file' \
        && printf '%s' "$_output" | grep -Fiq 'server.modules'
}

lighttpd_strip_authn_file_warnings() {
    _filtered=""

    [ -n "$GLINT_LIGHTTPD_VALIDATE_WARNINGS" ] || return 0
    _filtered=$(printf '%s' "$GLINT_LIGHTTPD_VALIDATE_WARNINGS" \
        | grep -Eiv 'mod_authn_file|please add.*mod_authn_file' || true)
    GLINT_LIGHTTPD_VALIDATE_WARNINGS="$_filtered"
}

lighttpd_should_suppress_authn_file_warning() {
    [ "$SELECTED_WS" = "lighttpd" ] || return 1
    [ "${INSTALL_HTTP_AUTH:-0}" = "1" ] || return 1
    if lighttpd_conf_has_server_module mod_authn_file \
        && lighttpd_conf_has_server_module mod_auth; then
        lighttpd_strip_authn_file_warnings
        return 0
    fi
    [ "${GLINT_RELOAD_OK:-0}" -eq 1 ] || return 1
    if lighttpd_auth_mod_verified auth && lighttpd_auth_mod_verified authn_file; then
        lighttpd_strip_authn_file_warnings
        return 0
    fi
    return 1
}

lighttpd_resolve_authn_file_warning() {
    _enabled=0
    _modules_fixed=0

    [ "${INSTALL_HTTP_AUTH:-0}" = "1" ] || return 0
    if ! lighttpd_output_has_authn_file_warning "$GLINT_LIGHTTPD_VALIDATE_OUTPUT"; then
        return 0
    fi

    if lighttpd_conf_available_for_mod authn_file >/dev/null 2>&1 \
        && ! lighttpd_mod_loaded authn_file; then
        if command -v lighty-enable-mod >/dev/null 2>&1; then
            if lighty-enable-mod authn_file >/dev/null 2>&1 \
                && lighttpd_mod_loaded authn_file; then
                _enabled=1
            fi
        fi
        if [ "$_enabled" -eq 0 ]; then
            if lighttpd_mod_enable_symlink authn_file 2>/dev/null \
                && lighttpd_mod_loaded authn_file; then
                _enabled=1
            fi
        fi
        if [ "$_enabled" -eq 1 ]; then
            log_msg "Enabled mod_authn_file after lighttpd -tt compatibility warning"
        fi
    fi

    if lighttpd_ensure_auth_server_modules; then
        _modules_fixed=1
    fi

    if [ "$_enabled" -eq 1 ] || [ "$_modules_fixed" -eq 1 ]; then
        if ! lighttpd_run_tt_test 1; then
            return 1
        fi
    fi

    if lighttpd_output_has_authn_file_warning "$GLINT_LIGHTTPD_VALIDATE_OUTPUT"; then
        if lighttpd_auth_effective_ok; then
            lighttpd_strip_authn_file_warnings
            return 0
        fi
        return 1
    fi

    lighttpd_strip_authn_file_warnings
    return 0
}

lighttpd_auth_mod_verified() {
    _mod=$1

    if lighttpd_mod_loaded "$_mod"; then
        return 0
    fi
    return 1
}

lighttpd_mod_enable_symlink() {
    _mod=$1
    _avail=""
    _base=""
    _enabled=""
    _target=""
    _rel=""

    _avail=$(lighttpd_conf_available_for_mod "$_mod") || return 1
    _base=$(basename "$_avail")
    _enabled="/etc/lighttpd/conf-enabled/${_base}"

    mkdir -p /etc/lighttpd/conf-enabled 2>/dev/null || return 1

    case "$_avail" in
        */mods-available/*) _rel="../mods-available/${_base}" ;;
        *) _rel="../conf-available/${_base}" ;;
    esac

    if [ -L "$_enabled" ]; then
        _target=$(readlink "$_enabled" 2>/dev/null)
        case "$_target" in
            "$_rel"|"/etc/lighttpd/conf-available/${_base}"|"/etc/lighttpd/mods-available/${_base}")
                return 0
                ;;
        esac
    elif [ -f "$_enabled" ]; then
        return 0
    fi

    ln -sf "$_rel" "$_enabled" 2>/dev/null || return 1
    return 0
}

lighttpd_enable_conf_basename() {
    _base=$1
    _enabled="/etc/lighttpd/conf-enabled/${_base}"

    [ -n "$_base" ] || return 1
    if [ -L "$_enabled" ] || [ -f "$_enabled" ]; then
        return 0
    fi
    if [ ! -f "/etc/lighttpd/conf-available/${_base}" ]; then
        return 1
    fi
    mkdir -p /etc/lighttpd/conf-enabled 2>/dev/null || return 1
    ln -sf "../conf-available/${_base}" "$_enabled" 2>/dev/null || return 1
    return 0
}

lighttpd_conf_enabled_path() {
    _path=$1
    _base=""

    _base=$(basename "$_path")
    if [ -L "/etc/lighttpd/conf-enabled/${_base}" ] \
        || [ -f "/etc/lighttpd/conf-enabled/${_base}" ]; then
        printf '/etc/lighttpd/conf-enabled/%s' "$_base"
        return 0
    fi
    printf '%s' "$_path"
}

lighttpd_conf_d_file_is_included() {
    _base=$1

    [ -n "$_base" ] || return 1
    if [ -f /etc/lighttpd/modules.conf ] \
        && grep -Eq "^[[:space:]]*include[[:space:]].*${_base}" \
            /etc/lighttpd/modules.conf 2>/dev/null; then
        return 0
    fi
    if [ -f /etc/lighttpd/lighttpd.conf ] \
        && grep -Eq "^[[:space:]]*include[[:space:]].*${_base}" \
            /etc/lighttpd/lighttpd.conf 2>/dev/null; then
        return 0
    fi
    # Blanket conf.d include (non-SUSE layouts).
    if [ -f /etc/lighttpd/lighttpd.conf ] \
        && grep -Eq '^[[:space:]]*include[[:space:]].*conf\.d/\*\.conf' \
            /etc/lighttpd/lighttpd.conf 2>/dev/null; then
        return 0
    fi
    return 1
}

lighttpd_find_cgi_assign_file() {
    _file=""
    _base=""

    for _file in /etc/lighttpd/conf-enabled/* /etc/lighttpd/conf-available/* \
        /etc/lighttpd/conf.d/*; do
        [ -f "$_file" ] || continue
        _base=$(basename "$_file")
        case "$_base" in
            95-glint-lite.conf) continue ;;
        esac
        # On SUSE, conf.d snippets exist but are inactive until modules.conf
        # includes them — ignore orphans.
        case "$_file" in
            */conf.d/*)
                if ! lighttpd_conf_d_file_is_included "$_base"; then
                    continue
                fi
                ;;
        esac
        if grep -Fq 'cgi.assign' "$_file" 2>/dev/null; then
            GLINT_LTPD_CGI_SOURCE="$_file"
            return 0
        fi
    done

    if [ -f /etc/lighttpd/lighttpd.conf ] \
        && grep -Fq 'cgi.assign' /etc/lighttpd/lighttpd.conf 2>/dev/null; then
        GLINT_LTPD_CGI_SOURCE="/etc/lighttpd/lighttpd.conf"
        return 0
    fi

    GLINT_LTPD_CGI_SOURCE=""
    return 1
}

lighttpd_cgi_assign_has_sh() {
    _file=${1:-$GLINT_LTPD_CGI_SOURCE}

    [ -n "$_file" ] && [ -f "$_file" ] || return 1
    # Only match inside cgi.assign / cgi.assign += blocks — never mimetype.assign
    # (EPEL mime.conf has ".sh" => "application/x-sh").
    awk '
        /^[[:space:]]*#/ { next }
        /^[[:space:]]*cgi\.assign([[:space:]]|\+=|=)/ { in_cgi = 1 }
        in_cgi && /"\.sh"[[:space:]]*=>/ { found = 1; exit }
        in_cgi && /'\''\.sh'\''[[:space:]]*=>/ { found = 1; exit }
        in_cgi && /\)/ { in_cgi = 0 }
        END { exit found ? 0 : 1 }
    ' "$_file"
}

# Debian/Ubuntu 10-cgi.conf often uses cgi.assign = ( "" => "" ) under /cgi-bin/,
# which executes every file as CGI (including .sh with a shebang). Treat that
# as sufficient so we do not install a second cgi.assign and hit duplicates.
lighttpd_cgi_assign_is_binary_all() {
    _file=${1:-$GLINT_LTPD_CGI_SOURCE}

    [ -n "$_file" ] && [ -f "$_file" ] || return 1
    awk '
        /^[[:space:]]*#/ { next }
        /^[[:space:]]*cgi\.assign([[:space:]]|\+=|=)/ { in_cgi = 1 }
        in_cgi && /""[[:space:]]*=>[[:space:]]*""/ { found = 1; exit }
        in_cgi && /'\'''\''[[:space:]]*=>[[:space:]]*'\'''\''/ { found = 1; exit }
        in_cgi && /\)/ { in_cgi = 0 }
        END { exit found ? 0 : 1 }
    ' "$_file"
}

lighttpd_cgi_assign_covers_shell_scripts() {
    _file=${1:-$GLINT_LTPD_CGI_SOURCE}

    lighttpd_cgi_assign_has_sh "$_file" && return 0
    lighttpd_cgi_assign_is_binary_all "$_file" && return 0
    return 1
}

# True if a cgi.assign .sh handler is a real interpreter (path or empty), not a MIME type.
lighttpd_cgi_handler_is_valid() {
    _handler=$1

    case "$_handler" in
        "")
            # Empty string => execute as binary CGI (valid lighttpd form).
            # Also used when Ubuntu's "" => "" covers all extensions.
            return 0
            ;;
        /*)
            return 0
            ;;
        *)
            return 1
            ;;
    esac
}

# True if any active Lighttpd CGI config maps .sh (not merely has cgi.assign).
lighttpd_cgi_assign_has_sh_anywhere() {
    _file=""
    _base=""
    _handler=""

    for _file in /etc/lighttpd/conf-enabled/* /etc/lighttpd/conf-available/* \
        /etc/lighttpd/conf.d/*; do
        [ -f "$_file" ] || continue
        _base=$(basename "$_file")
        case "$_file" in
            */conf.d/*)
                if ! lighttpd_conf_d_file_is_included "$_base"; then
                    continue
                fi
                ;;
        esac
        if lighttpd_cgi_assign_is_binary_all "$_file"; then
            GLINT_LTPD_CGI_SOURCE="$_file"
            return 0
        fi
        if lighttpd_cgi_assign_has_sh "$_file"; then
            _handler=$(lighttpd_cgi_handler_from_source "$_file" || true)
            if lighttpd_cgi_handler_is_valid "$_handler"; then
                GLINT_LTPD_CGI_SOURCE="$_file"
                return 0
            fi
        fi
    done

    if [ -f /etc/lighttpd/lighttpd.conf ]; then
        if lighttpd_cgi_assign_is_binary_all /etc/lighttpd/lighttpd.conf; then
            GLINT_LTPD_CGI_SOURCE="/etc/lighttpd/lighttpd.conf"
            return 0
        fi
        if lighttpd_cgi_assign_has_sh /etc/lighttpd/lighttpd.conf; then
            _handler=$(lighttpd_cgi_handler_from_source /etc/lighttpd/lighttpd.conf || true)
            if lighttpd_cgi_handler_is_valid "$_handler"; then
                GLINT_LTPD_CGI_SOURCE="/etc/lighttpd/lighttpd.conf"
                return 0
            fi
        fi
    fi
    return 1
}

lighttpd_cgi_handler_from_source() {
    _file=${1:-$GLINT_LTPD_CGI_SOURCE}
    _line=""
    _handler=""

    [ -n "$_file" ] && [ -f "$_file" ] || return 1

    _line=$(awk '
        /^[[:space:]]*#/ { next }
        /^[[:space:]]*cgi\.assign([[:space:]]|\+=|=)/ { in_cgi = 1 }
        in_cgi && /"\.sh"[[:space:]]*=>/ { print; exit }
        in_cgi && /'\''\.sh'\''[[:space:]]*=>/ { print; exit }
        in_cgi && /\)/ { in_cgi = 0 }
    ' "$_file" 2>/dev/null) || true

    if [ -z "$_line" ]; then
        printf ''
        return 1
    fi

    _handler=$(printf '%s\n' "$_line" \
        | sed -n 's/.*"\.sh"[[:space:]]*=>[[:space:]]*"\([^"]*\)".*/\1/p' \
        | head -1)
    if [ -z "$_handler" ]; then
        _handler=$(printf '%s\n' "$_line" \
            | sed -n "s/.*'\.sh'[[:space:]]*=>[[:space:]]*'\([^']*\)'.*/\1/p" \
            | head -1)
    fi

    # Empty string is a valid binary-CGI handler when the => "" form matched.
    if [ -z "$_handler" ]; then
        if printf '%s\n' "$_line" | grep -Eq '"\.sh"[[:space:]]*=>[[:space:]]*""'; then
            printf ''
            return 0
        fi
        printf ''
        return 1
    fi

    printf '%s' "$_handler"
}

lighttpd_cgi_bin_alias_detected() {
    _file=""
    _base=""

    for _file in /etc/lighttpd/conf-enabled/* /etc/lighttpd/conf-available/* \
        /etc/lighttpd/conf.d/*; do
        [ -f "$_file" ] || continue
        _base=$(basename "$_file")
        case "$_base" in
            95-glint-lite.conf) continue ;;
        esac
        case "$_file" in
            */conf.d/*)
                if ! lighttpd_conf_d_file_is_included "$_base"; then
                    continue
                fi
                ;;
        esac
        if grep -Fq '"/cgi-bin/"' "$_file" 2>/dev/null; then
            return 0
        fi
    done

    if [ -f /etc/lighttpd/lighttpd.conf ] \
        && grep -Fq '"/cgi-bin/"' /etc/lighttpd/lighttpd.conf 2>/dev/null; then
        return 0
    fi

    return 1
}

# Resolved path of the installed Glint app routing snippet (any layout).
lighttpd_app_conf_file() {
    _ltpd_app=""

    for _ltpd_app in \
        "$(lighttpd_glint_snippet_path "$LIGHTTPD_CONF_NAME" 2>/dev/null || true)" \
        "/etc/lighttpd/conf.d/${LIGHTTPD_CONF_NAME}" \
        "${LIGHTTPD_CONF_ENABLED}" \
        "${LIGHTTPD_CONF_AVAILABLE}"
    do
        [ -n "$_ltpd_app" ] || continue
        if [ -f "$_ltpd_app" ] || [ -L "$_ltpd_app" ]; then
            printf '%s\n' "$_ltpd_app"
            return 0
        fi
    done
    return 1
}

lighttpd_glint_cgi_alias_exposed() {
    _file=""

    _file=$(lighttpd_app_conf_file) || return 1
    if grep -E '"/glint/?"[[:space:]]*=>[[:space:]]*"[^"]*cgi-bin' "$_file" 2>/dev/null \
        | grep -vq '^[[:space:]]*#'; then
        return 0
    fi
    if grep -E '"/glint"[[:space:]]*=>[[:space:]]*"[^"]*cgi-bin' "$_file" 2>/dev/null \
        | grep -vq '^[[:space:]]*#'; then
        return 0
    fi
    return 1
}

lighttpd_rewrites_use_cgi_path() {
    _file=""

    _file=$(lighttpd_app_conf_file) || return 1
    grep -Fq '/cgi-bin/glint/' "$_file" 2>/dev/null
}

build_cgi_assign_block() {
    # append: merge with an existing distro cgi.assign (.pl/.cgi) via +=
    # replace/default: sole cgi.assign when none exists
    _mode=${1:-replace}

    if [ "$_mode" = "append" ]; then
        cat <<EOF
cgi.assign += (
    ".sh" => "/bin/sh"
)
EOF
    else
        cat <<EOF
cgi.assign = (
    ".sh" => "/bin/sh"
)
EOF
    fi
}

build_cgi_bin_alias_block() {
    cat <<EOF

alias.url += (
    "/cgi-bin/" => "${LIGHTTPD_CGI_ROOT}/"
)
EOF
}

render_lighttpd_cgi_template() {
    _template=$1
    _output=$2
    _assign_block=$3
    _alias_block=$4

    if [ ! -f "$_template" ]; then
        error "Configuration template not found: $_template"
        return 1
    fi

    RENDER_WEB_USER="$WEB_USER" \
    RENDER_CGI_ASSIGN_BLOCK="$_assign_block" \
    RENDER_CGI_BIN_ALIAS_BLOCK="$_alias_block" \
    awk '
    {
        line = $0
        gsub("@@" "WEB_USER" "@@", ENVIRON["RENDER_WEB_USER"], line)
        gsub("@@" "CGI_ASSIGN_BLOCK" "@@", ENVIRON["RENDER_CGI_ASSIGN_BLOCK"], line)
        gsub("@@" "CGI_BIN_ALIAS_BLOCK" "@@", ENVIRON["RENDER_CGI_BIN_ALIAS_BLOCK"], line)
        print line
    }
    ' "$_template" > "$_output" || return 1

    return 0
}

install_lighttpd_cgi_symlink() {
    _dest="${LIGHTTPD_CGI_SYMLINK}"
    _src="${INSTALL_DIR}/cgi-bin"
    _target=""

    if [ ! -d "$_src" ]; then
        error "Glint CGI source missing: $_src"
        return 1
    fi

    if ! mkdir -p "$LIGHTTPD_CGI_ROOT" 2>/dev/null; then
        error "Unable to create ${LIGHTTPD_CGI_ROOT}"
        return 1
    fi

    if [ -L "$_dest" ]; then
        _target=$(readlink "$_dest" 2>/dev/null)
        case "$_target" in
            "$_src"|"${INSTALL_DIR}/cgi-bin"|"${INSTALL_DIR%/}/cgi-bin")
                success "CGI symlink up to date"
                log_msg "Lighttpd CGI symlink OK: $_dest -> $_target"
                return 0
                ;;
        esac
    elif [ -e "$_dest" ]; then
        error "CGI path exists and is not a Glint symlink: $_dest"
        info "Suggested fix: remove or relocate $_dest and rerun install.sh"
        return 1
    fi

    if ln -sf "$_src" "$_dest" 2>/dev/null; then
        success "CGI symlink: ${_dest} -> ${_src}"
        log_msg "Lighttpd CGI symlink created: $_dest -> $_src"
        return 0
    fi

    error "Unable to create CGI symlink: $_dest"
    return 1
}

# Restore SELinux labels on Lighttpd config paths Glint may have rewritten.
lighttpd_restore_config_contexts() {
    if type security_restore_context >/dev/null 2>&1; then
        security_restore_context \
            "${LIGHTTPD_MAIN_CONF:-/etc/lighttpd/lighttpd.conf}" \
            /etc/lighttpd/modules.conf \
            /etc/lighttpd/conf.d \
            /etc/lighttpd/conf-available \
            /etc/lighttpd/conf-enabled \
            /etc/lighttpd/glint-lite.htpasswd
        return 0
    fi
    if command -v restorecon >/dev/null 2>&1; then
        restorecon -F \
            "${LIGHTTPD_MAIN_CONF:-/etc/lighttpd/lighttpd.conf}" \
            /etc/lighttpd/modules.conf \
            /etc/lighttpd/conf.d \
            /etc/lighttpd/conf-available \
            /etc/lighttpd/conf-enabled \
            /etc/lighttpd/glint-lite.htpasswd \
            2>/dev/null || true
    fi
    return 0
}

lighttpd_run_tt_test() {
    _capture_warnings=$1
    _output=""
    _rc=0
    _warnings=""
    _tt_conf="${LIGHTTPD_MAIN_CONF:-/etc/lighttpd/lighttpd.conf}"

    # Config edits use cat> which clears SELinux labels; restore before -tt
    # under systemd or a confined context.
    lighttpd_restore_config_contexts || true
    # EPEL/RHEL modules.conf may still reference missing conf.d snippets
    # (fastcgi.conf). Re-run immediately before -tt so a later module rewrite
    # cannot leave a broken include in place. Safe on SUSE (no-op if present).
    lighttpd_disable_missing_conf_d_includes || true

    GLINT_LIGHTTPD_VALIDATE_OUTPUT=""
    if [ "$_capture_warnings" = "1" ]; then
        GLINT_LIGHTTPD_VALIDATE_WARNINGS=""
    fi
    GLINT_VALIDATE_COMMAND="lighttpd -tt -f ${_tt_conf}"

    if ! command -v lighttpd >/dev/null 2>&1; then
        return 1
    fi
    if [ ! -f "$_tt_conf" ]; then
        return 1
    fi

    _output=$(lighttpd -tt -f "$_tt_conf" 2>&1) || _rc=$?
    GLINT_LIGHTTPD_VALIDATE_OUTPUT="$_output"
    GLINT_VALIDATE_OUTPUT="$_output"

    if [ "$_capture_warnings" = "1" ]; then
        _warnings=$(printf '%s' "$_output" | grep -Ei 'WARNING|\(ignored\)' || true)
        if [ -n "$_warnings" ]; then
            GLINT_LIGHTTPD_VALIDATE_WARNINGS="$_warnings"
        fi
    fi

    if [ "$_rc" -ne 0 ]; then
        ws_extract_validate_diagnostics "$_output"
        lighttpd_report_rejected_directives "$_output"
        if [ -n "$GLINT_LIGHTTPD_VALIDATE_WARNINGS" ]; then
            GLINT_VALIDATE_WARNINGS="$GLINT_LIGHTTPD_VALIDATE_WARNINGS"
        fi
        return 1
    fi
    if lighttpd_output_has_fatal_errors "$_output"; then
        ws_extract_validate_diagnostics "$_output"
        lighttpd_report_rejected_directives "$_output"
        if [ -n "$GLINT_LIGHTTPD_VALIDATE_WARNINGS" ]; then
            GLINT_VALIDATE_WARNINGS="$GLINT_LIGHTTPD_VALIDATE_WARNINGS"
        fi
        return 1
    fi
    return 0
}

lighttpd_validate_config() {
    lighttpd_run_tt_test 0
}

lighttpd_output_has_fatal_errors() {
    _output=$1

    if lighttpd_output_has_rejected_directives "$_output"; then
        return 0
    fi
    if printf '%s' "$_output" | grep -Eiq \
        'syntax error|parse error|fatal|configuration failed'; then
        return 0
    fi
    if printf '%s' "$_output" | grep -Ei 'ERROR' \
        | grep -Eiv 'WARNING|\(ignored\)' >/dev/null 2>&1; then
        return 0
    fi
    return 1
}

install_lighttpd_cgi_if_needed() {
    _template=""
    _tmp=""
    _dest=""
    _base=""
    _need_assign=1
    _need_alias=1
    _assign_block=""
    _alias_block=""
    _assign_mode=replace

    lighttpd_ensure_conf_layout || true

    if lighttpd_cgi_assign_has_sh_anywhere; then
        _need_assign=0
        _base=$(basename "$GLINT_LTPD_CGI_SOURCE")
        case "$GLINT_LTPD_CGI_SOURCE" in
            */conf-available/*)
                lighttpd_enable_conf_basename "$_base" || true
                ;;
        esac
    elif lighttpd_find_cgi_assign_file; then
        # Distro cgi.assign exists (often .pl/.cgi only). Append .sh mapping.
        _base=$(basename "$GLINT_LTPD_CGI_SOURCE")
        case "$GLINT_LTPD_CGI_SOURCE" in
            */conf-available/*)
                lighttpd_enable_conf_basename "$_base" || true
                ;;
        esac
        info "Existing cgi.assign lacks .sh handler; installing Glint CGI assign"
        log_msg "cgi.assign in ${GLINT_LTPD_CGI_SOURCE} has no .sh mapping"
        _need_assign=1
        _assign_mode=append
    fi

    if lighttpd_cgi_bin_alias_detected; then
        _need_alias=0
    fi

    if [ "$_need_assign" -eq 0 ] && [ "$_need_alias" -eq 0 ]; then
        GLINT_LTPD_CGI_MANAGED=0
        log_msg "Using existing Lighttpd CGI infrastructure"
        return 0
    fi

    _template="${INSTALLER_DIR}/templates/lighttpd/15-glint-cgi.conf.in"
    # Layout-aware dest (conf.d on RHEL/EPEL/SUSE; conf-available on Debian).
    # Render under /tmp — never assume conf-available/ exists.
    _dest=$(lighttpd_glint_snippet_path "$LIGHTTPD_CGI_CONF_NAME") || return 1
    _tmp=$(mktemp /tmp/glint_ltpd_cgi_render.XXXXXX 2>/dev/null) || {
        error "Unable to create temporary CGI configuration"
        return 1
    }

    if [ "$_need_assign" -eq 1 ]; then
        if ! lighttpd_mod_loaded cgi; then
            rm -f "$_tmp" 2>/dev/null || true
            error "Required module mod_cgi is not enabled."
            info "Enable mod_cgi before installing CGI configuration."
            return 1
        fi
        _assign_block=$(build_cgi_assign_block "$_assign_mode")
    fi
    if [ "$_need_alias" -eq 1 ]; then
        if ! lighttpd_mod_loaded alias; then
            rm -f "$_tmp" 2>/dev/null || true
            error "Required module mod_alias is not enabled."
            info "Enable mod_alias before installing CGI alias configuration."
            return 1
        fi
        _alias_block=$(build_cgi_bin_alias_block)
    fi

    if ! render_lighttpd_cgi_template "$_template" "$_tmp" \
        "$_assign_block" "$_alias_block"; then
        rm -f "$_tmp" 2>/dev/null || true
        return 1
    fi

    GLINT_LTPD_CGI_MANAGED=1
    GLINT_TEMPLATE_RENDERED=1
    if ! install_config "$_dest" "$_tmp" 0; then
        GLINT_LTPD_CGI_MANAGED=0
        return 1
    fi
    if ! finalize_webserver_config_install \
        "$_dest" glint-cgi 0; then
        GLINT_LTPD_CGI_MANAGED=0
        return 1
    fi

    if lighttpd_needs_suse_module_setup \
        && [ -e "/etc/lighttpd/conf.d/${LIGHTTPD_CGI_CONF_NAME}" ]; then
        GLINT_LTPD_CGI_SOURCE="/etc/lighttpd/conf.d/${LIGHTTPD_CGI_CONF_NAME}"
    elif [ -e "$LIGHTTPD_CGI_CONF_ENABLED" ]; then
        GLINT_LTPD_CGI_SOURCE="$LIGHTTPD_CGI_CONF_ENABLED"
    elif [ -e "$_dest" ]; then
        GLINT_LTPD_CGI_SOURCE="$_dest"
    else
        GLINT_LTPD_CGI_SOURCE="$LIGHTTPD_CGI_CONF_AVAILABLE"
    fi
    log_msg "Installed Glint Lighttpd CGI infrastructure: ${GLINT_LTPD_CGI_SOURCE}"
    return 0
}

report_lighttpd_cgi_status() {
    _handler=""
    _source=""
    _cgi_ok=1
    _assign_ok=1
    _rewrite_mod_ok=1
    _rewrite_cfg_ok=1
    _symlink_ok=1
    _alias_mod_ok=1
    _glint_alias_ok=1

    section "Lighttpd CGI"

    if lighttpd_mod_verified cgi; then
        print_verify "mod_cgi loaded" 0
        _cgi_ok=0
    else
        print_verify "mod_cgi loaded" 1
        error "Required module mod_cgi is not enabled."
    fi

    if lighttpd_mod_verified alias; then
        print_verify "mod_alias loaded" 0
        _alias_mod_ok=0
    else
        print_verify "mod_alias loaded" 1
        error "Required module mod_alias is not enabled."
    fi

    if lighttpd_mod_verified rewrite; then
        print_verify "mod_rewrite loaded" 0
        _rewrite_mod_ok=0
    else
        print_verify "mod_rewrite loaded" 1
        error "Required module mod_rewrite is not enabled."
    fi

    if lighttpd_cgi_assign_has_sh_anywhere; then
        _source=$(lighttpd_conf_enabled_path "$GLINT_LTPD_CGI_SOURCE")
        _handler=$(lighttpd_cgi_handler_from_source "$GLINT_LTPD_CGI_SOURCE" || true)
        if lighttpd_cgi_handler_is_valid "$_handler"; then
            print_verify "CGI assignment detected" 0
            _assign_ok=0
            info "Source: $_source"
            [ -n "$_handler" ] || _handler="(binary CGI)"
            success_kv "CGI handler" "$_handler"
        else
            print_verify "CGI assignment detected" 1
            info "Source: $_source"
            error "cgi.assign .sh handler is not a usable interpreter: ${_handler}"
            info "Suggested fix: install 15-glint-cgi.conf with \".sh\" => \"/bin/sh\""
        fi
    elif lighttpd_find_cgi_assign_file; then
        print_verify "CGI assignment detected" 1
        _source=$(lighttpd_conf_enabled_path "$GLINT_LTPD_CGI_SOURCE")
        info "Source: $_source"
        error "cgi.assign is present but does not map .sh to a CGI handler"
        info "Suggested fix: install 15-glint-cgi.conf with \".sh\" => \"/bin/sh\""
    else
        print_verify "CGI assignment detected" 1
        error "No global cgi.assign found in Lighttpd configuration"
        info "Suggested fix: ensure mod_cgi is enabled and install 15-glint-cgi.conf or enable the distribution CGI configuration"
    fi

    if [ -L "$LIGHTTPD_CGI_SYMLINK" ] && [ -x "${LIGHTTPD_CGI_SYMLINK}/dashboard.sh" ]; then
        print_verify "CGI symlink" 0
        info "Path: ${LIGHTTPD_CGI_SYMLINK} -> $(readlink "$LIGHTTPD_CGI_SYMLINK" 2>/dev/null)"
        _symlink_ok=0
    else
        print_verify "CGI symlink" 1
    fi

    if lighttpd_rewrites_use_cgi_path; then
        print_verify "Clean URL rewrites" 0
        _rewrite_cfg_ok=0
    else
        print_verify "Clean URL rewrites" 1
    fi

    if lighttpd_glint_cgi_alias_exposed; then
        print_verify "No CGI directory exposed under /glint/" 1
        error "/glint/ is aliased to cgi-bin — scripts will be served as static files"
    else
        print_verify "No CGI directory exposed under /glint/" 0
        _glint_alias_ok=0
    fi

    if [ "$_cgi_ok" -eq 0 ] && [ "$_alias_mod_ok" -eq 0 ] \
        && [ "$_assign_ok" -eq 0 ] \
        && [ "$_symlink_ok" -eq 0 ] && [ "$_rewrite_mod_ok" -eq 0 ] \
        && [ "$_rewrite_cfg_ok" -eq 0 ] && [ "$_glint_alias_ok" -eq 0 ]; then
        return 0
    fi
    error "Application routing unavailable."
    return 1
}

lighttpd_mod_verified() {
    _mod=$1

    if ! lighttpd_mod_loaded "$_mod"; then
        return 1
    fi
    if ! lighttpd_validate_config; then
        return 1
    fi
    return 0
}

verify_webserver_modules() {
    _mod=""
    _fail=0

    case "$SELECTED_WS" in
        lighttpd)
            if ! lighttpd_validate_config; then
                ws_extract_validate_diagnostics "$GLINT_VALIDATE_OUTPUT"
                print_config_validation_failure
                error "Lighttpd rejected configuration."
                log_msg "Lighttpd -tt failed during module verification"
                return 1
            fi
            if ! lighttpd_require_modules_loaded; then
                return 1
            fi
            for _mod in alias cgi rewrite; do
                if lighttpd_mod_verified "$_mod"; then
                    print_verify "mod_${_mod} loaded" 0
                else
                    print_verify "mod_${_mod} loaded" 1
                    case "$_mod" in
                        cgi) error "Required module mod_cgi is not enabled." ;;
                        alias) error "Required module mod_alias is not enabled." ;;
                        rewrite) error "Required module mod_rewrite is not enabled." ;;
                    esac
                    _fail=$((_fail + 1))
                fi
            done
            if [ "${INSTALL_HTTP_AUTH:-0}" = "1" ]; then
                for _mod in auth authn_file; do
                    if lighttpd_auth_mod_verified "$_mod"; then
                        print_verify "mod_${_mod} loaded" 0
                    else
                        print_verify "mod_${_mod} loaded" 1
                        error "Required module mod_${_mod} is not enabled."
                        _fail=$((_fail + 1))
                    fi
                done
            fi
            if [ "$_fail" -gt 0 ]; then
                log_msg "Lighttpd module verification failed (${_fail} module(s))"
                return 1
            fi
            ;;
    esac
    return 0
}

enable_lighttpd_auth_mod() {
    _mod=$1

    if lighttpd_mod_loaded "$_mod"; then
        return 0
    fi
    if lighttpd_needs_suse_module_setup; then
        lighttpd_ensure_conf_enabled_glob_safe || true
        if lighttpd_suse_enable_module "$_mod" && lighttpd_mod_loaded "$_mod"; then
            log_msg "Lighttpd auth module $_mod enabled via SUSE/RPM layout"
            return 0
        fi
    fi
    if lighttpd_conf_available_for_mod "$_mod" >/dev/null 2>&1; then
        enable_lighttpd_mod "$_mod"
        return $?
    fi
    if lighttpd_add_server_module "mod_${_mod}"; then
        if lighttpd_mod_loaded "$_mod"; then
            log_msg "Lighttpd module $_mod enabled via server.modules"
            return 0
        fi
    fi
    error "Required module mod_${_mod} is not enabled."
    log_msg "Lighttpd auth module $_mod unavailable"
    return 1
}

enable_lighttpd_mod() {
    _mod=$1
    _err=""
    _rc=0

    if lighttpd_mod_loaded "$_mod"; then
        return 0
    fi

    if ! lighttpd_mod_binary_available "$_mod"; then
        log_msg "Lighttpd module $_mod: no module file detected; trying config enablement"
    fi

    if lighttpd_needs_suse_module_setup; then
        lighttpd_ensure_conf_enabled_glob_safe || true
        if lighttpd_suse_enable_module "$_mod" && lighttpd_mod_loaded "$_mod"; then
            log_msg "Lighttpd module $_mod enabled via SUSE/RPM layout"
            return 0
        fi
    fi

    if command -v lighty-enable-mod >/dev/null 2>&1; then
        if command -v timeout >/dev/null 2>&1; then
            _err=$(timeout 30 lighty-enable-mod "$_mod" 2>&1) || _rc=$?
        else
            _err=$(lighty-enable-mod "$_mod" 2>&1) || _rc=$?
        fi
        # Exit 2 = already enabled (Debian man page: minor flaw, not failure).
        if [ "$_rc" -eq 2 ]; then
            _rc=0
        fi
        if [ "$_rc" -eq 0 ] && lighttpd_mod_loaded "$_mod"; then
            log_msg "Lighttpd module $_mod enabled via lighty-enable-mod"
            return 0
        fi
        # Enable reported success / already-enabled but -p could not confirm yet
        # (transient); treat "already enabled" as OK when conf-enabled link exists.
        if [ "$_rc" -eq 0 ] \
            || printf '%s' "$_err" | grep -Fiq 'already enabled'; then
            if lighttpd_mod_enable_symlink "$_mod" 2>/dev/null \
                || lighttpd_conf_available_for_mod "$_mod" >/dev/null 2>&1; then
                if lighttpd_mod_loaded "$_mod"; then
                    log_msg "Lighttpd module $_mod already enabled (lighty-enable-mod)"
                    return 0
                fi
            fi
        fi
    fi

    if lighttpd_mod_enable_symlink "$_mod"; then
        if lighttpd_mod_loaded "$_mod"; then
            log_msg "Lighttpd module $_mod enabled via conf-enabled symlink"
            return 0
        fi
    fi

    if lighttpd_add_server_module "mod_${_mod}"; then
        if lighttpd_conf_available_for_mod "$_mod" >/dev/null 2>&1; then
            lighttpd_mod_enable_symlink "$_mod" 2>/dev/null || true
        fi
        if lighttpd_mod_loaded "$_mod"; then
            log_msg "Lighttpd module $_mod enabled via server.modules"
            return 0
        fi
    fi

    error "Failed enabling Lighttpd module: $_mod"
    if [ -n "$_err" ]; then
        printf '  Reason:\n'
        printf '%s\n' "$_err" | sed 's/^/    /'
    else
        _avail=$(lighttpd_conf_available_for_mod "$_mod") || _avail=""
        if [ -z "$_avail" ]; then
            printf '  Reason:\n'
            printf '    unable to enable module (no conf-available entry and server.modules update failed)\n'
        fi
    fi
    log_msg "Unable to enable Lighttpd module $_mod: ${_err:-enable failed}"
    return 1
}

_lighttpd_reload_if_valid() {
    _svc=""

    if ! lighttpd_validate_config; then
        return 1
    fi
    _svc=$(webserver_service_name)
    [ -n "$_svc" ] || return 1
    if ! service_is_active "$_svc"; then
        return 0
    fi
    if reload_service "$_svc"; then
        log_msg "$_svc reload succeeded after module enablement"
        return 0
    fi
    if restart_service "$_svc"; then
        log_msg "$_svc restart succeeded after module enablement"
        return 0
    fi
    return 1
}

enable_lighttpd_modules() {
    _mod=""
    _fail=0
    _changed=0

    lighttpd_ensure_conf_layout || {
        error "Unable to prepare Lighttpd configuration layout"
        return 1
    }
    lighttpd_ensure_conf_enabled_glob_safe || true
    # Always scrub missing conf.d includes before enabling modules / -tt.
    lighttpd_disable_missing_conf_d_includes || true

    if lighttpd_needs_suse_module_setup; then
        info "Enabling Lighttpd modules for layout=${LIGHTTPD_LAYOUT:-detected}"
        # Force the SLES basedir repair again immediately before module writes.
        lighttpd_repair_conf_enabled_modules_basedir \
            "${LIGHTTPD_MAIN_CONF:-/etc/lighttpd/lighttpd.conf}" || true
        lighttpd_disable_missing_conf_d_includes || true
        lighttpd_strip_glint_blanket_conf_d_include || true
        lighttpd_strip_glint_conf_enabled_include || true
        if lighttpd_suse_enable_required_modules; then
            _changed=$((_changed + 1))
        else
            error "Unable to prepare required Lighttpd modules for ${LIGHTTPD_LAYOUT:-RPM} layout"
            _fail=$((_fail + 1))
        fi
        # Module enablement may rewrite modules.conf; scrub missing includes again.
        lighttpd_disable_missing_conf_d_includes || true
    fi

    for _mod in alias cgi rewrite; do
        info "Lighttpd module: mod_${_mod}"
        if lighttpd_mod_loaded "$_mod"; then
            print_verify "mod_${_mod} loaded" 0
        elif enable_lighttpd_mod "$_mod"; then
            print_verify "mod_${_mod} loaded" 0
            _changed=$((_changed + 1))
        else
            print_verify "mod_${_mod} loaded" 1
            _fail=$((_fail + 1))
        fi
    done

    if [ "${INSTALL_HTTP_AUTH:-0}" = "1" ]; then
        for _mod in auth authn_file; do
            if lighttpd_mod_loaded "$_mod"; then
                print_verify "mod_${_mod} loaded" 0
            elif enable_lighttpd_auth_mod "$_mod"; then
                print_verify "mod_${_mod} loaded" 0
                _changed=$((_changed + 1))
            else
                print_verify "mod_${_mod} loaded" 1
                _fail=$((_fail + 1))
            fi
        done
        if lighttpd_ensure_auth_server_modules; then
            _changed=$((_changed + 1))
        fi
    fi

    if [ "$_changed" -gt 0 ]; then
        _lighttpd_reload_if_valid || true
    fi

    if ! lighttpd_validate_config; then
        error "Lighttpd rejected configuration during module setup."
        if [ -n "${GLINT_VALIDATE_OUTPUT:-}" ]; then
            info "lighttpd -tt output (first lines):"
            printf '%s\n' "$GLINT_VALIDATE_OUTPUT" | sed -n '1,12p' | sed 's/^/    /'
        fi
        _fail=$((_fail + 1))
    elif ! lighttpd_require_modules_loaded; then
        _fail=$((_fail + 1))
    fi

    if [ "$_fail" -gt 0 ]; then
        return 1
    fi
    return 0
}

lighttpd_enable_conf_symlink() {
    _available=$1

    lighttpd_ensure_conf_layout || true

    # SUSE/RPM: conf-enabled/*.conf is disabled; install into conf.d and
    # include from modules.conf instead.
    if lighttpd_needs_suse_module_setup; then
        lighttpd_suse_link_conf_to_conf_d "$_available" || return 1
        return 0
    fi

    if ! ws_conf_enable_symlink "$_available" "/etc/lighttpd/conf-enabled"; then
        if [ ! -f "$_available" ]; then
            log_msg "Lighttpd enable failed: missing $_available"
        fi
        return 1
    fi
    return 0
}

lighttpd_verify_conf_symlink() {
    ws_conf_verify_symlink "$1" "/etc/lighttpd/conf-enabled" \
        "/etc/lighttpd/conf-available"
}

lighttpd_effective_config() {
    lighttpd_effective_output
}

lighttpd_validate_cgi_loaded() {
    _out=""

    if ! lighttpd_require_modules_loaded; then
        error "Application routing unavailable: required Lighttpd modules missing."
        return 1
    fi
    if ! lighttpd_validate_config; then
        error "Application routing unavailable: Lighttpd rejected configuration."
        return 1
    fi
    _out=$(lighttpd_effective_config) || return 1
    if ! printf '%s' "$_out" | grep -Fq 'cgi.assign'; then
        error "Lighttpd effective configuration does not include cgi.assign"
        return 1
    fi
    # Require a real cgi.assign .sh mapping (ignore mimetype.assign ".sh"),
    # or Debian/Ubuntu binary-all form "" => "" under /cgi-bin/.
    if ! printf '%s' "$_out" | awk '
        /^[[:space:]]*#/ { next }
        /^[[:space:]]*cgi\.assign([[:space:]]|\+=|=)/ { in_cgi = 1 }
        in_cgi && /"\.sh"[[:space:]]*=>[[:space:]]*"\// { found = 1; exit }
        in_cgi && /"\.sh"[[:space:]]*=>[[:space:]]*""/ { found = 1; exit }
        in_cgi && /'\''\.sh'\''[[:space:]]*=>/ { found = 1; exit }
        in_cgi && /""[[:space:]]*=>[[:space:]]*""/ { found = 1; exit }
        in_cgi && /\)/ { in_cgi = 0 }
        END { exit found ? 0 : 1 }
    '; then
        error "Lighttpd cgi.assign does not map .sh scripts to a CGI handler"
        info "Without \".sh\" => \"/bin/sh\" (or \"\" => \"\"), dashboard scripts are downloaded as static files."
        return 1
    fi
    return 0
}

lighttpd_validate_app_loaded() {
    _out=""

    if ! lighttpd_require_modules_loaded; then
        error "Application routing unavailable: required Lighttpd modules missing."
        return 1
    fi
    if ! lighttpd_validate_config; then
        error "Application routing unavailable: Lighttpd rejected configuration."
        return 1
    fi
    _out=$(lighttpd_effective_config) || return 1
    if ! printf '%s' "$_out" | grep -Fq '/glint/'; then
        error "Lighttpd effective configuration missing /glint/ routing"
        return 1
    fi
    if ! printf '%s' "$_out" | grep -Fq 'dashboard.sh'; then
        error "Lighttpd effective configuration missing dashboard.sh routing"
        return 1
    fi
    if ! printf '%s' "$_out" | grep -Fq '/cgi-bin/glint/'; then
        error "Lighttpd effective configuration missing /cgi-bin/glint/ rewrites"
        return 1
    fi
    if [ "${INSTALL_HTTP_AUTH:-0}" = "1" ]; then
        if ! printf '%s' "$_out" | grep -Fq 'auth.require'; then
            error "Lighttpd effective configuration missing auth.require"
            return 1
        fi
        if ! printf '%s' "$_out" | grep -Fq 'auth.backend'; then
            error "Lighttpd effective configuration missing auth.backend"
            return 1
        fi
        # Auth must cover the post-rewrite CGI path (rewrite drops ^/glint match).
        if ! printf '%s' "$_out" | grep -E '^[[:space:]]*\$HTTP\["url"\][[:space:]]*=~[[:space:]]*"\^/cgi-bin/glint"' >/dev/null 2>&1 \
            && ! printf '%s' "$_out" | grep -Fq '"^/cgi-bin/glint"'; then
            # Fall back: ensure auth.require appears near cgi-bin/glint context
            if ! printf '%s' "$_out" | grep -Fq '/cgi-bin/glint'; then
                error "Lighttpd auth must apply to /cgi-bin/glint (post-rewrite)"
                return 1
            fi
        fi
    fi
    return 0
}

lighttpd_validate_config_syntax() {
    if ! lighttpd_run_tt_test 1; then
        return 1
    fi
    if [ "${INSTALL_HTTP_AUTH:-0}" = "1" ]; then
        if ! lighttpd_resolve_authn_file_warning; then
            return 1
        fi
    fi
    return 0
}

configure_lighttpd() {
    load_install_config
    lighttpd_ensure_conf_layout || warn "Unable to prepare Lighttpd configuration layout"
    detect_lighttpd_cgi_root
    if ! install_lighttpd_cgi_symlink; then
        return 1
    fi
    if ! install_lighttpd_cgi_if_needed; then
        error "Lighttpd CGI infrastructure failed"
        log_msg "Lighttpd CGI infrastructure failed"
        return 1
    fi
    install_webserver_config \
        "$(lighttpd_glint_snippet_path "$LIGHTTPD_CONF_NAME")" \
        "${INSTALLER_DIR}/templates/lighttpd/95-glint-lite.conf.in" \
        glint-app
}


lighttpd_cgi_diagnostics() {
    if [ ! -L "${LIGHTTPD_CGI_SYMLINK:-}" ]; then
        warn "Missing CGI symlink: ${LIGHTTPD_CGI_SYMLINK}"
        info "Remediation: ln -sf ${INSTALL_DIR}/cgi-bin ${LIGHTTPD_CGI_SYMLINK}"
    elif [ ! -e "${LIGHTTPD_CGI_SYMLINK}/dashboard.sh" ]; then
        warn "CGI symlink does not resolve to dashboard.sh"
        info "Remediation: ln -sf ${INSTALL_DIR}/cgi-bin ${LIGHTTPD_CGI_SYMLINK}"
    fi
    if [ -z "${LIGHTTPD_LAYOUT:-}" ]; then
        lighttpd_detect_layout 2>/dev/null || true
    fi
    case "${LIGHTTPD_LAYOUT:-}" in
        modules-conf|conf.d)
            _lcd_enabled="/etc/lighttpd/conf.d/${LIGHTTPD_CONF_NAME}"
            if [ ! -f "$_lcd_enabled" ] && [ ! -L "$_lcd_enabled" ]; then
                warn "Glint routing config is not enabled: ${_lcd_enabled}"
                info "Remediation: re-run install.sh to enable ${LIGHTTPD_CONF_NAME}"
            fi
            ;;
        *)
            if [ ! -L "${LIGHTTPD_CONF_ENABLED:-}" ] \
                && [ ! -f "${LIGHTTPD_CONF_ENABLED:-}" ]; then
                warn "Glint routing config is not enabled: ${LIGHTTPD_CONF_ENABLED}"
                info "Remediation: re-run install.sh to enable ${LIGHTTPD_CONF_NAME}"
            fi
            ;;
    esac
    if type lighttpd_find_cgi_assign_file >/dev/null 2>&1; then
        if ! lighttpd_find_cgi_assign_file; then
            if [ ! -f "${LIGHTTPD_CGI_CONF_ENABLED:-}" ] \
                && [ ! -f "${LIGHTTPD_CGI_CONF_AVAILABLE:-}" ] \
                && [ ! -f "/etc/lighttpd/conf.d/${LIGHTTPD_CGI_CONF_NAME}" ]; then
                warn "No cgi.assign configuration detected for Lighttpd"
                info "Remediation: re-run install.sh to install ${LIGHTTPD_CGI_CONF_NAME}"
            fi
        fi
    fi
    info "Lighttpd layout: ${LIGHTTPD_LAYOUT:-unknown}"
    info "Validate: lighttpd -tt -f ${LIGHTTPD_MAIN_CONF:-/etc/lighttpd/lighttpd.conf}"
    _svc=lighttpd
    if type platform_service_status >/dev/null 2>&1; then
        info "Service status ($(platform_service_status_hint lighttpd)):"
        platform_service_status lighttpd 2>/dev/null | sed 's/^/    /' || true
    fi
    return 0
}

lighttpd_collect_diagnostics() {
    lighttpd_cgi_diagnostics
    return 0
}
