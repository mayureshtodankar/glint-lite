#!/bin/sh
# Glint Lite health API

GLINT_ROOT="@@GLINT_INSTALL_DIR@@"
export GLINT_ROOT

. "${GLINT_ROOT}/lib/common.sh"
. "${GLINT_ROOT}/lib/collectors/load-all.sh"

health_main() {
    glint_init
    check_access_allowed
    collect_health_data
    cgi_content_type "application/json"
    printf '%s\n' "$(get_health_json)"
}

glint_cgi_run "health api" health_main
