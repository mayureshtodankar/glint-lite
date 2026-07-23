#!/bin/sh
# audit-modes: full
# Check 15: External command inventory

AUDIT_LIB=$(CDPATH= cd -- "$(dirname "$0")/../lib" && pwd)
# shellcheck source=../lib/common.sh
. "${AUDIT_LIB}/common.sh"

audit_check_begin "External Commands"

_cmds=$(grep -rhoE '\b(awk|sed|grep|cut|sort|tr|date|hostname|find|stat|dd|od|systemctl|df|mount|ip|ifconfig|curl|wget|openssl|chmod|chown|mv|cp|rm|mkdir|printf|test|read|exec|command|uname|head|tail|wc|sleep|sync)\b' \
    $(audit_find_scripts) 2>/dev/null \
    | sort | uniq -c | sort -rn)

_inventory=""
printf '%s\n' "$_cmds" | while IFS= read -r _line; do
    [ -n "$_line" ] || continue
    _count=$(printf '%s' "$_line" | awk '{ print $1 }')
    _cmd=$(printf '%s' "$_line" | awk '{ print $2 }')
    audit_pass "$(printf '%-12s %s' "$_cmd" "$_count")"
    _inventory="${_inventory}${_cmd} ${_count}; "
done

_inventory=$(grep -rhoE '\b(awk|sed|grep|cut|sort|tr|date|hostname|find|stat|dd|od|systemctl|df|mount|ip|ifconfig|curl|wget|openssl|chmod|chown|mv|cp|rm|mkdir|printf|test|read|exec|command|uname|head|tail|wc|sleep|sync)\b' \
    $(audit_find_scripts) 2>/dev/null | sort | uniq -c | sort -rn | awk '{printf "%s %s; ", $2, $1}')

audit_stat "External Commands" "${_inventory:-none}"

_required="awk sed grep cut sort tr date hostname"
_missing=0
for _cmd in $_required; do
    if command -v "$_cmd" >/dev/null 2>&1; then
        audit_pass "Available on host: $_cmd"
    else
        audit_warn "Missing on host: $_cmd"
        _missing=$((_missing + 1))
    fi
done

if [ "$_missing" -eq 0 ]; then
    audit_pass "All required utilities available on this host"
fi

audit_check_end
