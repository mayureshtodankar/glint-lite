# Installation Guide

Glint Lite installs via the installer subsystem under `installer/`. The root `install.sh` is a compatibility wrapper that runs `installer/install.sh`.

The installer is a POSIX shell framework that detects your environment, installs dependencies when possible, and configures your web server from templates under `installer/templates/`.

## Quick start

```sh
sudo sh install.sh
```

Or directly:

```sh
sudo sh installer/install.sh
```

Non-interactive:

```sh
sudo sh install.sh --yes --webserver lighttpd
```

Dry run (no system changes):

```sh
sudo sh install.sh --dry-run
```

## Project layout

| Path | Purpose |
|------|---------|
| `runtime/` | Runtime application (CGI, dashboard, API, glintctl, collectors) |
| `installer/` | Installer, upgrade, repair, and uninstall framework |
| `shared/` | Shared platform, filesystem, logging, and shell helper libraries |
| `docs/` | Project and architecture documentation |
| `tests/` | Runtime, installer, integration, and release validation tests |
| `tools/` | Development, audit, packaging, and release utilities |
| `extras/` | Optional integrations and platform-specific resources |

## Installer flow

1. **Environment checks** — root, POSIX shell, `/proc`, architecture
2. **System detection** — OS, init system, package manager capabilities
3. **Existing installation** — repair, upgrade, reconfigure, or fresh install
4. **Web server selection** — Lighttpd (recommended), Nginx, or Apache
5. **Dependency installation** — APT, APK, DNF, YUM, Pacman, Zypper
6. **Application deployment** — files to `/opt/glint-lite` (default)
7. **Web server configuration** — validated before activation
8. **Verification** — validates files, runtime bootstrap, CGI execution, web server integration, HTTP access, authentication, and configuration integrity
9. **Post-install validation** — confirms dashboard accessibility and runtime readiness before completion

## Supported distributions

| Tier | Linux Families | Package Managers |
|------|----------------|------------------|
| Tier 1 | Debian Family (Debian, Ubuntu, Raspberry Pi OS, Linux Mint, Pop!_OS) | APT |
| Tier 1 | Red Hat Family (RHEL, Rocky, AlmaLinux, Fedora, Oracle Linux) | DNF / YUM |
| Tier 1 | SUSE Family (openSUSE Leap, openSUSE Tumbleweed, SLES) | Zypper |
| Tier 1 | Arch Family (Arch Linux, EndeavourOS, Manjaro) | Pacman |
| Tier 1 | Alpine Linux | APK |
| Best Effort | Gentoo, Void Linux, NixOS | Native package managers |

Glint Lite uses capability detection rather than distribution version checks. Installer behaviour is determined by available system capabilities, allowing backward compatibility while targeting current stable Linux releases.

## Options

| Option | Description |
|--------|-------------|
| `--yes` | Non-interactive; defaults for prompts |
| `--dry-run` | Detect and report actions without changing the system |
| `--webserver lighttpd\|nginx\|apache` | Preselect web server |
| `--auth` | Enable HTTP Basic Authentication |
| `--lan-only` | Restrict access to private networks |
| `--repair` | Upgrade or repair an existing installation |
| `--reconfigure` | Change auth, LAN-only, or web server without reinstalling app files |
| `--fresh` | Remove existing installation, then install cleanly |

## Logs

Installer actions are logged to:

- `/var/log/glint-lite-install.log` (when running as root)
- `/tmp/glint-install.log` (fallback)

Application runtime events are recorded in the runtime log under the installation directory (default: /opt/glint-lite/data/glint.log).

## Exit codes

| Code | Meaning |
|------|---------|
| 0 | Success |
| 1 | Completed with verification warnings |
| 2 | Configuration or installation failure |

## Uninstallation

See [Uninstallation](uninstallation.md).

## Next Steps

After installation:

1. Open the Glint Lite dashboard in your browser.
2. Log in if HTTP authentication is enabled.
3. Run `glintctl doctor` to validate the runtime environment.
4. Review `glint-lite.conf` if further customization is required.
5. Refer to `docs/ARCHITECTURE.md`, `docs/RUNTIME.md`, and `docs/INSTALLER.md` for advanced configuration and deployment guidance.