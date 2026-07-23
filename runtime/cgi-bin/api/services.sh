#!/bin/sh
# Glint Lite services API — same runtime pipeline as glintctl and dashboard.

GLINT_ROOT="@@GLINT_INSTALL_DIR@@"
export GLINT_ROOT

. "${GLINT_ROOT}/lib/common.sh"
. "${GLINT_ROOT}/lib/collectors/services/load.sh"

_cgi_trace_services_state "ENTRY"

glint_init
_cgi_trace_services_state "after glint_init"

check_access_allowed
_cgi_trace_services_state "after check_access_allowed"

collect_services 0 read
_cgi_trace_services_state "after collect_services"

_services_emit_json() {
    _cgi_trace_services_state "before get_services_json"
    cgi_content_type "application/json"
    get_services_json
    printf '\n'
    _cgi_trace_services_state "after get_services_json"
}

glint_cgi_run "services api" _services_emit_json
