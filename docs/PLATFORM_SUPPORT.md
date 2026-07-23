# Glint Lite Supported Platforms

> **Note (v1.0):** Runtime and installer source live under `runtime/lib/platform/` and
> `installer/` respectively. Older path references such as top-level `lib/platform/`
> describe the installed layout after `install.sh`, not the development tree.

> **Status:** Implementation reference (v1.0 released architecture)
>
> This document is the authoritative source for supported CPU architectures, Linux families, init systems, package managers, web servers, and security backends. Other documentation should reference this document instead of duplicating support matrices.

| Category | Supported | Tier |
|----------|-----------|------|
| Debian Family | Debian, Ubuntu, Raspberry Pi OS, Linux Mint, Pop!_OS | Tier 1 |
| Red Hat Family | RHEL, Rocky Linux, AlmaLinux, Fedora, Oracle Linux | Tier 1 |
| SUSE Family | openSUSE Leap, openSUSE Tumbleweed, SLES | Tier 1 |
| Arch Family | Arch Linux, EndeavourOS, Manjaro | Tier 1 |
| Alpine Linux | Alpine | Tier 1 |
| Best Effort | Gentoo, Void Linux, NixOS | Best Effort |

## Supported CPU Architectures

| Architecture | Support |
|--------------|---------|
| x86 | Tier 1 |
| x86_64 | Tier 1 |
| ARMv7 | Tier 1 |
| ARM64 | Tier 1 |
| RISC-V 64 | Tier 2 |
| RISC-V 32 | Best Effort |

## Supported Init Systems

- systemd
- OpenRC
- SysV
- runit
- s6

## Supported Package Managers

- APT
- DNF
- YUM
- Zypper
- Pacman
- APK

## Supported Web Servers

- Apache HTTP Server
- Lighttpd
- Nginx
- Caddy

## Platform Philosophy

Glint Lite is capability-driven rather than distribution-version driven.

Platform detection provides defaults only.

Runtime, installer, and shared workflow code consume backend interfaces rather than branching on Linux distribution names.

New platform support must be added by implementing backend modules instead of modifying shared logic.

## Runtime architecture

```
runtime/lib/platform/
  load.sh       Loader entry point (called from glint_init)
  detect.sh     OS / package manager / support level
  cache.sh      Documented cache registry
  init.sh       init_detect, service_* dispatch
  systemd.sh    systemctl backend
  openrc.sh     rc-status / rc-service backend
  sysv.sh       /etc/init.d fallback
  webserver.sh  webserver_reload, webserver_configtest, ...
  apache.sh     Apache/httpd backend
  lighttpd.sh   Lighttpd backend
  nginx.sh      Nginx backend
```

Runtime components consume platform abstractions exclusively. Collectors, APIs, diagnostics, and dashboard rendering must never execute distribution-specific commands directly.

Collectors (`lib/services.sh`, `lib/cpu.sh`, etc.) call platform helpers instead of
distribution-specific commands.

## Service detection pipeline

```
init_list_running_units()     # platform/init.sh + backend
        ↓
lib/services.sh               # filter + status
        ↓
cache (svc_detected, svc_status_data + signature)
        ↓
cgi-bin/api/services.sh       # JSON API
        ↓
dashboard                     # HTML panel
```

Systemd backend command:

```sh
systemctl list-units --type=service --state=running --no-pager --no-legend
```

OpenRC backend:

```sh
rc-status -s
```

## Cache keys (services)

| Key | TTL | Producer | Consumer |
|-----|-----|----------|----------|
| `svc_detected` | 30s | `lib/services.sh` | `glintctl`, API, dashboard |
| `svc_status_data` | 30s | `lib/services.sh` | API, dashboard |
| `svc_status_data.sig` | 30s | `lib/services.sh` | internal invalidation |
| `systemd_show` | 30s | `lib/services.sh` | per-service status |
| `openrc_status` | 30s | `lib/platform/openrc.sh` | OpenRC status |

## Diagnostics

```sh
glintctl doctor --platform
```

Reports detected Linux family, CPU architecture, init system, package manager, web server backend, security backend, cache paths, runtime capabilities, backend availability, and service discovery status.

## Validation

The following validation is required for every supported Linux family:

- Installer completes successfully.
- Runtime bootstrap succeeds.
- Dashboard loads correctly.
- Diagnostics reports accurate platform information.
- Runtime State is populated correctly.
- API endpoints return valid responses.
- Service discovery matches the active init backend.
- Security backend reports the expected runtime state.

## Related Documents

- ARCHITECTURE.md
- INSTALLER.md
- RUNTIME.md
- BACKENDS.md
- RUNTIME_CONTRACTS.md
- SELINUX_RUNTIME_VALIDATION.md

This document is the single source of truth for platform support in Glint Lite v1.0.
