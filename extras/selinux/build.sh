#!/bin/sh
# Build the optional Glint Lite SELinux policy module (type enforcement only).

set -u

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
cd "$SCRIPT_DIR" || exit 1

# shellcheck disable=SC1091
. "${SCRIPT_DIR}/lib.sh"

for _cmd in checkmodule semodule_package; do
    if ! command -v "$_cmd" >/dev/null 2>&1; then
        printf 'Missing SELinux build tool: %s\n' "$_cmd" >&2
        exit 1
    fi
done

_pp=$(selinux_glint_pp_name)
_mod=${_pp%.pp}.mod

checkmodule -M -m -o "$_mod" glint-lite.te || exit 1
semodule_package -o "$_pp" -m "$_mod" || exit 1
printf 'Built %s/%s\n' "$SCRIPT_DIR" "$_pp"
