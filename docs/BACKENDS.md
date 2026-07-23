# Glint Lite v1.0 — Backend Interfaces

**Status:** Implementation reference (v1.0 released architecture)  
**Companion:** [ARCHITECTURE.md](ARCHITECTURE.md), [RUNTIME.md](RUNTIME.md), [INSTALLER.md](INSTALLER.md)

This document specifies backend interfaces for init systems, package managers, web servers, and security frameworks. All backend-specific code lives in dedicated modules.

> This document defines the stable backend interfaces implemented in Glint Lite v1.0. Backend abstractions are the only supported mechanism for interacting with init systems, package managers, web servers, and security frameworks.

---

## 1. Design rules

1. **One interface, many backends** — Callers use dispatch functions, never backend binaries directly.
2. **Backend globals stay in backend files** — e.g., `LIGHTTPD_CONF_DIR` only in `lighttpd.sh`.
3. **Detection precedes dispatch** — A single detection pass sets `*_BACKEND` variable.
4. **Graceful degradation** — Missing backend → clear error at install time; runtime returns `unsupported`.
5. **POSIX sh only** — All backends implement the same shell function signatures.

6. Runtime code must never branch on Linux distribution names.
7. Shared workflow modules must never call backend-specific binaries directly.
8. New platform support must be added by implementing a backend, not by modifying shared logic.

---

## 2. Init system backends

**Location:** `runtime/lib/platform/init/` (runtime) + shared detection  
Init backend selection is performed once during runtime bootstrap. Runtime components consume the selected backend through the public init interface and never execute init-system commands directly.  
**Selected variable:** `INIT_BACKEND` ∈ `systemd|openrc|sysv|runit|s6`

### 2.1 Interface

```sh
# Required — every backend must implement:

init_backend_name          # Prints backend id
init_list_units [pattern]  # Newline-separated unit names
init_unit_exists <unit>     # Exit 0 if unit known
init_unit_active <unit>     # Exit 0 if active/running
init_unit_status <unit>     # Prints: running|stopped|failed|inactive|unknown

# Installer-only extensions (installer/lib/platform/init-control.sh):

init_service_enable <unit>   # Enable on boot
init_service_reload <unit>   # Reload or restart
init_service_is_active <unit> # Same as init_unit_active
```

### 2.2 Backend summary

| Backend | Detection signal | Primary commands |
|---------|-------------------|------------------|
| **systemd** | `/run/systemd/system` or `systemctl` | `systemctl list-units`, `show` |
| **openrc** | `/sbin/rc-update` or `/etc/runlevels` | `rc-status`, `/etc/init.d/` |
| **sysv** | `/etc/init.d/` + no systemd | `/etc/init.d/<svc> status` |
| **runit** | `/etc/sv/` or `/service/` | `sv status` |
| **s6** | `/etc/s6` or s6-rc | `s6-svstat`, s6-rc |

### 2.3 Dispatch

```sh
# platform/load.sh
init_load_backend() {
    case "$INIT_BACKEND" in
        systemd) . .../init/systemd.sh ;;
        openrc)  . .../init/openrc.sh ;;
        ...
    esac
}
```

Services collector calls `init_*` only.

---

## 3. Package manager backends

**Location:** `installer/lib/package/backends/`  
**Selected variable:** `PKG_MANAGER` ∈ `apt|dnf|yum|zypper|pacman|apk`

### 3.1 Interface

```sh
pkg_backend_name                    # Prints manager id
pkg_installed <package>             # Exit 0 if installed
pkg_install <package> ...           # Install packages
pkg_remove <package> ...            # Remove packages
pkg_update                          # Refresh index
pkg_version <package>               # Print installed version
pkg_search <pattern>                # Optional; exit 0 if found

# Capability flags (set at detect time):
# INST_PKG_CAP_INSTALL, INST_PKG_CAP_REMOVE, INST_PKG_CAP_UPDATE,
# INST_PKG_CAP_QUERY, INST_PKG_CAP_SEARCH
```

Package manager backends are installer-only. Runtime components must never install, remove, update, or query packages.

### 3.2 Backend summary

| Backend | Distros | Install command |
|---------|---------|-----------------|
| **apt** | Debian, Ubuntu, Raspbian | `apt-get install -y` |
| **dnf** | Fedora, RHEL 8+ | `dnf install -y` |
| **yum** | RHEL 7, CentOS 7 | `yum install -y` |
| **zypper** | openSUSE, SLES | `zypper install -y` |
| **pacman** | Arch, Manjaro | `pacman -S --noconfirm` |
| **apk** | Alpine | `apk add` |

### 3.3 Dependency mapping

`package/dependencies.sh` maps abstract needs to package names:

```sh
dependency_packages() {
    # $1 = webserver name
    # Prints: lighttpd curl ...
}
```

Backend file translates if naming differs (e.g., `apache2` vs `httpd`).

### 3.4 Dispatch

```sh
# package/core.sh
pkg_installed() { "_pkg_${PKG_MANAGER}_installed" "$@"; }
pkg_install()   { "_pkg_${PKG_MANAGER}_install" "$@"; }
```

---

## 4. Web server backends

**Location:** `installer/lib/webserver/backends/`  
**Selected variable:** `SELECTED_WS` ∈ `lighttpd|nginx|apache|caddy`

### 4.1 Interface

```sh
backend_name                       # Prints server id
backend_install                    # Ensure packages installed
backend_prepare                    # Resolve WEB_USER, CGI paths
backend_enable_modules             # Enable required modules
backend_configure                  # Render + install configs
backend_verify_infrastructure      # Pre-reload CGI checks
backend_pre_reload                 # Auth module prep
backend_reload                     # Reload or restart service
backend_post_reload                # Wait for readiness
backend_validator_hint             # Print native test command
backend_dry_run_configs            # Print planned config paths
backend_uninstall_configs          # Remove snippets (uninstall)
```

All web server layout differences (Debian, Red Hat, SUSE, etc.) remain encapsulated within backend implementations. Shared installer workflow must remain web-server agnostic.

### 4.2 Backend summary

| Backend | Config roots | Validator |
|---------|--------------|-----------|
| **lighttpd** | `/etc/lighttpd/conf-available/` | `lighttpd -tt -f ...` |
| **nginx** | `/etc/nginx/snippets/` | `nginx -t` |
| **apache** | `conf-available` or `conf.d` | `apachectl configtest` / `httpd -t` |
| **caddy** | `/etc/caddy/Caddyfile.d/` | `caddy validate` |

### 4.3 Runtime detection (read-only)

**Location:** `runtime/lib/web/detect.sh`

```sh
web_detect_server     # Sets GLINT_WEB_SERVER
web_server_running    # Exit 0 if process active
```

Uses `HAS_LIGHTTPD`, `HAS_NGINX`, etc. from capabilities. Does not implement `backend_configure`.

---

## 5. Security backends

### 5.1 Runtime (read-only)

**Location:** `runtime/lib/security/`

Runtime security modules are strictly read-only. They report security state but never modify SELinux, AppArmor, policies, labels, or mandatory access control configuration.

| Backend | Module | Key functions |
|---------|--------|---------------|
| **none** | (implicit) | Always available |
| **selinux** | `selinux.sh` | `selinux_mode`, `selinux_policy_installed`, … |
| **apparmor** | `apparmor.sh` | `apparmor_enabled`, `apparmor_profile_loaded`, … |

Runtime selects based on `HAS_SELINUX` / `HAS_APPARMOR`. No `security_backend` dispatch needed — both may be queried.

### 5.2 Installer (configure)

**Location:** `installer/lib/security/`

| Backend | Module | Key functions |
|---------|--------|---------------|
| **selinux** | `selinux.sh` | `selinux_install_policy`, `selinux_configure_contexts` |
| **apparmor** | `apparmor.sh` | `apparmor_install_profile`, `apparmor_reload` |

Installer runs configuration when:

```sh
platform_selinux_present && [ "$(platform_selinux_mode)" = Enforcing ]
# or
platform_apparmor_enabled
```

---

## 6. Platform / OS family detection

**Location:** `shared/platform/detect.sh`

Not a "backend" with dispatch, but a shared detector used by both products:

```sh
platform_detect_os              # OS_NAME, OS_ID, OS_FAMILY
platform_detect_architecture    # INST_ARCH normalized
platform_detect_init_system     # INIT_BACKEND
platform_detect_package_manager # PKG_MANAGER
platform_os_family              # debian|redhat|suse|arch|alpine|gentoo|void|nixos|unknown
```

### Linux family overview

| Family | Default PM | Init (typical) | Tier |
|--------|------------|----------------|------|
| debian | apt | systemd | Official |
| redhat | dnf/yum | systemd | Community |
| suse | zypper | systemd | Community |
| arch | pacman | systemd | Experimental |
| alpine | apk | openrc | Community |
| gentoo | portage* | openrc | Best effort |
| void | xbps* | runit | Best effort |
| nixos | nix* | systemd | Best effort |

Linux family detection provides defaults only. Final backend selection is always capability-driven and may differ depending on the target environment.

\*Manual install path; package backend may be absent.

---

## 7. Architecture normalization

**Location:** `shared/platform/arch.sh`

| `uname -m` | Normalized | Bits |
|------------|------------|------|
| i386, i686 | x86 | 32 |
| x86_64, amd64 | x86_64 | 64 |
| armv7l, armv7 | armv7 | 32 |
| aarch64, arm64 | arm64 | 64 |
| riscv64 | riscv64 | 64 |
| riscv32 | riscv32 | 32 |

Collectors use `platform_arch_*` helpers — never raw `uname -m`.

---

## 8. Adding a new backend

New platform support must preserve existing public interfaces. Adding a backend must never require modifications to runtime collectors, dashboard rendering, or shared workflow logic.

### Init

1. Create `runtime/lib/platform/init/<name>.sh`
2. Implement all `init_*` functions
3. Add detection branch in `shared/platform/detect.sh`
4. Add tests in `tests/runtime/test_init_<name>.sh`

### Package manager

1. Create `installer/lib/package/backends/<name>.sh`
2. Implement `_pkg_<name>_*` functions
3. Wire detection in `shared/platform/detect.sh`
4. Add dependency names in `package/dependencies.sh`
5. Add tests in `tests/installer/test_pkg_<name>.sh`

### Web server

1. Create `installer/lib/webserver/backends/<name>.sh`
2. Implement all `backend_*` functions
3. Add templates under `installer/templates/<name>/`
4. Wire `webserver/core.sh` dispatch + `wizard/cli.sh` `--webserver` choice
5. Add runtime `HAS_<NAME>` to capabilities probe
6. Add tests for template render + validator hint

---

## 9. Error handling conventions

| Context | On failure |
|---------|------------|
| Runtime init backend | `init_unit_status` → `unknown`; health → `unavailable` |
| Runtime capability missing | Skip optional tool path; use /proc fallback |
| Installer pkg_install | Log error, set `INST_FAILURE_REASON`, exit non-zero |
| Installer backend_configure | Rollback config, exit non-zero |
| Installer validation warn | Continue unless `--strict` |
| Runtime backend unavailable | Report `unsupported` or `permission_denied` through Runtime State; continue rendering |

---

## 10. Acceptance criteria

- [ ] Grep for `systemctl` outside `init/systemd.sh` + tests → zero in collectors
- [ ] Grep for `apt-get` outside `package/backends/apt.sh` → zero
- [ ] Grep for `lighttpd` config writes outside `webserver/backends/lighttpd.sh` → zero
- [ ] All five init backends have fixture tests
- [ ] All six package backends have mock install tests
- [ ] Caddy backend completes `backend_*` cycle in dry-run fixture
- [ ] Runtime never branches on Linux distribution names.
- [ ] Runtime consumes backend interfaces only.
- [ ] Installer remains capability-driven across supported Linux families.
- [ ] Backend implementations encapsulate distribution-specific filesystem layouts.
- [ ] Runtime and installer remain isolated from backend implementation details except through documented interfaces.

---

## Related Documents

- ARCHITECTURE.md
- RUNTIME.md
- INSTALLER.md
- RUNTIME_CONTRACTS.md
- SELINUX_RUNTIME_VALIDATION.md
- SUPPORTED_PLATFORMS.md

These documents together define the stable v1.0 architecture and backend contracts.
