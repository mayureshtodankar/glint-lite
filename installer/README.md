# Glint Lite Installer — Contributor Guide

This document is for developers working on the installer. End users should follow [docs/installation.md](../docs/installation.md).

## Installer architecture

The installer is a POSIX `sh` framework, fully separated from runtime code:

| Path | Role |
|------|------|
| `lib/` (repo root) | Runtime libraries (CGI, dashboard, glintctl) |
| `lib/platform.sh` | **Shared** platform detection & compatibility (runtime + installer) |
| `installer/` | Install-time only |
| `tools/` | Developer utilities (audit, etc.) |

**Rule:** Runtime must never source anything under `installer/`. The installer may source `lib/platform.sh`.

```
glintctl ──► lib/platform.sh
installer ──► lib/platform.sh
              installer/lib/core|system|workflow|web
```

## Phase execution order

`installer/install.sh` is a thin orchestrator (~60 lines):

1. `parse_args` / `print_banner` / `require_root`
2. `run_preflight` — environment checks, detection, support tier
3. `run_detection` — OS, init, package manager
4. `run_install_mode` — existing install / repair / upgrade / reconfigure / fresh
5. `run_webserver_select` — detect or install web server backend
6. **Dry-run exit** (if `--dry-run`)
7. `run_dependencies` — install packages
8. `run_installation` — copy application files, glintctl
9. `run_configuration` — modules + render templates
10. `run_reload` — reload service, wait for readiness, audit
11. `run_verification` — linear verification pipeline
12. `run_summary` — final report and exit code

## Library layout

```
installer/lib/
├── core/
│   ├── loader.sh      # Single entry: sources everything once
│   ├── common.sh      # Install modes, banners, preflight, uninstall helpers
│   └── cli.sh         # Argument parsing and help
├── system/
│   ├── platform.sh    # Central detect_* API (wraps lib/platform.sh)
│   ├── packages.sh    # Package manager abstraction
│   └── files.sh       # Application file install
├── workflow/
│   ├── phases.sh      # Phase implementations
│   ├── reinstall.sh   # Existing-install modes
│   ├── verify.sh      # Verification pipeline
│   └── summary.sh     # Final report
└── web/
    ├── webserver.sh   # Shared helpers + backend_* API
    ├── auth.sh        # HTTP authentication / htpasswd
    └── backends/
        ├── lighttpd.sh
        ├── nginx.sh
        └── apache.sh
```

Templates live in `installer/templates/{lighttpd,nginx,apache}/`.
Application defaults live in `config/glint-lite.conf`.

## Backend API

`install.sh` never branches on web server type. Phases call:

| Function | Purpose |
|----------|---------|
| `backend_install` | Ensure packages are present |
| `backend_prepare` | Web user, CGI paths |
| `backend_enable_modules` | Enable required modules |
| `backend_configure` | Render and install configuration |
| `backend_verify_infrastructure` | Pre-reload CGI checks |
| `backend_pre_reload` | Auth module prep |
| `backend_reload` | Reload or restart |
| `backend_post_reload` | Readiness wait + effective-config audit |
| `backend_validator_hint` | Native validation command hint |
| `backend_dry_run_configs` | Dry-run config plan |

## Platform API

Central detection (implementations in `lib/platform.sh`, installer wrappers in `system/platform.sh`):

| Function | Sets |
|----------|------|
| `platform_detect_os` / `detect_os` | `OS_NAME`, `OS_ID`, `INST_COMPAT_TIER` |
| `platform_detect_architecture` / `detect_architecture` | `INST_ARCH` |
| `platform_detect_init_system` / `detect_init` | `INIT_SYSTEM` |
| `platform_detect_package_manager` / `detect_pkg_manager` | `PKG_MANAGER`, capabilities |
| `platform_detect_webserver` / `detect_webserver` | `INST_WS_LIST` |
| `platform_detect_distribution` / `detect_distribution` | OS identity |
| `detect_distribution_family` | Compatibility tier |
| `platform_detect_all` | Full detection suite |

Installer UI wrappers (`detect_os`, `detect_init`, `detect_pkg_manager`) print status lines. Prefer `platform_detect_*` for silent detection.

Do not reimplement OS/init/package/web-server detection in other modules.

## Supported operating systems

| Tier | Distributions |
|------|---------------|
| Official | Debian, Ubuntu, Raspberry Pi OS, DietPi, Armbian |
| Community | Alpine, Rocky, AlmaLinux, RHEL, Fedora, SUSE |
| Experimental | Arch, Manjaro |

## Supported package managers

APT, APK, DNF, YUM, Pacman, Zypper — via `pkg_installed`, `pkg_install`, `pkg_remove`, `pkg_version`, `pkg_update`.

## Supported web servers

Lighttpd (recommended), Nginx, Apache (apache2 / httpd).

## Install modes

| Mode | CLI | Behaviour |
|------|-----|-----------|
| Fresh | (default) | New install |
| Repair | `--repair` | Reinstall app files; preserve config/logs/auth |
| Upgrade | (menu) | Same as repair when versions differ |
| Reconfigure | `--reconfigure` | Change auth / LAN-only / web server only |
| Fresh (clean) | `--fresh` | Uninstall fully, then install |
| Dry-run | `--dry-run` | Detect and print plan; no mutations |

## Reinstall detection

Detects existing install via install dir, glintctl, config, and web server snippets. Displays version, path, data, logs, web server, authentication, LAN-only, and glintctl status.

## Logging

Use installer UI helpers only:

```
▶ Phase name
  ✔ Success
  • Information
  ⚠ Warning
  ✖ Error
```

Functions: `section`, `success`, `info`, `warn`, `error`, `success_kv`, `log_msg`.

Do not use ad-hoc `echo` formatting in installer modules.

## Adding a new web server backend

1. Create `installer/lib/web/backends/<name>.sh`.
2. Implement `configure_<name>` and any helpers.
3. Add backend variables at the top of that file.
4. Wire `configure_selected_server` / `backend_*` cases in `web/webserver.sh`.
5. Add templates under `installer/templates/<name>/`.
6. Source the backend from `core/loader.sh`.
7. Extend package mapping in `system/packages.sh` if needed.

## Adding a new package manager

1. Extend `inst_pkg_probe_capabilities` and `inst_detect_pkg_manager_full` in `lib/platform.sh`.
2. Extend `pkg_installed`, `pkg_version`, `install_packages` (and remove/update) in `system/packages.sh`.
3. Add dependency package names for that manager in `dependency_packages`.
4. Update `inst_can_auto_install_deps` if auto-install is supported.

## Coding guidelines

- POSIX `sh` only (Dash / BusyBox compatible).
- No bashisms (`[[ ]]`, arrays, process substitution).
- No Python/Perl/Node in the installer path.
- One central loader (`core/loader.sh`); do not source libraries ad hoc.
- Backend-specific globals live in the backend file.
- Preserve behaviour: no silent changes to install results or CLI.
- Prefer extending existing helpers over copying logic.

## Validation

```sh
# Syntax
find installer lib/platform.sh -name '*.sh' -exec sh -n {} \;

# Audit
sh tools/audit/audit.sh --full

# Wrappers
sh install.sh --help
sh install.sh --version
sh installer/install.sh --help
```
