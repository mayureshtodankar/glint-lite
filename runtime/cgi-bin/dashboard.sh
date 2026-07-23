#!/bin/sh
# Glint Lite dashboard

GLINT_ROOT="@@GLINT_INSTALL_DIR@@"
export GLINT_ROOT

. "${GLINT_ROOT}/lib/common.sh"
. "${GLINT_ROOT}/lib/collectors/load-all.sh"

dashboard_main() {
    glint_init
    check_access_allowed

    GLINT_RENDER_START=$(perf_now_ms)
    collect_health_data

    render_page_begin "Glint Lite — ${GLINT_HOSTNAME:-unknown}" "${REFRESH_INTERVAL:-30}" dashboard
    _t=$(perf_now_ms)
    render_health_banner
    render_system_section
    render_cpu_section
    render_memory_section
    render_storage_section
    render_network_section
    render_services_section
    render_activity_section
    perf_record_section "Render" $(( $(perf_now_ms) - _t ))

    _total_ms=$(( $(perf_now_ms) - GLINT_RENDER_START ))
    perf_save_dashboard "$_total_ms"

    render_page_end "refresh"
}

glint_cgi_run "dashboard" dashboard_main
