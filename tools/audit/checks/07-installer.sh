#!/bin/sh
# audit-modes: full
# Check 07: Installer — static validation of installer subsystem

AUDIT_LIB=$(CDPATH= cd -- "$(dirname "$0")/../lib" && pwd)
# shellcheck source=../lib/common.sh
. "${AUDIT_LIB}/common.sh"

audit_check_begin "Installer"

_install="${AUDIT_ROOT}/installer/install.sh"
_uninstall="${AUDIT_ROOT}/installer/uninstall.sh"
_wrap_install="${AUDIT_ROOT}/install.sh"
_wrap_uninstall="${AUDIT_ROOT}/uninstall.sh"
_ilib="${AUDIT_ROOT}/installer/lib"
_platform="${AUDIT_ROOT}/lib/platform.sh"

if [ ! -f "$_install" ]; then
    audit_fail "installer/install.sh not found"
    audit_check_end
    exit 0
fi

if [ -f "$_wrap_install" ]; then
    audit_pass "Root install.sh compatibility wrapper present"
else
    audit_warn "Root install.sh wrapper missing"
fi

if [ -f "$_wrap_uninstall" ]; then
    audit_pass "Root uninstall.sh compatibility wrapper present"
else
    audit_warn "Root uninstall.sh wrapper missing"
fi

if [ -f "$_platform" ]; then
    audit_pass "Runtime platform library present: lib/platform.sh"
    if sh -n "$_platform" 2>/dev/null; then
        audit_pass "lib/platform.sh syntax valid"
    else
        audit_fail "lib/platform.sh syntax error"
    fi
else
    audit_fail "lib/platform.sh missing (runtime/installer shared platform API)"
fi

# glintctl must not source installer/
if [ -f "${AUDIT_ROOT}/glintctl" ]; then
    if grep -E '\. +.*installer/' "${AUDIT_ROOT}/glintctl" >/dev/null 2>&1; then
        audit_fail "glintctl sources installer/ (runtime must not depend on installer)"
    else
        audit_pass "glintctl does not source installer libraries"
    fi
    if grep -E '\. +.*extras/' "${AUDIT_ROOT}/glintctl" >/dev/null 2>&1; then
        audit_fail "glintctl sources extras/ (runtime must not depend on extras)"
    else
        audit_pass "glintctl does not source extras/"
    fi
    if grep -q 'lib/common.sh' "${AUDIT_ROOT}/glintctl" 2>/dev/null; then
        audit_pass "glintctl bootstraps via lib/common.sh"
    else
        audit_warn "glintctl may not bootstrap via lib/common.sh"
    fi
fi

_syntax_ok=1
for _script in "$_install" "$_uninstall" "$_wrap_install" "$_wrap_uninstall"; do
    [ -f "$_script" ] || continue
    if sh -n "$_script" 2>/dev/null; then
        audit_pass "Syntax valid: ${_script#${AUDIT_ROOT}/}"
    else
        audit_fail "Syntax error: ${_script#${AUDIT_ROOT}/}"
        _syntax_ok=0
    fi
done

# Recursively validate installer libraries
if [ -d "$_ilib" ]; then
    find "$_ilib" -name '*.sh' 2>/dev/null | while IFS= read -r _lib; do
        [ -f "$_lib" ] || continue
        if sh -n "$_lib" 2>/dev/null; then
            audit_pass "Syntax valid: ${_lib#${AUDIT_ROOT}/}"
        else
            audit_fail "Syntax error: ${_lib#${AUDIT_ROOT}/}"
        fi
    done
else
    audit_fail "installer/lib/ not found"
fi

# Expected layout groups
for _dir in core system workflow web web/backends; do
    if [ -d "${_ilib}/${_dir}" ]; then
        audit_pass "Installer group present: installer/lib/${_dir}/"
    else
        audit_warn "Missing installer group: installer/lib/${_dir}/"
    fi
done

_install_ver=$(grep '^GLINT_VERSION=' "$_install" 2>/dev/null | head -n 1 | sed 's/^GLINT_VERSION=//;s/"//g;s/'"'"'//g')
if [ -n "$_install_ver" ]; then
    audit_pass "installer/install.sh declares version ${_install_ver}"
else
    audit_warn "installer/install.sh missing GLINT_VERSION"
fi

# Discover core functions across the installer subsystem (no marker stubs).
_install_funcs="install_files install_dependencies configure_selected_server backend_configure backend_reload detect_os detect_package_manager"
for _fn in $_install_funcs; do
    _found=0
    if find "$_ilib" -name '*.sh' -exec grep -l "^${_fn}()" {} \; 2>/dev/null | head -1 | grep -q .; then
        _found=1
    elif grep -q "^${_fn}()" "$_install" 2>/dev/null; then
        _found=1
    elif [ -f "$_platform" ] && grep -q "^${_fn}()\|^platform_${_fn}()\|^platform_detect_" "$_platform" 2>/dev/null; then
        _found=1
    fi
    if [ "$_found" -eq 1 ]; then
        audit_pass "Installer defines ${_fn}()"
    else
        audit_warn "Installer may be missing ${_fn}()"
    fi
done

# Runtime lib must not contain installer libraries.
_runtime_install_leak=0
for _leak in "${AUDIT_ROOT}"/lib/install-*.sh; do
    [ -f "$_leak" ] || continue
    audit_fail "Installer library still in runtime lib/: ${_leak#${AUDIT_ROOT}/}"
    _runtime_install_leak=1
done
if [ "$_runtime_install_leak" -eq 0 ]; then
    audit_pass "Runtime lib/ is free of installer libraries"
fi

_config_templates="
installer/templates/lighttpd/95-glint-lite.conf.in
installer/templates/nginx/glint-lite.conf.in
installer/templates/apache/glint-lite.conf.in
config/glint-lite.conf
"
for _tpl in $_config_templates; do
    if [ -f "${AUDIT_ROOT}/${_tpl}" ]; then
        audit_pass "Template present: ${_tpl}"
    else
        audit_warn "Missing template: ${_tpl}"
    fi
done

if grep -q '@@INSTALL_DIR@@' "${AUDIT_ROOT}/installer/templates/nginx/glint-lite.conf.in" 2>/dev/null; then
    audit_pass "Nginx template uses @@INSTALL_DIR@@ placeholder"
fi

audit_check_end
