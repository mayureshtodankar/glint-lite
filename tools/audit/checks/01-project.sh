#!/bin/sh
# audit-modes: quick,full
# Check 01: Project structure — required files and directories

AUDIT_LIB=$(CDPATH= cd -- "$(dirname "$0")/../lib" && pwd)
# shellcheck source=../lib/common.sh
. "${AUDIT_LIB}/common.sh"

audit_check_begin "Project Structure"

_required_files="
install.sh
uninstall.sh
installer/install.sh
installer/uninstall.sh
installer/lib/core/loader.sh
installer/lib/core/common.sh
installer/lib/system/platform.sh
glintctl
lib/common.sh
lib/platform.sh
cgi-bin/dashboard.sh
cgi-bin/about.sh
cgi-bin/diagnostics.sh
static/app.js
static/style.css
static/logo.svg
runtime/static/logo.svg
runtime/static/assets/logo/logo.svg
runtime/static/assets/logo/logo.png
runtime/static/assets/logo/favicon.ico
runtime/static/assets/logo/favicon.svg
config/glint-lite.conf
README.md
LICENSE
CHANGELOG.md
tests/run_tests.sh
"

_required_dirs="
lib
installer
installer/lib
installer/lib/core
installer/lib/system
installer/lib/workflow
installer/lib/web
installer/lib/web/backends
installer/templates
cgi-bin
cgi-bin/api
static
config
tests
scripts
"

_missing=0
for _file in $_required_files; do
    if [ -f "${AUDIT_ROOT}/${_file}" ]; then
        audit_pass "Found ${_file}"
    else
        audit_fail "Missing required file: ${_file}"
        _missing=$((_missing + 1))
    fi
done

for _dir in $_required_dirs; do
    if [ -d "${AUDIT_ROOT}/${_dir}" ]; then
        audit_pass "Found directory ${_dir}/"
    else
        audit_fail "Missing required directory: ${_dir}/"
        _missing=$((_missing + 1))
    fi
done

if [ "$_missing" -eq 0 ]; then
    audit_pass "All required project paths are present"
fi

audit_check_end
