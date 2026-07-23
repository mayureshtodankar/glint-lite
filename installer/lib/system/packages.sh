# Glint Lite installer — package manager abstraction.

# Aliases for a stable package-manager API used by the orchestrator.
pkg_install() {
    install_packages "$1"
}

pkg_remove() {
    _pkgs=$1
    case "$PKG_MANAGER" in
        apt)
            # shellcheck disable=SC2086
            DEBIAN_FRONTEND=noninteractive apt-get remove -y $_pkgs
            ;;
        apk)
            # shellcheck disable=SC2086
            apk del $_pkgs
            ;;
        dnf)
            # shellcheck disable=SC2086
            dnf remove -y $_pkgs
            ;;
        yum)
            # shellcheck disable=SC2086
            yum remove -y $_pkgs
            ;;
        pacman)
            # shellcheck disable=SC2086
            pacman -R --noconfirm $_pkgs
            ;;
        zypper)
            # shellcheck disable=SC2086
            zypper -n remove $_pkgs
            ;;
        *)
            return 1
            ;;
    esac
}

pkg_update() {
    case "$PKG_MANAGER" in
        apt) apt-get update ;;
        apk) apk update ;;
        dnf) dnf check-update || true ;;
        yum) yum check-update || true ;;
        pacman) pacman -Sy ;;
        zypper) zypper -n refresh ;;
        *) return 1 ;;
    esac
}

pkg_enable_repo() {
    case "${SELECTED_WS:-}" in
        lighttpd|nginx)
            if pkg_is_suse; then
                pkg_enable_suse_webserver_repos || return 1
            elif [ "${PKG_MANAGER:-}" = "dnf" ] || [ "${PKG_MANAGER:-}" = "yum" ]; then
                if pkg_is_rhel_family; then
                    pkg_enable_rhel_webserver_repos || return 1
                fi
            fi
            ;;
    esac
    return 0
}

pkg_is_suse() {
    _id="${OS_ID:-}"

    if [ -z "$_id" ] && [ -r /etc/os-release ]; then
        # shellcheck disable=SC1091
        . /etc/os-release
        _id="${ID:-}"
    fi

    case "$_id" in
        opensuse*|sles*) return 0 ;;
        *) return 1 ;;
    esac
}

pkg_is_sles() {
    _id="${OS_ID:-}"

    if [ -z "$_id" ] && [ -r /etc/os-release ]; then
        # shellcheck disable=SC1091
        . /etc/os-release
        _id="${ID:-}"
    fi

    case "$_id" in
        sles*) return 0 ;;
        *) return 1 ;;
    esac
}

# RHEL, Rocky, Alma, CentOS, Oracle Linux (dnf/yum + EPEL for lighttpd).
pkg_is_rhel_family() {
    _id="${OS_ID:-}"

    if [ -z "$_id" ] && [ -r /etc/os-release ]; then
        # shellcheck disable=SC1091
        . /etc/os-release
        _id="${ID:-}"
    fi

    case "$_id" in
        rhel|centos|rocky|almalinux|ol|redhat)
            return 0
            ;;
        *)
            # Some images set ID=rhel but ID_LIKE includes fedora; still RHEL family.
            if [ -r /etc/os-release ]; then
                # shellcheck disable=SC1091
                . /etc/os-release
                case " ${ID_LIKE:-} " in
                    *" rhel "*|*" centos "*|*" fedora "*)
                        case "${ID:-}" in
                            fedora) return 1 ;; # Fedora has lighttpd in base
                            *) return 0 ;;
                        esac
                        ;;
                esac
            fi
            return 1
            ;;
    esac
}

pkg_is_rhel_strict() {
    _id="${OS_ID:-}"

    if [ -z "$_id" ] && [ -r /etc/os-release ]; then
        # shellcheck disable=SC1091
        . /etc/os-release
        _id="${ID:-}"
    fi

    case "$_id" in
        rhel|redhat) return 0 ;;
        *) return 1 ;;
    esac
}

pkg_rhel_machine_arch() {
    uname -m 2>/dev/null || printf 'unknown'
}

# Architecture token used in subscription-manager repo IDs.
pkg_rhel_repo_arch() {
    case "$(pkg_rhel_machine_arch)" in
        x86_64|amd64) printf 'x86_64' ;;
        aarch64|arm64) printf 'aarch64' ;;
        ppc64le) printf 'ppc64le' ;;
        s390x) printf 's390x' ;;
        *) printf '%s' "$(pkg_rhel_machine_arch)" ;;
    esac
}

pkg_rhel_major_version() {
    _ver=""

    if [ -r /etc/os-release ]; then
        # shellcheck disable=SC1091
        . /etc/os-release
        _ver="${VERSION_ID:-}"
    fi
    if [ -z "$_ver" ]; then
        _ver="${INST_OS_VERSION:-}"
    fi
    _ver="${_ver%%.*}"

    case "$_ver" in
        ''|*[!0-9]*)
            return 1
            ;;
    esac
    printf '%s' "$_ver"
}

# e.g. codeready-builder-for-rhel-10-aarch64-rpms
pkg_rhel_crb_repo_id() {
    _major=""
    _arch=""

    _major=$(pkg_rhel_major_version) || return 1
    _arch=$(pkg_rhel_repo_arch)
    printf 'codeready-builder-for-rhel-%s-%s-rpms' "$_major" "$_arch"
}

pkg_dnf_package_available() {
    _pkg=$1

    [ -n "$_pkg" ] || return 1
    if command -v dnf >/dev/null 2>&1; then
        dnf -q list --available "$_pkg" >/dev/null 2>&1 && return 0
        dnf -q info "$_pkg" >/dev/null 2>&1 && return 0
    fi
    if command -v yum >/dev/null 2>&1; then
        yum -q list available "$_pkg" >/dev/null 2>&1 && return 0
    fi
    return 1
}

pkg_epel_configured() {
    if rpm -q epel-release >/dev/null 2>&1; then
        return 0
    fi
    if command -v dnf >/dev/null 2>&1; then
        dnf -q repolist 2>/dev/null | grep -Eiq '^[[:space:]]*epel([[:space:]]|$)' && return 0
        dnf -q repolist --all 2>/dev/null | grep -Eiq 'epel' && return 0
    fi
    return 1
}

pkg_rhel_crb_enabled() {
    _repo=""

    if pkg_is_rhel_strict; then
        _repo=$(pkg_rhel_crb_repo_id) || return 1
        if command -v subscription-manager >/dev/null 2>&1; then
            subscription-manager repos --list-enabled 2>/dev/null \
                | grep -Fq "$_repo" && return 0
        fi
        if command -v dnf >/dev/null 2>&1; then
            dnf -q repolist 2>/dev/null | grep -Eiq 'codeready-builder|crb' && return 0
        fi
        return 1
    fi

    # Rocky / Alma / CentOS: CRB/PowerTools
    if command -v dnf >/dev/null 2>&1; then
        dnf -q repolist 2>/dev/null | grep -Eiq '(^|[[:space:]])(crb|powertools|CodeReady)([[:space:]]|$)' \
            && return 0
    fi
    return 1
}

# True when subscription-manager can see at least one repo (entitled/registered).
pkg_rhel_subscription_repos_available() {
    _out=""

    command -v subscription-manager >/dev/null 2>&1 || return 1
    _out=$(subscription-manager repos --list 2>&1) || true
    case "$_out" in
        *"no repositories available through subscriptions"*)
            return 1
            ;;
    esac
    # Any Repo ID line means entitlement content is listed.
    printf '%s\n' "$_out" | grep -Eq '^Repo ID:' && return 0
    return 1
}

pkg_enable_rhel_crb() {
    _repo=""
    _arch=""
    _major=""
    _sm_out=""
    _sm_rc=0

    _arch=$(pkg_rhel_repo_arch)
    _major=$(pkg_rhel_major_version) || {
        error "Unable to detect RHEL major version for CRB repository"
        return 1
    }

    if pkg_rhel_crb_enabled; then
        log_msg "CRB/CodeReady Builder already enabled"
        return 0
    fi

    if inst_is_dry_run; then
        if pkg_is_rhel_strict; then
            inst_dry_run_note "Would enable CRB: subscription-manager repos --enable $(pkg_rhel_crb_repo_id)"
        else
            inst_dry_run_note "Would enable CRB: dnf config-manager --enable crb"
        fi
        return 0
    fi

    if pkg_is_rhel_strict; then
        _repo=$(pkg_rhel_crb_repo_id) || return 1
        if ! command -v subscription-manager >/dev/null 2>&1; then
            error "subscription-manager not found (required to enable CRB on RHEL)"
            info "Enable manually: subscription-manager repos --enable $_repo"
            return 1
        fi
        if ! pkg_rhel_subscription_repos_available; then
            error "RHEL subscription has no repositories available"
            info "Lighttpd and Nginx CGI extras need EPEL, which needs CodeReady Builder (CRB)."
            info "This host is not entitled to Red Hat content yet."
            info "Register and attach a subscription, then re-run:"
            info "  sudo subscription-manager register --auto-attach"
            info "  sudo subscription-manager repos --enable $_repo"
            info "Or install Apache (httpd) from AppStream — it does not require EPEL/CRB."
            return 1
        fi
        info "Enabling CodeReady Builder for ${_arch} (RHEL ${_major})"
        log_msg "Enabling CRB repository: $_repo"
        _sm_out=$(subscription-manager repos --enable "$_repo" 2>&1) || _sm_rc=$?
        if [ -n "$_sm_out" ]; then
            printf '%s\n' "$_sm_out" | sed 's/^/  /'
        fi
        if [ "$_sm_rc" -ne 0 ]; then
            error "Failed to enable CRB repository: $_repo"
            case "$_sm_out" in
                *"no repositories available through subscriptions"*)
                    info "Register this system first: sudo subscription-manager register --auto-attach"
                    info "Or choose Apache (httpd) — available from AppStream without EPEL."
                    ;;
                *)
                    info "Verify subscription and architecture, then run:"
                    info "  subscription-manager repos --enable $_repo"
                    info "Do not use an x86_64 CRB repo on aarch64 (or the reverse)."
                    ;;
            esac
            return 1
        fi
        success "CRB enabled: $_repo"
        return 0
    fi

    # Rocky / Alma / CentOS Stream
    info "Enabling CRB repository (${_arch})"
    log_msg "Enabling CRB via dnf config-manager"
    if command -v dnf >/dev/null 2>&1; then
        if dnf -y config-manager --enable crb 2>/dev/null \
            || dnf -y config-manager --set-enabled crb 2>/dev/null \
            || dnf -y config-manager --enable powertools 2>/dev/null \
            || dnf -y config-manager --set-enabled powertools 2>/dev/null; then
            success "CRB/PowerTools enabled"
            return 0
        fi
    fi
    warn "Could not enable CRB automatically; EPEL install may fail on dependencies"
    info "Try: dnf config-manager --enable crb"
    return 0
}

pkg_enable_epel() {
    _major=""
    _url=""

    if pkg_epel_configured; then
        log_msg "EPEL already configured"
        return 0
    fi

    _major=$(pkg_rhel_major_version) || {
        error "Unable to detect major version for EPEL"
        return 1
    }

    if inst_is_dry_run; then
        inst_dry_run_note "Would install EPEL for el${_major}"
        return 0
    fi

    info "Installing EPEL repository (el${_major}, $(pkg_rhel_repo_arch))"
    log_msg "Installing epel-release for major ${_major}"

    # Prefer distro epel-release package when present (Rocky/Alma).
    if [ "${PKG_MANAGER:-}" = "dnf" ]; then
        if dnf install -y epel-release >/dev/null 2>&1; then
            success "EPEL installed (epel-release)"
            return 0
        fi
    elif [ "${PKG_MANAGER:-}" = "yum" ]; then
        if yum install -y epel-release >/dev/null 2>&1; then
            success "EPEL installed (epel-release)"
            return 0
        fi
    fi

    _url="https://dl.fedoraproject.org/pub/epel/epel-release-latest-${_major}.noarch.rpm"
    if [ "${PKG_MANAGER:-}" = "dnf" ]; then
        if dnf install -y "$_url"; then
            success "EPEL installed from $_url"
            return 0
        fi
    elif [ "${PKG_MANAGER:-}" = "yum" ]; then
        if yum install -y "$_url"; then
            success "EPEL installed from $_url"
            return 0
        fi
    fi

    error "Failed to install EPEL"
    info "Install manually: dnf install $_url"
    info "On RHEL, enable the matching-arch CRB repo first:"
    info "  subscription-manager repos --enable $(pkg_rhel_crb_repo_id 2>/dev/null || printf 'codeready-builder-for-rhel-MAJOR-ARCH-rpms')"
    return 1
}

# Lighttpd (and often fcgiwrap) live in EPEL on RHEL-family — not in BaseOS/AppStream.
pkg_enable_rhel_webserver_repos() {
    _need=0

    if [ "${PKG_MANAGER:-}" != "dnf" ] && [ "${PKG_MANAGER:-}" != "yum" ]; then
        return 0
    fi
    if ! pkg_is_rhel_family; then
        return 0
    fi

    case "${SELECTED_WS:-}" in
        lighttpd)
            if ! pkg_dnf_package_available lighttpd; then
                _need=1
            fi
            ;;
        nginx)
            if ! pkg_dnf_package_available nginx \
                || ! pkg_dnf_package_available fcgiwrap; then
                _need=1
            fi
            ;;
        *)
            return 0
            ;;
    esac

    if [ "$_need" -eq 0 ]; then
        log_msg "Required web server packages already available; skipping EPEL setup"
        return 0
    fi

    info "Lighttpd/Nginx extras require EPEL on RHEL-family ($(pkg_rhel_repo_arch))"
    pkg_enable_rhel_crb || return 1
    pkg_enable_epel || return 1

    if command -v dnf >/dev/null 2>&1; then
        dnf -q makecache 2>/dev/null || true
    fi

    case "${SELECTED_WS:-}" in
        lighttpd)
            if ! pkg_dnf_package_available lighttpd; then
                error "lighttpd is still unavailable after enabling EPEL"
                info "Confirm CRB arch matches the host: $(pkg_rhel_crb_repo_id 2>/dev/null || true)"
                info "Host architecture: $(pkg_rhel_machine_arch)"
                return 1
            fi
            ;;
        nginx)
            if ! pkg_dnf_package_available nginx; then
                error "nginx is still unavailable after enabling EPEL"
                return 1
            fi
            if ! pkg_dnf_package_available fcgiwrap; then
                warn "fcgiwrap is not available in configured repos"
                info "Nginx CGI for Glint requires fcgiwrap from EPEL"
            fi
            ;;
    esac
    return 0
}

pkg_suse_machine_arch() {
    uname -m 2>/dev/null || printf 'unknown'
}

pkg_suse_connect_arch() {
    case "$(pkg_suse_machine_arch)" in
        x86_64|amd64) printf 'x86_64' ;;
        aarch64|arm64) printf 'aarch64' ;;
        ppc64le) printf 'ppc64le' ;;
        s390x) printf 's390x' ;;
        *) printf '%s' "$(pkg_suse_machine_arch)" ;;
    esac
}

pkg_suse_major_version() {
    _ver=""

    if [ -r /etc/os-release ]; then
        # shellcheck disable=SC1091
        . /etc/os-release
        _ver="${VERSION_ID:-}"
    fi
    if [ -z "$_ver" ]; then
        _ver="${INST_OS_VERSION:-}"
    fi
    _ver="${_ver%%.*}"

    case "$_ver" in
        ''|*[!0-9]*)
            return 1
            ;;
    esac
    printf '%s' "$_ver"
}

pkg_zypper_package_available() {
    _pkg=$1
    [ -n "$_pkg" ] || return 1
    zypper -n install --dry-run "$_pkg" >/dev/null 2>&1
}

pkg_verify_zypper_packages_available() {
    _pkg=""
    _missing=""
    _major=""

    for _pkg in "$@"; do
        [ -n "$_pkg" ] || continue
        if pkg_zypper_package_available "$_pkg"; then
            continue
        fi
        _missing="${_missing}${_missing:+ }${_pkg}"
    done

    if [ -z "$_missing" ]; then
        return 0
    fi

    error "Package(s) not available for $(pkg_suse_machine_arch): $_missing"
    _major=$(pkg_suse_major_version 2>/dev/null || printf '')

    # Nginx CGI on SUSE needs fcgiwrap. It is published for SLE 15 Package Hub,
    # but not yet for SLE/Leap 16 (including openSUSE Backports SLE-16.0).
    case " $_missing " in
        *" fcgiwrap "*)
            if [ "$_major" = "16" ]; then
                error "Nginx requires fcgiwrap, which is not published for SUSE 16 yet."
                info "Use Lighttpd (recommended) or Apache — both provide CGI without fcgiwrap."
                if pkg_is_sles && ! pkg_suse_packagehub_configured; then
                    info "Optional: enable Package Hub in case fcgiwrap is added later:"
                    info "  SUSEConnect -p PackageHub/16.0/$(pkg_suse_connect_arch)"
                    info "  zypper refresh"
                fi
                return 1
            fi
            ;;
    esac

    if pkg_is_sles; then
        if pkg_suse_packagehub_configured; then
            info "SUSE Package Hub is enabled, but these packages are still unavailable."
            info "Try: zypper refresh && zypper se ${_missing}"
        else
            info "Enable SUSE Package Hub: SUSEConnect -p PackageHub/${_major:-16}.0/$(pkg_suse_connect_arch)"
            info "Then run: zypper refresh"
        fi
    else
        info "The server:http 16.0 repository only publishes x86_64 binaries"
        info "On $(pkg_suse_machine_arch), use Apache (install option 3) instead"
    fi
    return 1
}

pkg_suse_http_repo_configured() {
    zypper -n repos 2>/dev/null | grep -Eiq 'server:http|server_http'
}

# True only when Package Hub repos are actually present (activated), not merely
# listed as an available extension by SUSEConnect --list-extensions.
pkg_suse_packagehub_configured() {
    # Enabled/known zypper repos are the source of truth for installability.
    # Do NOT use `SUSEConnect -l` / `--list-extensions` alone: those list
    # Package Hub even when it is not activated ("Activate with: ...").
    if zypper -n lr 2>/dev/null | grep -Eiq 'PackageHub|packagehub|SUSE_Package_Hub'; then
        return 0
    fi
    if zypper -n repos 2>/dev/null | grep -Eiq 'PackageHub|packagehub|SUSE_Package_Hub'; then
        return 0
    fi
    # SUSEConnect --status-text: look for Package Hub followed by Registered
    # before any Not Registered in that block.
    if SUSEConnect --status-text 2>/dev/null | awk '
        BEGIN { IGNORECASE = 1 }
        /Package[[:space:]]*Hub|PackageHub/ { in_hub = 1; next }
        in_hub && /Not[[:space:]]+Registered/ { in_hub = 0; next }
        in_hub && /^[[:space:]]*Registered[[:space:]]*$/ { found = 1; exit }
        /^[A-Za-z]/ && !/Package/ { in_hub = 0 }
        END { exit !found }
    '; then
        return 0
    fi
    return 1
}

pkg_enable_suse_packagehub() {
    _major=""
    _arch=""
    _product=""

    _major=$(pkg_suse_major_version) || return 1
    _arch=$(pkg_suse_connect_arch)
    _product="PackageHub/${_major}.0/${_arch}"

    if pkg_suse_packagehub_configured; then
        log_msg "SUSE Package Hub already configured"
        return 0
    fi

    if inst_is_dry_run; then
        inst_dry_run_note "Would enable SUSE Package Hub: SUSEConnect -p $_product"
        inst_dry_run_note "Would run: zypper refresh"
        return 0
    fi

    if ! command -v SUSEConnect >/dev/null 2>&1; then
        error "SUSEConnect not found (required for Package Hub on SLES ${_major})"
        info "Install the SUSE registration tools, then run:"
        info "  SUSEConnect -p $_product"
        info "  zypper refresh"
        return 1
    fi

    info "Enabling SUSE Package Hub (${_product})"
    log_msg "Enabling SUSE Package Hub: $_product"
    if ! SUSEConnect -p "$_product"; then
        error "Failed to enable SUSE Package Hub"
        info "Run: SUSEConnect -p $_product"
        info "Ensure the system is registered with SUSE Customer Center"
        return 1
    fi

    info "Refreshing Zypper repositories"
    if ! zypper -n refresh; then
        error "Failed to refresh repositories after enabling Package Hub"
        info "Run: zypper refresh"
        return 1
    fi

    success "SUSE Package Hub enabled"
    log_msg "SUSE Package Hub enabled: $_product"
    return 0
}

pkg_enable_suse_http_repo() {
    _major=""
    _url=""

    _major=$(pkg_suse_major_version) || return 1
    _url="https://download.opensuse.org/repositories/server:http/${_major}.0/server:http.repo"

    if pkg_suse_http_repo_configured; then
        log_msg "SUSE server:http repository already configured"
        return 0
    fi

    if inst_is_dry_run; then
        inst_dry_run_note "Would add Zypper repository: $_url"
        inst_dry_run_note "Would run: zypper refresh"
        return 0
    fi

    info "Adding server:http repository (openSUSE ${_major}, $(pkg_suse_machine_arch))"
    log_msg "Adding Zypper repository: $_url"
    if ! zypper -n addrepo "$_url"; then
        error "Failed to add server:http repository"
        info "Run: zypper addrepo $_url"
        return 1
    fi

    info "Refreshing Zypper repositories"
    if ! zypper -n refresh; then
        error "Failed to refresh repositories after adding server:http"
        info "Run: zypper refresh"
        return 1
    fi

    success "server:http repository enabled"
    log_msg "SUSE server:http repository enabled for openSUSE ${_major}"
    return 0
}

pkg_enable_suse_webserver_repos() {
    _major=""
    _arch=""

    if [ "$PKG_MANAGER" != "zypper" ]; then
        return 0
    fi
    if ! pkg_is_suse; then
        return 0
    fi
    _major=$(pkg_suse_major_version) || {
        warn "Unable to detect SUSE major version; skipping repository setup"
        return 0
    }
    if [ "$_major" != "16" ]; then
        return 0
    fi

    if pkg_is_sles; then
        pkg_enable_suse_packagehub || return 1
        return 0
    fi

    _arch=$(pkg_suse_machine_arch)
    case "$_arch" in
        x86_64|amd64)
            pkg_enable_suse_http_repo || return 1
            ;;
        *)
            error "server:http 16.0 has no binary packages for ${_arch}"
            info "Lighttpd and Nginx in server:http are published for x86_64 only"
            info "On openSUSE ${_major} ${_arch}, use Apache (install option 3)"
            return 1
            ;;
    esac
    return 0
}

pkg_installed() {
    _pkg=$1
    case "$PKG_MANAGER" in
        apt)
            dpkg -s "$_pkg" >/dev/null 2>&1
            ;;
        apk)
            apk info -e "$_pkg" >/dev/null 2>&1
            ;;
        dnf|yum|zypper)
            rpm -q "$_pkg" >/dev/null 2>&1
            ;;
        pacman)
            pacman -Q "$_pkg" >/dev/null 2>&1
            ;;
        *)
            return 1
            ;;
    esac
}

pkg_version() {
    _pkg=$1
    case "$PKG_MANAGER" in
        apt)
            dpkg-query -W -f='${Version}' "$_pkg" 2>/dev/null || printf '—'
            ;;
        apk)
            apk info -e "$_pkg" 2>/dev/null | head -1 || printf '—'
            ;;
        dnf|yum|zypper)
            rpm -q "$_pkg" 2>/dev/null || printf '—'
            ;;
        pacman)
            pacman -Q "$_pkg" 2>/dev/null || printf '—'
            ;;
        *)
            printf '—'
            ;;
    esac
}

pkg_map_name() {
    _name=$1
    case "$PKG_MANAGER" in
        pacman)
            case "$_name" in
                apache2) printf 'apache' ;;
                *) printf '%s' "$_name" ;;
            esac
            ;;
        dnf|yum)
            case "$_name" in
                apache2) printf 'httpd' ;;
                *) printf '%s' "$_name" ;;
            esac
            ;;
        zypper)
            case "$_name" in
                apache2) printf 'apache2' ;;
                *) printf '%s' "$_name" ;;
            esac
            ;;
        *)
            printf '%s' "$_name"
            ;;
    esac
}

pkg_manager_label() {
    case "$PKG_MANAGER" in
        apt) printf 'APT' ;;
        apk) printf 'APK' ;;
        dnf) printf 'DNF' ;;
        yum) printf 'YUM' ;;
        pacman) printf 'Pacman' ;;
        zypper) printf 'Zypper' ;;
        *) printf 'package manager' ;;
    esac
}

install_packages() {
    _pkgs=$1
    if inst_is_dry_run; then
        inst_dry_run_note "Would install packages: $_pkgs"
        return 0
    fi
    case "$PKG_MANAGER" in
        apt)
            apt-get update
            # shellcheck disable=SC2086
            DEBIAN_FRONTEND=noninteractive apt-get install -y --fix-missing $_pkgs
            ;;
        apk)
            # shellcheck disable=SC2086
            apk add --no-cache $_pkgs
            ;;
        dnf)
            # shellcheck disable=SC2086
            dnf install -y $_pkgs
            ;;
        yum)
            # shellcheck disable=SC2086
            yum install -y $_pkgs
            ;;
        pacman)
            # shellcheck disable=SC2086
            pacman -S --noconfirm $_pkgs
            ;;
        zypper)
            # shellcheck disable=SC2086
            zypper -n install $_pkgs
            ;;
        *)
            return 1
            ;;
    esac
}

webserver_package_name() {
    case "$1" in
        lighttpd) printf 'lighttpd' ;;
        nginx) printf 'nginx' ;;
        apache)
            case "$PKG_MANAGER" in
                apk) printf 'apache2' ;;
                dnf|yum) printf 'httpd' ;;
                pacman) printf 'apache' ;;
                zypper) printf 'apache2' ;;
                *) printf 'apache2' ;;
            esac
            ;;
        *) printf '' ;;
    esac
}

dependency_packages() {
    _ws_pkgs=""
    _common=""

    case "$SELECTED_WS" in
        lighttpd) _ws_pkgs='lighttpd' ;;
        nginx)
            case "$PKG_MANAGER" in
                pacman) _ws_pkgs='nginx fcgiwrap' ;;
                dnf|yum) _ws_pkgs='nginx fcgiwrap' ;;
                zypper) _ws_pkgs='nginx fcgiwrap' ;;
                *) _ws_pkgs='nginx fcgiwrap' ;;
            esac
            ;;
        apache)
            case "$PKG_MANAGER" in
                apk) _ws_pkgs='apache2' ;;
                dnf|yum) _ws_pkgs='httpd' ;;
                pacman) _ws_pkgs='apache' ;;
                zypper) _ws_pkgs='apache2' ;;
                *) _ws_pkgs='apache2' ;;
            esac
            ;;
    esac

    case "$PKG_MANAGER" in
        apk)
            _common='openssl curl sudo bash'
            ;;
        apt)
            _common='openssl curl sudo'
            ;;
        dnf|yum)
            _common='openssl curl sudo'
            ;;
        pacman)
            _common='openssl curl sudo'
            ;;
        zypper)
            _common='openssl curl sudo'
            ;;
    esac

    printf '%s %s' "$_ws_pkgs" "$_common"
}

display_dependency_table() {
    _pkg=""
    _mapped=""
    _ver=""
    _status=""

    info "Required packages:"
    printf '    %-22s %-12s %s\n' "Package" "Installed" "Version"
    for _pkg in $(dependency_packages); do
        _mapped=$(pkg_map_name "$_pkg")
        if pkg_installed "$_mapped"; then
            _status="yes"
            _ver=$(pkg_version "$_mapped")
        else
            _status="no"
            _ver="—"
        fi
        printf '    %-22s %-12s %s\n' "$_mapped" "$_status" "$_ver"
        log_msg "Package $_mapped installed=${_status} version=${_ver}"
    done
}

ensure_webserver_installed() {
    _pkg=""
    _extra=""

    case "$SELECTED_WS" in
        lighttpd)
            command -v lighttpd >/dev/null 2>&1 && return 0
            _pkg=$(webserver_package_name lighttpd)
            ;;
        nginx)
            if command -v nginx >/dev/null 2>&1 \
                && command -v fcgiwrap >/dev/null 2>&1; then
                return 0
            fi
            # Always install both when either is missing (never fcgiwrap alone
            # while claiming "Nginx installed").
            _pkg=$(webserver_package_name nginx)
            _extra="fcgiwrap"
            if command -v nginx >/dev/null 2>&1; then
                _pkg=""
            fi
            if command -v fcgiwrap >/dev/null 2>&1; then
                _extra=""
            fi
            if [ -z "$_pkg" ] && [ -z "$_extra" ]; then
                return 0
            fi
            ;;
        apache)
            if command -v apache2 >/dev/null 2>&1 || command -v httpd >/dev/null 2>&1; then
                return 0
            fi
            _pkg=$(webserver_package_name apache)
            ;;
        *)
            return 0
            ;;
    esac
    if [ -z "$PKG_MANAGER" ]; then
        error "No package manager available to install $(display_webserver_name "$SELECTED_WS")"
        return 1
    fi
    if ! pkg_enable_repo; then
        # RHEL-family: Lighttpd/Nginx need EPEL+CRB. When that fails (often an
        # unregistered RHEL host), offer Apache from AppStream instead of
        # bouncing Nginx → Lighttpd (which also needs EPEL).
        if pkg_is_rhel_family \
            && { [ "$SELECTED_WS" = "lighttpd" ] || [ "$SELECTED_WS" = "nginx" ]; } \
            && offer_epel_webserver_fallback; then
            ensure_webserver_installed
            return $?
        fi
        if [ "$SELECTED_WS" = "nginx" ] && offer_nginx_dependency_fallback; then
            ensure_webserver_installed
            return $?
        fi
        return 1
    fi
    if [ "$PKG_MANAGER" = "zypper" ] && ! inst_is_dry_run; then
        # shellcheck disable=SC2086
        if ! pkg_verify_zypper_packages_available $_pkg $_extra; then
            if [ "$SELECTED_WS" = "nginx" ] && offer_nginx_dependency_fallback; then
                ensure_webserver_installed
                return $?
            fi
            return 1
        fi
    fi
    info "Installing $(display_webserver_name "$SELECTED_WS") via $(pkg_manager_label)"
    log_msg "Installing web server package: $_pkg $_extra"
    # shellcheck disable=SC2086
    if ! install_packages "$_pkg $_extra"; then
        if [ "$SELECTED_WS" = "nginx" ] && offer_nginx_dependency_fallback; then
            ensure_webserver_installed
            return $?
        fi
        error "Failed to install web server package"
        return 1
    fi
    detect_webservers
    if [ "$SELECTED_WS" = "nginx" ] && ! command -v nginx >/dev/null 2>&1; then
        error "nginx package install did not provide the nginx binary"
        info "Try: dnf install nginx"
        return 1
    fi
    if [ "$SELECTED_WS" = "nginx" ] && ! command -v fcgiwrap >/dev/null 2>&1; then
        error "fcgiwrap is required for Nginx CGI but was not installed"
        info "Try: dnf install fcgiwrap  (EPEL)"
        return 1
    fi
    success "$(display_webserver_name "$SELECTED_WS") installed"
    return 0
}

# When Nginx cannot be installed (usually missing fcgiwrap on SUSE 16), offer
# Lighttpd or Apache so the install can continue.
offer_nginx_dependency_fallback() {
    _choice=""

    # Caller already printed the package/fcgiwrap error — only prompt here.
    if [ "${ASSUME_YES:-0}" -eq 1 ] || inst_is_dry_run; then
        SELECTED_WS="lighttpd"
        warn "Falling back to Lighttpd (non-interactive / --yes)"
        log_msg "Nginx unavailable; falling back to lighttpd (assume-yes)"
        success_kv "Selected" "$(display_webserver_name "$SELECTED_WS")"
        return 0
    fi

    info "Choose an alternative web server:"
    info "1) Install Lighttpd instead (Recommended)"
    info "2) Install Apache instead"
    info "3) Cancel"
    printf 'Choice [1]: '
    read -r _choice || _choice=""
    _choice=$(printf '%s' "$_choice" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    case "$_choice" in
        2|apache|httpd)
            SELECTED_WS="apache"
            ;;
        3|cancel|n|N)
            return 1
            ;;
        ""|1|lighttpd|*)
            SELECTED_WS="lighttpd"
            ;;
    esac
    log_msg "Nginx unavailable; user selected fallback: $SELECTED_WS"
    success_kv "Selected" "$(display_webserver_name "$SELECTED_WS")"
    return 0
}

# When Lighttpd/Nginx cannot be installed because EPEL/CRB is unavailable
# (typical on unregistered RHEL), offer Apache from AppStream.
offer_epel_webserver_fallback() {
    _choice=""
    _failed_ws="${SELECTED_WS:-lighttpd}"

    # Only meaningful on RHEL-family where Lighttpd/Nginx extras need EPEL.
    pkg_is_rhel_family || return 1

    warn "$(display_webserver_name "$_failed_ws") requires EPEL (and CRB on RHEL)."
    info "Apache (httpd) is usually available from AppStream without EPEL."

    if [ "${ASSUME_YES:-0}" -eq 1 ] || inst_is_dry_run; then
        SELECTED_WS="apache"
        warn "Falling back to Apache (non-interactive / --yes)"
        log_msg "EPEL web server unavailable; falling back to apache (assume-yes)"
        success_kv "Selected" "$(display_webserver_name "$SELECTED_WS")"
        return 0
    fi

    info "Choose how to continue:"
    info "1) Install Apache instead (Recommended without subscription/EPEL)"
    info "2) Cancel (register RHEL / enable CRB+EPEL, then re-run)"
    printf 'Choice [1]: '
    read -r _choice || _choice=""
    _choice=$(printf '%s' "$_choice" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    case "$_choice" in
        2|cancel|n|N)
            info "After registering, enable CRB then re-run install.sh:"
            info "  sudo subscription-manager register --auto-attach"
            info "  sudo subscription-manager repos --enable $(pkg_rhel_crb_repo_id 2>/dev/null || printf 'codeready-builder-for-rhel-MAJOR-ARCH-rpms')"
            return 1
            ;;
        ""|1|apache|httpd|*)
            SELECTED_WS="apache"
            ;;
    esac
    log_msg "EPEL web server unavailable; user selected fallback: $SELECTED_WS"
    success_kv "Selected" "$(display_webserver_name "$SELECTED_WS")"
    return 0
}

ensure_sudo() {
    if command -v sudo >/dev/null 2>&1; then
        return 0
    fi
    if [ -z "$PKG_MANAGER" ]; then
        return 0
    fi
    if pkg_installed sudo; then
        return 0
    fi
    info "Installing sudo"
    log_msg "Installing sudo"
    if install_packages sudo; then
        success "sudo installed"
        log_msg "sudo installed"
    else
        warn "Unable to install sudo; use root, doas, or su for administrative commands"
        log_msg "sudo installation skipped or failed"
    fi
}

install_dependencies() {
    if [ -z "$PKG_MANAGER" ]; then
        warn "No package manager detected; package installation skipped"
        return 0
    fi
    display_dependency_table
    _missing=""
    for _pkg in $(dependency_packages); do
        _mapped=$(pkg_map_name "$_pkg")
        if ! pkg_installed "$_mapped"; then
            _missing="${_missing}${_missing:+ }${_mapped}"
        fi
    done
    if [ -z "$_missing" ]; then
        success "Dependencies already satisfied"
        log_msg "All dependencies satisfied"
        return 0
    fi
    if ! pkg_enable_repo; then
        return 1
    fi
    if [ "$PKG_MANAGER" = "zypper" ] && ! inst_is_dry_run; then
        # shellcheck disable=SC2086
        if ! pkg_verify_zypper_packages_available $_missing; then
            return 1
        fi
    fi
    info "Installing packages via $(pkg_manager_label)"
    log_msg "Installing packages: $_missing"
    if ! install_packages "$_missing"; then
        _retry=""
        for _pkg in $_missing; do
            if ! pkg_installed "$_pkg"; then
                _retry="${_retry}${_retry:+ }${_pkg}"
            fi
        done
        if [ -n "$_retry" ]; then
            if [ "$PKG_MANAGER" = "apk" ]; then
                warn "Some packages could not be installed: $_retry"
                info "On Alpine, enable the community repository if fcgiwrap or apache2-utils is missing"
            elif [ "$PKG_MANAGER" = "zypper" ] && pkg_is_suse \
                && [ "$(pkg_suse_major_version 2>/dev/null || printf '')" = "16" ]; then
                warn "Some packages could not be installed: $_retry"
                case " $_retry " in
                    *" fcgiwrap "*)
                        error "Nginx requires fcgiwrap, which is not published for SUSE 16 yet."
                        info "Use Lighttpd (recommended) or Apache instead."
                        ;;
                    *)
                        if pkg_is_sles; then
                            if pkg_suse_packagehub_configured; then
                                info "Package Hub is enabled; try: zypper refresh && zypper se ${_retry}"
                            else
                                info "On SLES 16, enable SUSE Package Hub:"
                                info "  SUSEConnect -p PackageHub/16.0/$(pkg_suse_connect_arch)"
                                info "  zypper refresh"
                            fi
                        else
                            info "On openSUSE 16 $(pkg_suse_machine_arch), server:http only provides x86_64 packages"
                            info "Use Apache (install option 3) or choose a supported architecture"
                        fi
                        ;;
                esac
                return 1
            else
                error "Unable to install required packages: $_retry"
                return 1
            fi
        fi
    fi
    PKG_INSTALLED_LIST="$_missing"
    log_msg "Packages installed: $_missing"
    success "Installed packages"
    display_dependency_table
}

enable_service_on_boot() {
    platform_service_enable "$1" || true
}

enable_webserver_service() {
    case "$SELECTED_WS" in
        lighttpd) enable_service_on_boot lighttpd ;;
        nginx)
            enable_service_on_boot nginx
            # EPEL uses fcgiwrap@<user>.socket; Debian uses fcgiwrap.socket.
            if [ -f /usr/lib/systemd/system/fcgiwrap@.socket ] \
                || [ -f /lib/systemd/system/fcgiwrap@.socket ]; then
                enable_service_on_boot "fcgiwrap@${WEB_USER:-nginx}.socket" 2>/dev/null || true
            else
                enable_service_on_boot fcgiwrap 2>/dev/null || true
            fi
            ;;
        apache)
            if [ -d /etc/apache2 ]; then
                enable_service_on_boot apache2
            else
                enable_service_on_boot httpd
            fi
            ;;
    esac
}

