#!/bin/sh
# Regression tests for canonical public API route generation.

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
REPO_ROOT="$ROOT"
INSTALL_DIR=/opt/glint-lite
export REPO_ROOT INSTALL_DIR

assert_eq() {
    _name=$1
    _want=$2
    _got=$3
    if [ "$_want" = "$_got" ]; then
        printf 'PASS %s\n' "$_name"
    else
        printf 'FAIL %s: want %s got %s\n' "$_name" "$_want" "$_got" >&2
        exit 1
    fi
}

# shellcheck source=../installer/lib/web/api_endpoints.sh
. "${ROOT}/installer/lib/web/api_endpoints.sh"

_endpoints=$(glint_public_api_endpoint_list | tr '\n' ' ' | sed 's/ $//')
assert_eq "endpoint discovery" "health services storage system" "$_endpoints"

_apache=$(build_apache_api_rewrite_rules)
assert_eq "apache health rule" "1" \
    "$(printf '%s\n' "$_apache" | grep -c 'RewriteRule \^api/health/?\$ api/health.sh')"
assert_eq "apache services rule" "1" \
    "$(printf '%s\n' "$_apache" | grep -c 'RewriteRule \^api/services/?\$ api/services.sh')"
assert_eq "apache storage rule" "1" \
    "$(printf '%s\n' "$_apache" | grep -c 'RewriteRule \^api/storage/?\$ api/storage.sh')"
assert_eq "apache system rule" "1" \
    "$(printf '%s\n' "$_apache" | grep -c 'RewriteRule \^api/system/?\$ api/system.sh')"

_lighttpd=$(build_lighttpd_api_rewrite_rules)
assert_eq "lighttpd api clean routes" "4" \
    "$(printf '%s\n' "$_lighttpd" | grep -cE '/glint/api/[a-z]+/\?')"
assert_eq "lighttpd api .sh routes" "4" \
    "$(printf '%s\n' "$_lighttpd" | grep -cE '/glint/api/[a-z]+\\.sh')"
assert_eq "lighttpd health.sh rewrite" "1" \
    "$(printf '%s\n' "$_lighttpd" | grep -c 'api/health\\.sh')"

_nginx=$(build_nginx_api_locations)
assert_eq "nginx api routes" "4" \
    "$(printf '%s\n' "$_nginx" | grep -c 'location = /glint/api/')"

_suse_tpl="${ROOT}/installer/templates/apache/glint-lite-suse.conf.in"
assert_eq "suse template uses shared apache api block" "1" \
    "$(grep -c '@@GLINT_APACHE_API_REWRITE_RULES@@' "$_suse_tpl")"

printf 'OK test_api_routes.sh\n'
