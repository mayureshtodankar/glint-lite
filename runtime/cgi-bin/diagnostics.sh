#!/bin/sh
# Glint Lite diagnostics (troubleshooting)

GLINT_ROOT="@@GLINT_INSTALL_DIR@@"
export GLINT_ROOT

. "${GLINT_ROOT}/lib/common.sh"
. "${GLINT_ROOT}/lib/collectors/system/load.sh"
. "${GLINT_ROOT}/lib/collectors/cpu/load.sh"

diagnostics_main() {
    glint_init
    check_access_allowed

    _start=$(perf_now_ms)
    render_ui_diagnostics_page "$_start"
}

glint_cgi_run "diagnostics" diagnostics_main
