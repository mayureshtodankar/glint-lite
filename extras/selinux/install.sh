#!/bin/sh
# Install the Glint Lite SELinux policy module and configure file contexts.

set -u

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
INSTALL_DIR=${GLINT_INSTALL_DIR:-/opt/glint-lite}

cd "$SCRIPT_DIR" || exit 1

# shellcheck disable=SC1091
. "${SCRIPT_DIR}/lib.sh"

_pp=$(selinux_glint_pp_name)
_module=$(selinux_glint_module_name)
_context_warn=0

if ! selinux_glint_tool_available semodule \
    || ! selinux_glint_tool_available checkmodule \
    || ! selinux_glint_tool_available semodule_package; then
    printf 'SELinux policy build tools unavailable.\n' >&2
    printf 'Skipping Glint Lite SELinux policy installation.\n' >&2
    exit 0
fi

sh ./build.sh || exit 1

if ! semodule -i "$_pp"; then
    printf 'Failed to install SELinux module: %s\n' "$_pp" >&2
    exit 1
fi

if ! selinux_glint_policy_installed; then
    printf 'Warning: %s is not listed in semodule -l after install.\n' "$_module" >&2
    _context_warn=1
fi

if ! selinux_glint_tool_available semanage; then
    printf 'Warning: semanage not available; file context mappings were not created.\n' >&2
    printf 'Install policycoreutils-python-utils (or equivalent) and re-run install.\n' >&2
    _context_warn=1
elif ! selinux_glint_configure_contexts "$INSTALL_DIR"; then
    printf 'Warning: could not configure all SELinux file contexts.\n' >&2
    _context_warn=1
fi

if ! selinux_glint_tool_available restorecon; then
    printf 'Warning: restorecon not available; labels may not be applied.\n' >&2
    _context_warn=1
fi

printf '\nVerification:\n'
if ! selinux_glint_verify_install "$INSTALL_DIR"; then
    _context_warn=1
fi

if [ "$_context_warn" -eq 0 ]; then
    printf '\nGlint Lite SELinux integration complete.\n'
    exit 0
fi

printf '\nGlint Lite SELinux policy installed with warnings.\n'
exit 0
