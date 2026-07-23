#!/bin/sh
# Glint Lite storage API

GLINT_ROOT="@@GLINT_INSTALL_DIR@@"
export GLINT_ROOT

. "${GLINT_ROOT}/lib/common.sh"
. "${GLINT_ROOT}/lib/collectors/storage/load.sh"

storage_main() {
    glint_init
    check_access_allowed
    cgi_content_type "application/json"
    printf '%s\n' "$(get_storage_json)"
}

glint_cgi_run "storage api" storage_main
