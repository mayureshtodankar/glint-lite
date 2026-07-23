#!/bin/sh
# Glint Lite about page

GLINT_ROOT="@@GLINT_INSTALL_DIR@@"
export GLINT_ROOT

. "${GLINT_ROOT}/lib/common.sh"
. "${GLINT_ROOT}/lib/collectors/system/load.sh"

about_main() {
    glint_init
    check_access_allowed

    render_ui_about_page
}

glint_cgi_run "about" about_main
