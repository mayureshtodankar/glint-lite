# Glint Lite Command Dependencies

Runtime command inventory for collectors, platform helpers, and diagnostics.
Installer-only commands are listed separately at the end.

Legend:

| Column | Meaning |
|--------|---------|
| **Required** | Expected on all supported platforms; collector degrades if missing |
| **Optional** | Improves fidelity; graceful fallback exists |
| **SELinux** | Typical TE impact under `glint_lite` policy |
| **Portability** | Notes for Debian, RHEL family, SUSE |

Platform wrappers live in `lib/platform/commands.sh`. Capability probes are cached
once per request in `lib/platform/capabilities.sh`.

## Core POSIX utilities

| Executable | Module / function | Required | POSIX alt | Shell alt | SELinux | Portability |
|------------|-------------------|----------|-----------|-----------|---------|-------------|
| `awk` | storage, network, cpu, memory, system, services, common | Yes | None | Limited | `bin_t` execute | Universal |
| `sed` | common, logs, network, storage | Yes | None | Parameter expansion only | `bin_t` execute | Universal |
| `grep` | services, selinux, logs | Yes | `awk` | `case` patterns | `bin_t` execute | Universal |
| `cut` | network, system, common | Yes | `awk` | `${var#pattern}` | `bin_t` execute | Universal |
| `tr` | common, logs, detect | Yes | `sed` | None | `bin_t` execute | Universal |
| `sort` | services | Yes | `awk` sort | None | `bin_t` execute | Universal |
| `head` / `tail` | logs, glintctl doctor | Optional | `awk` NR limits | None | `bin_t` execute | Universal |
| `date` | common, logs, health banner | Yes | None | None | `bin_t` execute | Universal |
| `cat` | memory, logs, safe_read | Yes | `read` builtin | None | `bin_t` or direct read | Universal |
| `mkdir` / `rm` / `mv` | common cache, logs | Yes | None | None | file create via `httpd_sys_rw_content_t` | Universal |

**Recommendation:** Keep using `awk`/`sed` for parsing. No change needed.

## System metadata

| Executable | Module / function | Required | POSIX alt | Shell alt | SELinux | Portability |
|------------|-------------------|----------|-----------|-----------|---------|-------------|
| `uname` | `platform_uname`, system, cpu, detect | Yes | `/proc` partial | None | `bin_t` execute | Universal |
| `hostname` | `platform_hostname`, `get_hostname` | Optional | `/etc/hostname`, `hostname -f` via uname | None | `bin_t` execute | Usually present |
| `uptime` | **Not used** | — | `/proc/uptime` + `awk` | None | `proc_t` read | Preferred approach |

**Recommendation:** Continue reading uptime from `/proc/uptime` (no `uptime` binary).

## Storage collector

| Executable | Module / function | Required | POSIX alt | Shell alt | SELinux | Portability |
|------------|-------------------|----------|-----------|-----------|---------|-------------|
| `df` | `platform_df`, `_storage_df_line` | Yes | None for use % | None | `bin_t` execute; per-mount only | Universal |
| `mount` | **Not used** | — | `/proc/mounts` | None | Avoided intentionally | Preferred |

Filtering uses `lib/platform/filesystem.sh` (`is_pseudo_filesystem`, `should_skip_mount`).

**Recommendation:** Never call bulk `df` without mount filtering. Do not invoke `mount`.

## Network collector

| Executable | Module / function | Required | POSIX alt | Shell alt | SELinux | Portability |
|------------|-------------------|----------|-----------|-----------|---------|-------------|
| `ip` | `platform_ip`, primary path | Optional* | `/proc/net/*`, sysfs | None | `bin_t` execute; avoids `proc_net_t` | iproute2 everywhere modern |
| `ifconfig` | `platform_ifconfig` | Optional | `ip` | None | `bin_t` execute | Legacy fallback |
| `ethtool` | `platform_ethtool`, link speed | Optional | sysfs speed | None | `bin_t` execute | Common on servers |
| `iw` | `platform_iw`, Wi-Fi RSSI | Optional | `/proc/net/wireless` | None | `bin_t` execute | Wireless only |

\*Strongly expected on enterprise Linux; without `ip`, sysfs/`/proc/net` fallbacks may generate AVCs under minimal policy.

**Recommendation:** Prefer `ip` → `ethtool`/`iw` → filtered sysfs/`/proc/net` only when `ip` absent.

## Services / init

| Executable | Module / function | Required | POSIX alt | Shell alt | SELinux | Portability |
|------------|-------------------|----------|-----------|-----------|---------|-------------|
| `systemctl` | `platform_systemctl`, systemd backend | Optional | sysv/openrc paths | None | `bin_t` execute | systemd distros |
| `rc-service` / `rc-status` | openrc backend | Optional | sysv | None | `bin_t` execute | Alpine, Gentoo |
| `/etc/init.d/*` | sysv backend | Optional | None | None | script exec | Debian, older RHEL |

Capability flag: `platform_has_systemd` (cached).

## CPU / temperature (optional probes)

| Executable | Module / function | Required | POSIX alt | Shell alt | SELinux | Portability |
|------------|-------------------|----------|-----------|-----------|---------|-------------|
| `lscpu` | cpu model/cores | Optional | `/proc/cpuinfo` | None | `bin_t` execute | Most Linux |
| `sensors` | lm-sensors temp | Optional | thermal sysfs | None | sysfs (often allowed) | Workstations |
| `vcgencmd` | Raspberry Pi temp | Optional | None | None | `bin_t` execute | Pi only |

## SELinux diagnostics

| Executable | Module / function | Required | POSIX alt | Shell alt | SELinux | Portability |
|------------|-------------------|----------|-----------|-----------|---------|-------------|
| `getenforce` | `selinux_glint_mode`, doctor | Optional | `/sys/fs/selinux/enforce` | None | N/A (diagnostic) | SELinux distros |
| `semodule` | policy install/verify | Optional | None | None | root only | RHEL, SUSE |
| `semanage` | fcontext mappings | Optional | None | None | root only | RHEL, SUSE |
| `restorecon` | label application | Optional | None | None | root only | RHEL, SUSE |
| `ausearch` | AVC audit helper | Optional | `grep audit.log` | None | root often | Enterprise |
| `ls -Z` | label verification | Optional | None | None | diagnostic | SELinux distros |

## HTTP / glintctl only (not CGI collectors)

| Executable | Used by | Notes |
|------------|---------|-------|
| `curl` / `wget` | glintctl test, services probe | Optional |
| `htpasswd` / `openssl` | glintctl auth | Installer/auth only |
| `tar` | glintctl backup | CLI only |
| `reboot` / `shutdown` | glintctl power | Privileged CLI |

## Debug diagnostics

Set `DEBUG=1` or `GLINT_DEBUG=1` to emit collector skip messages to stderr.
Debug output never affects API JSON or dashboard HTML.

## Centralization map

| Concern | Location |
|---------|----------|
| Command wrappers | `lib/platform/commands.sh` |
| Capability cache | `lib/platform/capabilities.sh` |
| Safe execution | `lib/platform/safe.sh` |
| Filesystem filters | `lib/platform/filesystem.sh` |
| AVC classification | `tools/selinux/avc-audit.sh` |

## Installer-only commands (not runtime CGI)

Package managers (`apt-get`, `dnf`, `zypper`, …), web server tooling (`a2enmod`,
`lighty-enable-mod`), `journalctl`, `firewall-cmd`, `SUSEConnect`, etc. are used
only by `installer/` and do not affect collector SELinux posture.

## Simplification recommendations

1. **Keep** `/proc` reads for CPU, memory, mounts — required; covered by `proc_t`.
2. **Keep** `ip` as primary network interface — avoids `proc_net_t`/`sysfs_t` policy.
3. **Do not** add `mount` or bulk `df` — storage filtering depends on `/proc/mounts`.
4. **Use** `platform_*` wrappers in new collector code — never raw `command -v` in hot paths.
5. **Use** `audit2allow` only for investigation; merge minimal rules into `glint-lite.te`.
