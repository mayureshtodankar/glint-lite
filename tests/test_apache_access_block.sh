#!/bin/sh
# Apache access-block rendering — auth must not OR with Require all granted

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
INSTALLER_DIR="$ROOT/installer"
INSTALL_DIR=/opt/glint-lite
SELECTED_WS=apache
export INSTALL_DIR SELECTED_WS

# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/web/auth.sh"
# shellcheck disable=SC1091
. "$INSTALLER_DIR/lib/web/webserver.sh"

_fail=0
_expected_htpasswd=$(auth_htpasswd_path)

assert_contains() {
    _label=$1
    _hay=$2
    _needle=$3
    case "$_hay" in
        *"$_needle"*) printf 'PASS %s\n' "$_label" ;;
        *)
            printf 'FAIL %s: missing [%s] in:\n%s\n' "$_label" "$_needle" "$_hay" >&2
            _fail=$((_fail + 1))
            ;;
    esac
}

assert_not_contains() {
    _label=$1
    _hay=$2
    _needle=$3
    case "$_hay" in
        *"$_needle"*)
            printf 'FAIL %s: unexpected [%s]\n' "$_label" "$_needle" >&2
            _fail=$((_fail + 1))
            ;;
        *) printf 'PASS %s\n' "$_label" ;;
    esac
}

INSTALL_HTTP_AUTH=0
INSTALL_LAN_ONLY=0
_block=$(build_apache_access_block)
assert_contains "open access" "$_block" "Require all granted"
assert_not_contains "open has no AuthType" "$_block" "AuthType"

INSTALL_HTTP_AUTH=1
INSTALL_LAN_ONLY=0
_block=$(build_apache_access_block)
assert_contains "auth Require valid-user" "$_block" "Require valid-user"
assert_contains "auth AuthType" "$_block" "AuthType Basic"
assert_contains "auth AuthBasicProvider" "$_block" "AuthBasicProvider file"
assert_contains "auth AuthUserFile path" "$_block" "AuthUserFile ${_expected_htpasswd}"
assert_not_contains "auth no all granted" "$_block" "Require all granted"

INSTALL_HTTP_AUTH=0
INSTALL_LAN_ONLY=1
_block=$(build_apache_access_block)
assert_contains "lan Require ip" "$_block" "Require ip"
assert_not_contains "lan no all granted" "$_block" "Require all granted"

INSTALL_HTTP_AUTH=1
INSTALL_LAN_ONLY=1
_block=$(build_apache_access_block)
assert_contains "auth+lan RequireAll" "$_block" "<RequireAll>"
assert_contains "auth+lan valid-user" "$_block" "Require valid-user"
assert_contains "auth+lan ip" "$_block" "Require ip"
assert_not_contains "auth+lan no all granted" "$_block" "Require all granted"

# Template must use access block, not Require all granted + auth append
for _tpl in \
    "$INSTALLER_DIR/templates/apache/glint-lite.conf.in" \
    "$INSTALLER_DIR/templates/apache/glint-lite-suse.conf.in"
do
    _rel=${_tpl#"$ROOT/"}
    if grep -q '@@APACHE_ACCESS_BLOCK@@' "$_tpl"; then
        printf 'PASS template access block %s\n' "$_rel"
    else
        printf 'FAIL template missing APACHE_ACCESS_BLOCK: %s\n' "$_rel" >&2
        _fail=$((_fail + 1))
    fi
    if grep -q 'Require all granted@@HTTP_AUTH' "$_tpl"; then
        printf 'FAIL template still ORs auth with all granted: %s\n' "$_rel" >&2
        _fail=$((_fail + 1))
    else
        printf 'PASS template no auth OR bypass %s\n' "$_rel"
    fi
done

# Sanitizer: old rendered config with Require all granted + AuthType
_legacy=$(mktemp)
cat > "$_legacy" <<'EOF'
<Directory "/opt/glint-lite/cgi-bin">
    Options +ExecCGI
    Require all granted
    AuthType Basic
    AuthName "Glint Lite"
    AuthUserFile /opt/glint-lite/config/htpasswd
    Require valid-user
</Directory>
<Directory "/srv/www/cgi-bin">
    Options +FollowSymLinks
    Require all granted
</Directory>
EOF
INSTALL_HTTP_AUTH=1
INSTALL_LAN_ONLY=0
SELECTED_WS=apache
if sanitize_rendered_web_config "$_legacy"; then
    printf 'PASS sanitize legacy auth config\n'
else
    printf 'FAIL sanitize legacy auth config\n' >&2
    _fail=$((_fail + 1))
fi
assert_contains "sanitized has valid-user" "$(cat "$_legacy")" "Require valid-user"
_cgi_block=$(awk '
    /cgi-bin/ { p = 1 }
    p { print }
    p && /<\/Directory>/ { exit }
' "$_legacy")
assert_not_contains "sanitized cgi-bin no all granted" "$_cgi_block" "Require all granted"
assert_contains "sanitized keeps parent grant" "$(cat "$_legacy")" \
    '<Directory "/srv/www/cgi-bin">'
_parent=$(awk '
    /\/srv\/www\/cgi-bin/ { p = 1 }
    p { print }
    p && /<\/Directory>/ { exit }
' "$_legacy")
assert_contains "parent still Require all granted" "$_parent" "Require all granted"
rm -f "$_legacy"

exit "$_fail"
