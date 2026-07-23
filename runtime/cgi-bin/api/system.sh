#!/bin/sh
# Glint Lite system API

GLINT_ROOT="@@GLINT_INSTALL_DIR@@"
export GLINT_ROOT

. "${GLINT_ROOT}/lib/common.sh"
. "${GLINT_ROOT}/lib/collectors/system/load.sh"
. "${GLINT_ROOT}/lib/collectors/cpu/load.sh"
. "${GLINT_ROOT}/lib/collectors/memory/load.sh"

system_main() {
    glint_init
    check_access_allowed
    cgi_content_type "application/json"
    printf '%s\n' "$(get_system_json)"
}

glint_cgi_run "system api" system_main
