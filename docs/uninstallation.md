# Uninstallation

Remove Glint Lite with `uninstall.sh` (compatibility wrapper for `installer/uninstall.sh`):

```sh
sudo sh uninstall.sh
```

Or directly:

```sh
sudo sh installer/uninstall.sh
```

## Uninstallation Philosophy

The Glint Lite uninstaller is designed to be safe, deterministic, and idempotent.

- Running the uninstaller multiple times must never leave the system in an inconsistent state.
- Missing files or configuration are treated as already removed, not as fatal errors.
- Only Glint Lite resources are removed; third-party packages and unrelated web server configuration are preserved.

## Removal options

| Option | Interactive | CLI flag |
|--------|-------------|----------|
| Application only (keep config) | 1 | `--app-only` |
| Application + configuration | 2 | `--with-config` |
| Everything (cache, logs) | 3 | `--full` |
| Cancel | 4 | N/A |

Non-interactive full removal:

```sh
sudo sh uninstall.sh --yes
```

## What the Uninstaller Preserves

The uninstaller intentionally does **not** remove:

- Installed web server packages (Apache, Lighttpd, Nginx)
- Package manager dependencies
- SELinux or AppArmor framework packages
- System users and groups unrelated to Glint Lite
- Existing web server configuration unrelated to Glint Lite

## What is Removed

Depending on the selected mode, the uninstaller removes only Glint Lite managed resources:

- Runtime installation directory (default: `/opt/glint-lite`)
- Configuration files (when requested)
- Runtime cache and log files
- Managed web server integration
- CGI mappings and aliases created by the installer
- Authentication files created for Glint Lite
- `glintctl` command (if installed)

The uninstaller automatically discovers managed files using the installer path registry and backend abstractions rather than relying on distribution-specific paths.

## After Uninstallation

During cleanup, the uninstaller:

- Removes only Glint Lite managed integrations.
- Validates remaining web server configuration.
- Reloads affected web servers only when configuration remains valid.
- Leaves unrelated services and packages untouched.

After completion, it is recommended to verify that no Glint Lite resources remain by running the appropriate package, filesystem, or web server checks for your environment.

## Supported Platforms

The uninstaller supports the same platform matrix as the installer.

It uses capability detection and backend abstractions to support Debian, Red Hat, SUSE, Arch, Alpine, and other supported Linux families without relying on distribution-specific uninstall logic.
