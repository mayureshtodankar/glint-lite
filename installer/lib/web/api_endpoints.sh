# Glint Lite installer — canonical public JSON API routes.
# Single source of truth for web backend templates and verification.

glint_public_api_root() {
    printf '%s' "${REPO_ROOT:-${AUDIT_ROOT:-.}}"
}

glint_public_api_endpoint_list() {
    _root=$(glint_public_api_root)
    _endpoints=""
    _dir=""

    # Prefer runtime tree (v1 layout); fall back to legacy cgi-bin/api.
    for _dir in \
        "${_root}/runtime/cgi-bin/api" \
        "${_root}/cgi-bin/api"
    do
        [ -d "$_dir" ] || continue
        for _f in "${_dir}"/*.sh; do
            [ -f "$_f" ] || continue
            _base=$(basename "$_f" .sh)
            _endpoints="${_endpoints}${_endpoints:+ }${_base}"
        done
        [ -n "$_endpoints" ] && break
    done

    if [ -z "$_endpoints" ]; then
        _endpoints="health services storage system"
    fi

    printf '%s\n' $_endpoints | tr ' ' '\n' | sed '/^$/d' | sort -u
}

glint_public_api_endpoint_count() {
    glint_public_api_endpoint_list | wc -l | tr -d ' '
}

glint_public_api_url_path() {
    _ep=$1
    [ -n "$_ep" ] || return 1
    printf '/glint/api/%s' "$_ep"
}

glint_public_api_script_path() {
    _ep=$1
    [ -n "$_ep" ] || return 1
    printf 'api/%s.sh' "$_ep"
}

build_apache_api_rewrite_rules() {
    glint_public_api_endpoint_list | while IFS= read -r _ep; do
        [ -n "$_ep" ] || continue
        printf '    RewriteRule ^api/%s/?$ api/%s.sh [L]\n' "$_ep" "$_ep"
    done
}

build_lighttpd_api_rewrite_rules() {
    glint_public_api_endpoint_list | while IFS= read -r _ep; do
        [ -n "$_ep" ] || continue
        # Clean URL and explicit .sh form (verify probes both).
        printf '            "^/glint/api/%s/?(\\?|$)" => "/cgi-bin/glint/api/%s.sh${qsa}",\n' \
            "$_ep" "$_ep"
        printf '            "^/glint/api/%s\\.sh(\\?|$)" => "/cgi-bin/glint/api/%s.sh${qsa}",\n' \
            "$_ep" "$_ep"
    done
}

build_nginx_api_locations() {
    glint_public_api_endpoint_list | while IFS= read -r _ep; do
        [ -n "$_ep" ] || continue
        printf 'location = /glint/api/%s {\n' "$_ep"
        printf '    gzip off;\n'
        printf '    fastcgi_pass unix:/var/run/fcgiwrap.socket;\n'
        printf '    include /etc/nginx/fastcgi_params;\n'
        # Keep auth/lan placeholders; render_template expands them after embed.
        printf '    fastcgi_param SCRIPT_FILENAME %s/cgi-bin/api/%s.sh;\n' \
            "${INSTALL_DIR}" "$_ep"
        # Placeholders expand to indented directives (or empty); keep "}" alone.
        printf '@@HTTP_AUTH_BLOCK@@@@LAN_ONLY_BLOCK@@\n'
        printf '}\n\n'
    done
}
