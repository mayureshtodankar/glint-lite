render_theme_init_script() {
    printf '<script>(function(){try{var t=localStorage.getItem("glint-theme");if(t==="dark"||t==="light")document.documentElement.setAttribute("data-theme",t);else document.documentElement.removeAttribute("data-theme");}catch(e){}})();</script>\n'
}

_glint_static_url() {
    printf '%s' "${STATIC_URL:-/glint/static}"
}

_glint_logo_url() {
    printf '%s/assets/logo' "$(_glint_static_url)"
}

render_brand_links() {
    _logo=$(_glint_logo_url)
    printf '<link rel="icon" href="%s/favicon.ico" sizes="any">\n' "$_logo"
    printf '<link rel="icon" href="%s/favicon.svg" type="image/svg+xml">\n' "$_logo"
    printf '<link rel="icon" href="%s/favicon-32.png" type="image/png" sizes="32x32">\n' "$_logo"
    printf '<link rel="icon" href="%s/favicon-16.png" type="image/png" sizes="16x16">\n' "$_logo"
    printf '<link rel="apple-touch-icon" href="%s/apple-touch-icon.png">\n' "$_logo"
    printf '<link rel="manifest" href="%s/site.webmanifest">\n' "$_logo"
    printf '<meta name="application-name" content="Glint Lite">\n'
    printf '<meta name="theme-color" content="#0D1117">\n'
    printf '<meta name="color-scheme" content="dark light">\n'
}

render_page_head() {
    _title=$1
    _refresh=${2:-0}
    if [ "${GLINT_NO_CACHE:-0}" -eq 1 ]; then
        printf 'Cache-Control: no-store, no-cache, must-revalidate\r\n'
        printf 'Pragma: no-cache\r\n'
    fi
    cgi_content_type "text/html; charset=utf-8"
    printf '<!DOCTYPE html>\n<html lang="en">\n<head>\n'
    printf '<meta charset="utf-8">\n'
    printf '<meta name="viewport" content="width=device-width, initial-scale=1">\n'
    if [ "$_refresh" -gt 0 ] 2>/dev/null; then
        printf '<meta http-equiv="refresh" content="%s">\n' "$_refresh"
    fi
    printf '<title>%s</title>\n' "$(html_escape "$_title")"
    render_brand_links
    render_theme_init_script
    printf '<link rel="stylesheet" href="%s/style.css">\n' "$(_glint_static_url)"
    printf '</head>\n<body>\n'
}

_render_nav_link() {
    _id=$1
    _href=$2
    _label=$3
    _active=$4
    if [ "$_id" = "$_active" ]; then
        printf '<a class="site-nav-link site-nav-active" href="%s" aria-current="page">%s</a>\n' \
            "$_href" "$(html_escape "$_label")"
        return
    fi
    printf '<a class="site-nav-link" href="%s">%s</a>\n' \
        "$_href" "$(html_escape "$_label")"
}

render_site_header() {
    _active=${1:-dashboard}
    printf '<header class="site-header">\n'
    printf '<div class="site-header-inner">\n'
    printf '<a class="site-brand" href="./">\n'
    printf '<img class="site-logo" src="%s/logo.png" alt="" width="28" height="28">\n' \
        "$(_glint_logo_url)"
    printf '<span class="site-title">Glint Lite</span></a>\n'
    printf '<nav class="site-nav" id="site-nav" aria-label="Main">\n'
    _render_nav_link "dashboard" "./" "Dashboard" "$_active"
    _render_nav_link "diagnostics" "diagnostics" "Diagnostics" "$_active"
    _render_nav_link "about" "about" "About" "$_active"
    printf '</nav>\n'
    printf '<div class="header-actions">\n'
    printf '<div class="theme-segment" role="group" aria-label="Color theme">\n'
    printf '<button type="button" class="theme-segment-btn" data-theme-value="light" aria-pressed="false">Light</button>\n'
    printf '<button type="button" class="theme-segment-btn" data-theme-value="auto" aria-pressed="true">Auto</button>\n'
    printf '<button type="button" class="theme-segment-btn" data-theme-value="dark" aria-pressed="false">Dark</button>\n'
    printf '</div>\n'
    printf '<button type="button" id="nav-toggle" class="nav-toggle" aria-label="Open menu" aria-expanded="false" aria-controls="site-nav">☰</button>\n'
    printf '</div>\n'
    printf '</div>\n</header>\n'
}

render_site_footer() {
    _mode=${1:-static}
    _render_epoch=$(date +%s 2>/dev/null || printf '0')
    printf '<footer class="site-footer">\n'
    if [ "$_mode" = "refresh" ]; then
        printf '<p class="footer-refresh" data-footer-mode="refresh" data-rendered-at="%s" data-interval="%s">Auto Refresh: %s seconds</p>\n' \
            "$_render_epoch" "${REFRESH_INTERVAL:-30}" "${REFRESH_INTERVAL:-30}"
        printf '<p class="footer-updated" data-footer-updated="%s">Updated just now</p>\n' "$_render_epoch"
    else
        printf '<p class="footer-refresh" data-footer-mode="static" data-rendered-at="%s">Generated just now</p>\n' \
            "$_render_epoch"
    fi
    printf '<p class="footer-links"><a href="./">Dashboard</a> • <a href="diagnostics">Diagnostics</a> • <a href="about">About</a></p>\n'
    printf '<script src="%s/app.js?v=%s" defer></script>\n' \
        "$(_glint_static_url)" "${GLINT_VERSION:-1}"
    printf '</footer>\n'
}

render_page_begin() {
    _title=$1
    _refresh=${2:-0}
    _active=${3:-dashboard}
    _main_class=$4
    render_page_head "$_title" "$_refresh"
    render_site_header "$_active"
    if [ -n "$_main_class" ]; then
        printf '<main class="dashboard %s">\n' "$_main_class"
    else
        printf '<main class="dashboard">\n'
    fi
}

render_page_end() {
    _mode=${1:-static}
    printf '</main>\n'
    render_site_footer "$_mode"
    printf '</body>\n</html>\n'
}

_ui_panel_open() {
    _id=$1
    _icon=$2
    _title=$3
    _extra=${4:-}
    if [ -n "$_id" ]; then
        printf '<section class="panel%s" id="%s">\n' \
            "${_extra:+ $_extra}" "$_id"
    else
        printf '<section class="panel%s">\n' "${_extra:+ $_extra}"
    fi
    printf '<h2><span class="panel-icon" aria-hidden="true">%s</span> %s</h2>\n' \
        "$_icon" "$(html_escape "$_title")"
}

_ui_panel_close() {
    printf '</section>\n'
}

_ui_metrics_open() {
    printf '<dl class="metrics metrics-compact">\n'
}

_ui_metrics_close() {
    printf '</dl>\n'
}

_ui_metric() {
    printf '<dt>%s</dt><dd>%s</dd>\n' "$(html_escape "$1")" "$(html_escape "$2")"
}

_ui_metric_link() {
    _ml_label=$1
    _ml_url=$2
    _ml_text=${3:-$2}
    printf '<dt>%s</dt><dd><a class="metric-link external" href="%s" rel="noopener noreferrer">%s</a></dd>\n' \
        "$(html_escape "$_ml_label")" \
        "$(html_escape "$_ml_url")" \
        "$(html_escape "$_ml_text")"
}

_ui_metric_sub() {
    printf '<dt>%s</dt><dd>%s<span class="metric-sub">%s</span></dd>\n' \
        "$(html_escape "$1")" "$(html_escape "$2")" "$(html_escape "$3")"
}

_about_web_server_label() {
    _aws=$(detect_web_server 2>/dev/null || printf 'unknown')
    case "$_aws" in
        lighttpd) printf 'Lighttpd' ;;
        nginx) printf 'Nginx' ;;
        apache) printf 'Apache' ;;
        unknown|'')
            if [ -n "${SERVER_SOFTWARE:-}" ]; then
                printf '%s' "$SERVER_SOFTWARE"
            else
                printf 'Unknown'
            fi
            ;;
        *) printf '%s' "$_aws" ;;
    esac
}

_about_shell_runtime() {
    # Glint always runs under a POSIX sh interpreter — never the CGI
    # account login shell (e.g. nologin) or an interactive user shell.
    _as_path="/bin/sh"
    if [ -r "/proc/$$/exe" ]; then
        _as_exe=$(readlink "/proc/$$/exe" 2>/dev/null || true)
        case "$_as_exe" in
            ''|*nologin*|*false*|*true*)
                ;;
            */bash|*/dash|*/ash|*/busybox|*/sh)
                _as_path="/bin/sh"
                ;;
            /*)
                # Prefer canonical POSIX path when the interpreter is a sh-compatible binary.
                if [ -x /bin/sh ]; then
                    _as_path="/bin/sh"
                else
                    _as_path="$_as_exe"
                fi
                ;;
        esac
    fi
    [ -x /bin/sh ] && _as_path="/bin/sh"
    printf 'POSIX Shell (%s)' "$_as_path"
}

_format_cache_age() {
    _fca_secs=$(cache_age "$1" 2>/dev/null || printf '-1')
    if ! [ "$_fca_secs" -ge 0 ] 2>/dev/null; then
        printf 'n/a'
        return
    fi
    if [ "$_fca_secs" -lt 60 ]; then
        printf '%ss' "$_fca_secs"
        return
    fi
    if [ "$_fca_secs" -lt 3600 ]; then
        _fca_m=$((_fca_secs / 60))
        _fca_s=$((_fca_secs % 60))
        if [ "$_fca_s" -eq 0 ]; then
            printf '%sm' "$_fca_m"
        else
            printf '%sm %ss' "$_fca_m" "$_fca_s"
        fi
        return
    fi
    _fca_h=$((_fca_secs / 3600))
    _fca_m=$(((_fca_secs % 3600) / 60))
    if [ "$_fca_m" -eq 0 ]; then
        printf '%sh' "$_fca_h"
    else
        printf '%sh %sm' "$_fca_h" "$_fca_m"
    fi
}

_about_url_label() {
    printf '%s' "$1" | sed 's|^[Hh][Tt][Tt][Pp][Ss]*://||'
}

_ui_about_named_list() {
    _al_title=$1
    shift
    printf '<div class="info-list-block">\n'
    printf '<p class="info-list-title">%s</p>\n' "$(html_escape "$_al_title")"
    printf '<ul class="info-list">\n'
    for _al_item in "$@"; do
        printf '<li>%s</li>\n' "$(html_escape "$_al_item")"
    done
    printf '</ul>\n</div>\n'
}

_ui_badge() {
    printf '<li class="badge">%s</li>\n' "$(html_escape "$1")"
}

_ui_meta_item() {
    printf '<div class="meta-item">\n'
    printf '<dt>%s</dt>\n' "$(html_escape "$1")"
    printf '<dd>%s</dd>\n' "$(html_escape "$2")"
    printf '</div>\n'
}

_format_flag() {
    case "$1" in
        1|yes|true|enabled|on|Enabled) printf 'Enabled' ;;
        0|no|false|disabled|off|Disabled) printf 'Disabled' ;;
        *) printf '%s' "$1" ;;
    esac
}

_path_status() {
    _path=$1
    _mode=$2
    if [ ! -e "$_path" ]; then
        printf 'Missing'
        return
    fi
    case "$_mode" in
        read) [ -r "$_path" ] && printf 'Readable' || printf 'Denied' ;;
        write) [ -w "$_path" ] && printf 'Writable' || printf 'Denied' ;;
        exec) [ -x "$_path" ] && printf 'Executable' || printf 'Denied' ;;
        *) printf 'Unknown' ;;
    esac
}

_ui_count_cache() {
    if [ ! -d "${GLINT_CACHE}" ]; then
        printf '0'
        return
    fi
    _count=$(find "${GLINT_CACHE}" -maxdepth 1 -type f 2>/dev/null | wc -l)
    _count=$(printf '%s' "$_count" | tr -d ' ')
    printf '%s' "${_count:-0}"
}

_ui_metric_cached() {
    printf '<dt>%s</dt><dd><span class="metric-cached"><span class="metric-value">%s</span><span class="metric-tag">cached</span></span></dd>\n' \
        "$(html_escape "$1")" "$(html_escape "$2")"
}

_ui_metric_live() {
    printf '<dt>%s</dt><dd><span class="metric-live"><span class="metric-value">%s</span><span class="metric-tag">current</span></span></dd>\n' \
        "$(html_escape "$1")" "$(html_escape "$2")"
}

_ui_metric_muted() {
    printf '<dt>%s</dt><dd class="metric-muted">%s</dd>\n' \
        "$(html_escape "$1")" "$(html_escape "$2")"
}

render_ui_about_page() {
    _os=$(get_os_pretty_name)
    _kern=$(get_kernel_version)
    _arch=$(format_architecture "$(get_architecture)")
    _ver=${GLINT_VERSION:-unknown}
    _shell=$(_about_shell_runtime)
    _ws=$(_about_web_server_label)
    _website="${ABOUT_DOCS_URL:-https://mayureshtodankar.com/glint}"
    _repo="${ABOUT_GITHUB_URL:-https://github.com/mayureshtodankar/glint-lite}"
    _website_label=$(_about_url_label "$_website")
    _repo_label=$(_about_url_label "$_repo")
    _docs_label=$(_about_url_label "$_website")
    _issues_url="${_repo}/issues"
    _issues_label=$(_about_url_label "$_issues_url")
    _generated=$(date '+%Y-%m-%d %H:%M:%S %Z' 2>/dev/null || date 2>/dev/null || printf 'Unknown')
    _build=${COLLECTOR_VERSION:-POSIX shell}
    _license_href=""
    if [ -f "${GLINT_ROOT}/LICENSE" ] || [ -f "${GLINT_ROOT}/../LICENSE" ]; then
        _license_href="${_repo}/blob/main/LICENSE"
    fi

    render_page_begin "About — Glint Lite" 0 about "dashboard-wide"

    printf '<section class="panel wide-card hero-card" id="about-hero">\n'
    printf '<div class="split-card hero-card-inner">\n'
    printf '<div class="hero-card-copy">\n'
    printf '<img class="hero-logo" src="%s/logo.png" alt="" width="82" height="82">\n' \
        "$(_glint_logo_url)"
    printf '<h1 class="hero-title">Glint Lite</h1>\n'
    printf '<p class="hero-subtitle">Ultra-lightweight Linux monitoring dashboard</p>\n'
    printf '<p class="hero-lede">Built entirely in POSIX shell.</p>\n'
    printf '<ul class="badge-list" aria-label="Product highlights">\n'
    _ui_badge "POSIX Shell"
    _ui_badge "Zero Dependencies"
    _ui_badge "Cross Platform"
    _ui_badge "Ultra Lightweight"
    _ui_badge "SELinux Aware"
    _ui_badge "CGI Based"
    printf '</ul>\n'
    printf '</div>\n'
    printf '<dl class="meta-grid" aria-label="Project details">\n'
    _ui_meta_item "Version" "$_ver"
    _ui_meta_item "Maintainer" "Mayuresh Todankar"
    _ui_meta_item "License" "GNU AGPL v3"
    _ui_meta_item "Copyright" "© 2026 Mayuresh Todankar"
    printf '</dl>\n'
    printf '</div>\n'
    printf '</section>\n'

    printf '<div class="info-grid">\n'
    _ui_panel_open "about-runtime" "▣" "Runtime" "wide-card"
    _ui_metrics_open
    _ui_metric "Operating System" "$_os"
    _ui_metric "Kernel" "$_kern"
    _ui_metric "Architecture" "$_arch"
    _ui_metric "Web Server" "$_ws"
    _ui_metric "Framework" "$(runtime_security_field name)"
    _ui_metric "Status" "$(runtime_security_field status)"
    _ui_metric "Shell Runtime" "$_shell"
    _ui_metrics_close
    _ui_panel_close

    _ui_panel_open "about-platform" "⬡" "Platform" "wide-card"
    printf '<div class="info-grid info-grid-3">\n'
    _ui_about_named_list "Linux Families" \
        "Debian" "Red Hat" "SUSE" "Arch" "Alpine"
    _ui_about_named_list "Best Effort" \
        "Gentoo" "Void" "NixOS"
    _ui_about_named_list "Architectures" \
        "x86" "x86_64" "ARMv7" "ARM64" "RISC-V"
    printf '</div>\n'
    _ui_panel_close
    printf '</div>\n'

    printf '<div class="info-grid">\n'
    _ui_panel_open "about-resources" "◎" "Resources" "wide-card"
    _ui_metrics_open
    _ui_metric_link "Website" "$_website" "$_website_label"
    _ui_metric_link "Repository" "$_repo" "$_repo_label"
    _ui_metrics_close
    _ui_panel_close

    _ui_panel_open "about-support" "◇" "Support" "wide-card"
    _ui_metrics_open
    _ui_metric_link "Documentation" "$_website" "$_docs_label"
    _ui_metric_link "Issue Tracker" "$_issues_url" "$_issues_label"
    _ui_metric "Release Version" "$_ver"
    _ui_metric "Build" "$_build"
    _ui_metric_muted "Generated" "$_generated"
    _ui_metrics_close
    _ui_panel_close
    printf '</div>\n'

    _ui_panel_open "about-license" "⚖" "License" "wide-card"
    printf '<div class="split-card action-panel">\n'
    printf '<div class="action-panel-copy">\n'
    printf '<p class="license-title">GNU Affero General Public License v3</p>\n'
    printf '<p class="license-meta">Copyright © 2026<br>Mayuresh Todankar</p>\n'
    printf '</div>\n'
    printf '<div class="action-panel-note">\n'
    printf '<p>This software is licensed under the GNU Affero General Public License version 3.</p>\n'
    printf '</div>\n'
    printf '<div class="action-panel-cta">\n'
    if [ -n "$_license_href" ]; then
        printf '<a class="btn btn-primary" href="%s" rel="noopener noreferrer">View LICENSE</a>\n' \
            "$(html_escape "$_license_href")"
    else
        printf '<span class="btn btn-disabled" aria-disabled="true">LICENSE unavailable</span>\n'
    fi
    printf '</div>\n'
    printf '</div>\n'
    _ui_panel_close

    render_page_end "static"
}

render_ui_diagnostics_page() {
    _start=${1:-0}
    _end=$(perf_now_ms)
    _elapsed=0
    if [ "$_start" -gt 0 ] 2>/dev/null && [ "$_end" -ge "$_start" ] 2>/dev/null; then
        _elapsed=$((_end - _start))
    fi

    _host=$(get_hostname)
    _os=$(get_os_pretty_name)
    _kern=$(get_kernel_version)
    _arch=$(format_architecture "$(get_architecture)")
    _shell=$(_about_shell_runtime)
    _ws=$(_about_web_server_label)
    _init=$(detect_init_system)
    _ws_detect=$(_about_web_server_label)
    _config_st=$(_path_status "${GLINT_CONFIG}" read)
    _data_st=$(_path_status "${GLINT_DATA}" write)
    _cache_st=$(_path_status "${GLINT_CACHE}" write)
    _dash_st=$(_path_status "${GLINT_ROOT}/cgi-bin/dashboard.sh" exec)
    _cache_count=$(_ui_count_cache)

    _crit_count=0
    _warn_count=0
    _warn_list=""
    _first_issue=""
    _summary_detail="System operating normally"

    _add_warn() {
        _warn_count=$((_warn_count + 1))
        if [ -z "$_first_issue" ]; then
            _first_issue="$1"
        fi
        _warn_list="${_warn_list}<li>$(html_escape "$1")</li>
"
    }

    _add_crit() {
        _crit_count=$((_crit_count + 1))
        if [ -z "$_first_issue" ]; then
            _first_issue="$1"
        fi
        _warn_list="${_warn_list}<li>$(html_escape "$1")</li>
"
    }

    if [ "$_cache_st" != "Writable" ]; then
        _add_crit "Dashboard cache unavailable"
    fi
    if [ "$_dash_st" != "Executable" ]; then
        _add_crit "Dashboard CGI not executable"
    fi
    if [ "$_config_st" = "Missing" ] || [ "$_config_st" = "Denied" ]; then
        _add_crit "Configuration unavailable"
    fi
    if [ "${HTTP_AUTH:-0}" != "1" ]; then
        _add_warn "Authentication disabled"
    fi

    _summary_class="health-ok"
    _summary_title="Healthy"
    if [ "$_crit_count" -gt 0 ] 2>/dev/null; then
        _summary_class="health-critical"
        _summary_title="Critical"
        if [ -n "$_first_issue" ]; then
            _summary_detail="$_first_issue"
        else
            _summary_detail="Immediate attention required"
        fi
    elif [ "$_warn_count" -gt 0 ] 2>/dev/null; then
        _summary_class="health-warning"
        _summary_title="Warning"
        if [ -n "$_first_issue" ]; then
            _summary_detail="$_first_issue"
        else
            _summary_detail="Review warnings below"
        fi
    fi

    render_page_begin "Diagnostics — Glint Lite" 0 diagnostics "dashboard-diagnostics"

    printf '<section class="health %s page-summary" id="diag-summary">\n' "$_summary_class"
    printf '<p class="health-label">Diagnostics</p>\n'
    printf '<h1 class="health-title">%s</h1>\n' "$(html_escape "$_summary_title")"
    printf '<p class="health-subtitle">%s</p>\n' "$(html_escape "$_summary_detail")"
    if [ "$_warn_count" -gt 0 ] 2>/dev/null || [ "$_crit_count" -gt 0 ] 2>/dev/null; then
        printf '<ul class="summary-warnings">\n%s</ul>\n' "$_warn_list"
    fi
    printf '</section>\n'

    _ui_panel_open "diag-overview" "◉" "Overview"
    _ui_metrics_open
    _ui_metric "Hostname" "$_host"
    _ui_metric "Version" "${GLINT_VERSION:-unknown}"
    _ui_metric_sub "Operating System" "$_os" "Kernel $_kern • $_arch"
    _ui_metric "Web Server" "$_ws"
    _ui_metric "Framework" "$(runtime_security_field name)"
    _ui_metric "Status" "$(runtime_security_field status)"
    _ui_metric "Install Path" "${GLINT_ROOT}"
    _ui_metrics_close
    _ui_panel_close

    _ui_panel_open "diag-performance" "▦" "Performance"
    _ui_metrics_open
    if _perf=$(perf_load_dashboard 2>/dev/null); then
        _dash_total=$(printf '%s\n' "$_perf" | awk -F'|' '$1 == "total" { print $2; exit }')
        _dash_cmds=$(printf '%s\n' "$_perf" | awk -F'|' '$1 == "cmds" { print $2; exit }')
        _dash_hits=$(printf '%s\n' "$_perf" | awk -F'|' '$1 == "hits" { print $2; exit }')
        _dash_misses=$(printf '%s\n' "$_perf" | awk -F'|' '$1 == "misses" { print $2; exit }')
        _dash_rss=$(printf '%s\n' "$_perf" | awk -F'|' '$1 == "rss" { print $2; exit }')
        _dash_sum=$(( ${_dash_hits:-0} + ${_dash_misses:-0} ))
        _dash_ratio=0
        if [ "$_dash_sum" -gt 0 ] 2>/dev/null; then
            _dash_ratio=$(( ${_dash_hits:-0} * 100 / _dash_sum ))
        fi
        _ui_metric_cached "Last Dashboard Render" "${_dash_total:-?} ms"
        _ui_metric_cached "Memory Usage (last dashboard)" "${_dash_rss:-0} KB"
        _ui_metric_cached "Cache Hit Ratio (last dashboard)" "${_dash_ratio}%"
        _ui_metric_cached "Commands Executed (last dashboard)" "${_dash_cmds:-0}"
    else
        _ui_metric_cached "Last Dashboard Render" "Unavailable"
    fi
    _ui_metric_live "This Page Render" "${_elapsed}ms"
    _ui_metrics_close
    _ui_panel_close

    _ui_panel_open "diag-config" "⚙" "Configuration"
    _ui_metrics_open
    _ui_metric "Refresh Interval" "${REFRESH_INTERVAL:-30}s"
    _ui_metric "Cache TTL" "${CACHE_TTL:-5}s"
    _ui_metric "Authentication" "$(_format_flag "${HTTP_AUTH:-0}")"
    _ui_metric "LAN Only" "$(_format_flag "${LAN_ONLY:-0}")"
    _ui_metric "Auto Detect Services" "$(_format_flag "${AUTO_DETECT_SERVICES:-1}")"
    _ui_metrics_close
    _ui_panel_close

    _ui_panel_open "diag-cache" "▣" "Cache"
    _ui_metrics_open
    _ui_metric "CPU" "$(_format_cache_age cpu_info)"
    _ui_metric "Memory" "$(_format_cache_age memory_info)"
    _ui_metric "Storage" "$(_format_cache_age storage_fs)"
    _ui_metric "Network" "$(_format_cache_age network_blob)"
    _ui_metric "Services" "$(_format_cache_age systemd_show)"
    _ui_metric "Entries" "$_cache_count"
    _ui_metrics_close
    _ui_panel_close

    _ui_panel_open "diag-runtime" "⏱" "Runtime"
    _ui_metrics_open
    if _perf=$(perf_load_dashboard 2>/dev/null); then
        printf '%s\n' "$_perf" | awk -F'|' '
            $1 == "CPU" || $1 == "Memory" || $1 == "Storage" || $1 == "Network" || \
            $1 == "Services" || $1 == "Health" || $1 == "Render" || $1 == "Rendering" {
                label = $1
                if (label == "Rendering" || label == "Render") label = "HTML Generation"
                print label "|" $2
            }
        ' | sort -u | while IFS='|' read -r _sec _ms; do
            _ui_metric_cached "$_sec" "${_ms}ms"
        done
        _dash_total=$(printf '%s\n' "$_perf" | awk -F'|' '$1 == "total" { print $2; exit }')
        _ui_metric_cached "Dashboard Total" "${_dash_total:-?}ms"
    fi
    _ui_metric_live "Diagnostics Render" "${_elapsed}ms"
    _ui_metrics_close
    _ui_panel_close

    _ui_panel_open "diag-environment" "⬡" "Environment"
    _ui_metrics_open
    _ui_metric "Shell Runtime" "$_shell"
    _ui_metric "Init System" "$_init"
    _ui_metric "Web Server" "$_ws_detect"
    _ui_metric "Configuration" "${GLINT_CONFIG} ($_config_st)"
    _ui_metric "Cache Directory" "${GLINT_CACHE} ($_cache_st)"
    _ui_metric "Data Directory" "${GLINT_DATA} ($_data_st)"
    _ui_metrics_close
    _ui_panel_close

    _ui_panel_open "diag-security" "◆" "Security"
    _ui_metrics_open
    _ui_metric "Framework" "$(runtime_security_field name)"
    case "$(runtime_security_field name)" in
        SELinux)
            _ui_metric "Mode" "$(runtime_security_field mode)"
            _ui_metric "Policy" "$(runtime_security_field policy)"
            _ui_metric "Filesystem Contexts" "$(runtime_security_field context)"
            ;;
        AppArmor)
            _ui_metric "Status" "$(runtime_security_field status)"
            _ui_metric "Profiles" "$(runtime_security_field policy)"
            ;;
        *)
            _ui_metric "Status" "$(runtime_security_field status)"
            ;;
    esac
    _ui_metric "Runtime" "$(runtime_security_field runtime)"
    _ui_metric "Backend" "$(runtime_security_field backend)"
    _sec_reason=$(runtime_security_field reason)
    if [ -n "$_sec_reason" ]; then
        _ui_metric "Reason" "$_sec_reason"
    fi
    _sec_rec=$(runtime_security_field recommendation)
    if [ -n "$_sec_rec" ]; then
        _ui_metric "Recommendation" "$_sec_rec"
    fi
    _ui_metric "Authentication" "$(_format_flag "${HTTP_AUTH:-0}")"
    _ui_metric "LAN Only" "$(_format_flag "${LAN_ONLY:-0}")"
    _ui_metric "Configuration" "$_config_st"
    _ui_metrics_close
    _ui_panel_close

    # Advanced Diagnostics — only when collector debug helpers are available.
    _adv_ok=0
    if type get_cpu_debug_info >/dev/null 2>&1 \
        || type get_process_rss_kb >/dev/null 2>&1; then
        _adv_ok=1
    fi
    if [ "$_adv_ok" -eq 1 ]; then
        printf '<details class="panel activity-panel wide-card" id="diag-advanced">\n'
        printf '<summary class="activity-summary">'
        printf '<span class="panel-icon" aria-hidden="true">☰</span> Advanced Diagnostics'
        printf '</summary>\n'
        _ui_metrics_open
        if type collect_cpu >/dev/null 2>&1; then
            collect_cpu 2>/dev/null || true
        fi
        if type get_cpu_debug_info >/dev/null 2>&1; then
            IFS='|' read -r _cpu_prev _cpu_curr _cpu_delta _cpu_usage <<EOF
$(get_cpu_debug_info 2>/dev/null)
EOF
            _ui_metric "CPU Previous Sample" "${_cpu_prev:-none}"
            _ui_metric "CPU Current Sample" "${_cpu_curr:-none}"
            _ui_metric "CPU Delta" "${_cpu_delta:-0 0}"
            _ui_metric "CPU Calculated Usage" "${_cpu_usage:-0}%"
        fi
        if type get_process_rss_kb >/dev/null 2>&1; then
            _rss_now=$(get_process_rss_kb)
            _ui_metric "Diagnostics RSS" "${_rss_now:-0} KB"
        fi
        _ui_metric "Diagnostics Commands" "${GLINT_CMD_COUNT:-0}"
        _ui_metric "Cache Hits (page)" "${GLINT_CACHE_HITS:-0}"
        _ui_metric "Cache Misses (page)" "${GLINT_CACHE_MISSES:-0}"
        _ui_metrics_close
        printf '</details>\n'
    fi

    render_page_end "static"
}
