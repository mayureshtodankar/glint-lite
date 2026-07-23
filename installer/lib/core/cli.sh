# Glint Lite installer — CLI parsing and banners.

print_help() {
    printf 'Glint Lite Installer\n'
    printf 'Usage\n'
    printf '  install.sh [OPTIONS]\n'
    printf 'Options\n'
    printf '  --help\n'
    printf '      Show this help.\n'
    printf '  --version\n'
    printf '      Print installer version.\n'
    printf '  --yes\n'
    printf '      Non-interactive installation.\n'
    printf '  --dry-run\n'
    printf '      Detect and report actions without changing the system.\n'
    printf '  --webserver lighttpd|nginx|apache\n'
    printf '      Preselect web server.\n'
    printf '  --auth\n'
    printf '      Enable HTTP authentication.\n'
    printf '  --lan-only\n'
    printf '      Restrict dashboard to private networks.\n'
    printf '  --selinux-policy\n'
    printf '      Install optional SELinux policy when SELinux is present.\n'
    printf '  --repair\n'
    printf '      Upgrade or repair an existing installation.\n'
    printf '  --reconfigure\n'
    printf '      Reconfigure authentication, LAN-only, or web server.\n'
    printf '  --fresh\n'
    printf '      Clean install (removes existing installation first).\n'
    printf 'Examples\n'
    printf '  sudo sh install.sh\n'
    printf '  sudo sh install.sh --yes\n'
    printf '  sudo sh install.sh --dry-run\n'
    printf '  sudo sh installer/install.sh --repair\n'
}

parse_args() {
    while [ "$#" -gt 0 ]; do
        case "$1" in
            --help)
                print_help
                exit 0
                ;;
            --version)
                printf '%s\n' "$INST_VERSION"
                exit 0
                ;;
            --yes)
                ASSUME_YES=1
                ;;
            --dry-run)
                DRY_RUN=1
                ;;
            --repair)
                INST_INSTALL_MODE="repair"
                ;;
            --reconfigure)
                INST_INSTALL_MODE="reconfigure"
                INST_SKIP_APP=1
                ;;
            --fresh)
                INST_INSTALL_MODE="clean"
                ;;
            --auth)
                CLI_HTTP_AUTH=1
                ;;
            --lan-only)
                CLI_LAN_ONLY=1
                ;;
            --selinux-policy)
                SELINUX_INSTALL_POLICY=1
                ;;
            --webserver)
                shift
                if [ -z "${1:-}" ]; then
                    error "--webserver requires lighttpd, nginx, or apache"
                    exit 1
                fi
                case "$1" in
                    lighttpd|nginx|apache) CLI_WEBSERVER=$1 ;;
                    *)
                        error "--webserver must be lighttpd, nginx, or apache"
                        exit 1
                        ;;
                esac
                ;;
            *)
                error "Unknown option: $1"
                info "Run: sh install.sh --help"
                exit 1
                ;;
        esac
        shift
    done
}

print_banner() {
    inst_print_install_banner "$GLINT_VERSION"
    if inst_is_dry_run; then
        printf '\nDRY RUN — no system changes will be made\n\n'
    else
        printf '\nUltra-Lightweight Linux Monitoring Dashboard\n\n'
    fi
}

require_root() {
    if [ "$(id -u)" -eq 0 ]; then
        return 0
    fi
    if command -v sudo >/dev/null 2>&1; then
        error "Run as root: sudo sh $0"
    elif command -v doas >/dev/null 2>&1; then
        error "Run as root: doas sh $0"
    else
        error "Run as root: su -c 'sh $0'"
    fi
    exit 1
}
