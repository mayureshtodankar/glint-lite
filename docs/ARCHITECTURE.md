# Glint Lite v1.0 — System Architecture

**Status:** Implementation reference (v1.0 released architecture)  
**Version:** 1.0.0  
**Supersedes:** v0.9 monolithic layout (`lib/`, root `installer/`)

---

## 1. Purpose

Glint Lite v1.0 separates **Runtime** and **Installer** into independent products that may share only generic helper libraries. This document defines the overall architecture, directory layout, dependency rules, and migration boundaries from v0.9.

> This document describes the finalized Glint Lite v1.0 architecture. It is the authoritative architectural reference for runtime, installer, shared libraries, backend abstractions, and deployment boundaries.

### Goals

- Runtime never knows about installation, package managers, or web server configuration.
- Installer never collects monitoring data or renders dashboards.
- Collectors are small, composable units with a uniform lifecycle.
- Platform, init, package manager, web server, and security concerns are expressed as backend interfaces — not scattered conditionals.
- One cache implementation, one trace implementation, one capability probe pass.
- **SELinux Enforcing is a first-class supported environment** — not a special case. See [SELINUX_RUNTIME_VALIDATION.md](SELINUX_RUNTIME_VALIDATION.md).

- Runtime State is the single source of truth for runtime information consumed by Dashboard, Diagnostics, About, API, and glintctl.
- Platform capability detection executes exactly once during runtime bootstrap.
- Runtime remains completely independent of installer implementation.

### Non-goals

- Dashboard visual redesign
- JSON schema changes
- REST API endpoint changes (unless strictly required for separation)
- New language runtimes (Python, Go, Rust, compiled components)
- Non-POSIX shell dependencies

---

## 2. Top-level layout

```
glint-lite-v1/
├── runtime/          # Monitoring product (dashboard, CGI, glintctl, collectors)
├── installer/        # Deployment product (install, upgrade, repair, uninstall)
├── shared/           # Generic helpers only (no business logic)
├── extras/           # Optional integrations (SELinux policy sources, etc.)
├── docs/             # Architecture and operational documentation
├── tests/            # runtime/, installer/, integration/
└── tools/            # Developer utilities (audit, benchmarks)
```

The repository structure reflects the separation of products introduced in v1.0. Runtime, installer, and shared components evolve independently while maintaining stable public interfaces.

The v0.9 tree is preserved unchanged in `../archive/glint-lite-v0.9-pre-refactor.zip`. All refactoring occurs only under `glint-lite-v1/`.

---

## 3. Product boundary

```
┌─────────────────────────────────────────────────────────────────┐
│                         glint-lite-v1                           │
├────────────────────────────┬────────────────────────────────────┤
│         RUNTIME            │           INSTALLER                │
│  dashboard, cgi, glintctl  │  install, upgrade, repair,         │
│  collectors, cache, health │  uninstall, validation,            │
│  render, api, security*    │  package, webserver, security†     │
├────────────────────────────┴────────────────────────────────────┤
│                         SHARED                                  │
│  filesystem, logging, platform-detect, shell helpers            │
└─────────────────────────────────────────────────────────────────┘

*  Runtime security = read-only status reporting (SELinux/AppArmor state)
†  Installer security = policy install, context configuration, validation
```

### Dependency rules

| From → To | Allowed | Notes |
|-----------|---------|-------|
| Runtime → Shared | Yes | Generic helpers only |
| Runtime → Installer | **Never** | No install paths, no package logic |
| Installer → Shared | Yes | Generic helpers only |
| Installer → Runtime | **Never** | Installer copies runtime files; does not source them |
| Shared → Runtime/Installer | **Never** | Shared is leaf layer |
| Runtime collectors → each other | Via health orchestrator only | No cross-collector business logic |

### v0.9 violations to eliminate

| Current (v0.9) | v1.0 resolution |
|----------------|-----------------|
| `lib/platform.sh` mixes runtime + installer UI/logging | Split: `shared/platform/detect.sh` + product-specific wrappers |
| `lib/selinux.sh` used by installer and runtime | Runtime: `runtime/lib/security/selinux.sh` (read-only). Installer: `installer/lib/security/selinux.sh` (configure) |
| `lib/platform/{nginx,apache,lighttpd}.sh` in runtime | Move web server **detection for runtime status** to `runtime/lib/web/`. Remove install/configure logic entirely from runtime |
| Installer sources `lib/selinux.sh` from runtime tree | Installer owns `installer/lib/security/`; no runtime imports |
| Monolithic `lib/*.sh` collectors | Split into `runtime/lib/collectors/<name>/{collect,cache,json,render}.sh` |

Runtime and installer communicate only through deployed files, configuration, and documented runtime contracts. Neither product may source or execute the other's business logic.

---

## 4. Runtime layout

```
runtime/
├── cgi/                    # CGI entry points (thin orchestrators)
│   ├── dashboard.sh
│   ├── diagnostics.sh
│   ├── about.sh
│   └── api/
│       ├── health.sh
│       ├── system.sh
│       ├── storage.sh
│       └── services.sh
├── glintctl                # CLI entry point
├── static/                 # CSS, JS, assets (unchanged appearance)
├── config/                 # Default glint-lite.conf template
├── data/                   # Runtime data dir (cache, logs) — structure only in repo
└── lib/
    ├── bootstrap/          # glint_init, GLINT_ROOT, config load
    ├── capabilities/       # One-shot HAS_* probe (run once per process)
    ├── platform/           # Arch, OS family, init backend, safe commands
    ├── collectors/
    │   ├── cpu/            # collect.sh, cache.sh, json.sh, render.sh
    │   ├── memory/
    │   ├── storage/
    │   ├── network/
    │   ├── services/
    │   ├── logs/
    │   └── health/         # Orchestrator + level computation
    ├── cache/              # Single cache implementation
    ├── render/             # HTML section builders, dashboard shell
    ├── api/                # JSON serializers (may delegate to collector json.sh)
    ├── security/           # Read-only SELinux/AppArmor status
    └── web/                # Runtime web-server presence detection (status only)
```

### Runtime entry flow

```
CGI / glintctl
    → bootstrap/init.sh       (set GLINT_ROOT, paths, load config)
    → capabilities/probe.sh   (run once: HAS_PROC, HAS_SYS, HAS_SYSTEMD, …)
    → platform/load.sh        (arch, OS family, init backend selection)
    → collector(s)            (collect → cache read/write → in-memory state)
    → render.sh or api/json   (HTML or JSON output)
```

The runtime bootstrap order is frozen for v1.0:

glint_init
→ glint_runtime_bootstrap
→ platform_load
→ platform_capabilities_init
→ cache initialization
→ collector orchestration
→ Runtime State update
→ HTML or JSON rendering

CGI scripts remain thin (~30 lines). They set `GLINT_ROOT`, source bootstrap, call one orchestrator function, and emit output.

---

## 5. Installer layout

```
installer/
├── install.sh              # Thin orchestrator
├── uninstall.sh
├── lib/
│   ├── wizard/             # Interactive prompts, banners, CLI UX
│   ├── validation/           # Pre/post install checks, config validation
│   ├── security/             # SELinux/AppArmor install + configure + validate
│   ├── package/              # Package manager backend interface
│   ├── webserver/            # Web server backend interface + templates
│   ├── filesystem/           # File copy, permissions, directory layout
│   ├── summary/              # Final report, exit codes
│   ├── repair/               # Repair mode workflow
│   ├── upgrade/              # Upgrade mode workflow
│   └── uninstall/            # Uninstall workflow
└── templates/                # lighttpd, nginx, apache, caddy configs
```

Installer phases (unchanged semantics from v0.9, reorganized modules):

1. Preflight → 2. Detection → 3. Install mode → 4. Web server select →  
5. Dependencies → 6. Installation → 7. Configuration → 8. Reload →  
9. Verification → 10. Summary

Installer workflows remain capability-driven. Distribution-specific behavior is implemented exclusively through backend modules and shared platform abstractions rather than workflow branching.

---

## 6. Shared layer

```
shared/
├── filesystem/     # Path helpers, safe mkdir, atomic write patterns
├── logging/        # Timestamp, log levels (no installer UI symbols here)
├── platform/       # OS/arch/init/pkg-manager **detection only** (no install actions)
└── shell/          # POSIX-safe string/escape helpers, command wrappers
```

Shared modules must pass this test: *Could another unrelated shell project use this file?* If not, it belongs in Runtime or Installer.

### What moves from v0.9 `lib/platform.sh`

| Function group | Destination |
|----------------|-------------|
| `inst_detect_architecture`, OS ID parsing | `shared/platform/detect.sh` |
| `inst_log_*`, colored UI output | `installer/lib/wizard/ui.sh` |
| `platform_df`, `platform_network_use_ip` | `runtime/lib/platform/commands.sh` |
| Package manager probe (`inst_detect_pkg_manager_full`) | `shared/platform/pkg-detect.sh` + `installer/lib/package/` |
| Web server detection for install | `installer/lib/webserver/detect.sh` |
| Web server presence for runtime status | `runtime/lib/web/detect.sh` |

---

## 7. Backend interfaces

All backend-specific code lives in dedicated modules. No `case "$PKG_MANAGER"` inside collector or render code.

### 7.1 Init backends (`runtime/lib/platform/init/`)

| Backend | File | Interface |
|---------|------|-----------|
| systemd | `systemd.sh` | `init_list_units`, `init_unit_status`, `init_is_active` |
| openrc | `openrc.sh` | same |
| sysv | `sysv.sh` | same |
| runit | `runit.sh` | same |
| s6 | `s6.sh` | same |

Selected at platform load time via `INIT_BACKEND`. Collectors call `init_unit_status` — never `systemctl` directly.

### 7.2 Package manager backends (`installer/lib/package/backends/`)

| Backend | File |
|---------|------|
| apt | `apt.sh` |
| dnf | `dnf.sh` |
| yum | `yum.sh` |
| zypper | `zypper.sh` |
| pacman | `pacman.sh` |
| apk | `apk.sh` |

Interface: `pkg_installed`, `pkg_install`, `pkg_remove`, `pkg_update`, `pkg_version`.

### 7.3 Web server backends (`installer/lib/webserver/backends/`)

| Backend | File |
|---------|------|
| lighttpd | `lighttpd.sh` |
| nginx | `nginx.sh` |
| apache | `apache.sh` |
| caddy | `caddy.sh` (new) |

Interface (preserved from v0.9): `backend_install`, `backend_prepare`, `backend_enable_modules`, `backend_configure`, `backend_verify_infrastructure`, `backend_pre_reload`, `backend_reload`, `backend_post_reload`, `backend_validator_hint`, `backend_dry_run_configs`.

Runtime `web/` module only reports which server is running — it does not configure anything.

### 7.4 Security backends

| Layer | Module | Responsibility |
|-------|--------|----------------|
| Installer | `installer/lib/security/selinux.sh` | Install policy, set contexts, validate |
| Installer | `installer/lib/security/apparmor.sh` | Install profile, reload, validate |
| Runtime | `runtime/lib/security/selinux.sh` | Report mode, policy presence, monitoring impact |
| Runtime | `runtime/lib/security/apparmor.sh` | Report profile load state |

---

## 8. Capability layer

Run once per process in `runtime/lib/capabilities/probe.sh`:

```
HAS_PROC HAS_SYS HAS_SYSTEMD HAS_IP HAS_FINDMNT HAS_ETHTOOL HAS_WIFI
HAS_SELINUX HAS_APPARMOR HAS_CADDY HAS_NGINX HAS_LIGHTTPD HAS_APACHE
```

Produced by `capabilities/probe.sh`, consumed via `capabilities/has.sh HAS_<NAME>`. Collectors **must not** re-probe; they query cached flags.

Priority order for data sources (enforced in platform/commands.sh):

```
/proc → /sys → POSIX commands → Linux utilities → optional tools
```

Capability information is cached for the lifetime of the runtime process. Collectors, renderers, APIs, and diagnostics consume the cached capability state rather than executing repeated system probes.

---

## 9. Health engine (v1.0 levels)

Replace v0.9 levels:

| v0.9 | v1.0 | Meaning |
|------|------|---------|
| ok | **healthy** | Within thresholds |
| warning | **warning** | Elevated but operational |
| critical | **critical** | Requires attention |
| offline | **unavailable** | Resource genuinely unreachable (network down) |
| unavailable | **unsupported** | Platform lacks capability for this metric |
| (unknown treated as offline) | **unavailable** | Data could not be collected — not "offline" |

JSON output continues to expose lowercase string values. The rename is semantic: unknown data is never reported as offline/unavailable interchangeably.

Health computation is isolated from data collection. Collector failures are classified and reported without preventing other collectors or page rendering from completing.

---

## 10. Cross-cutting concerns

### Cache

Single implementation: `runtime/lib/cache/`. Every collector uses `COLLECTOR_VERSION` from `runtime/lib/bootstrap/version.sh`. No per-collector hardcoded cache versions.

### Trace

`GLINT_TRACE=1` → `runtime/lib/bootstrap/trace.sh`. Collectors call `glint_trace "<collector>" "<message>"`. No collector-local debug flags.

### Configuration

Runtime reads `config/glint-lite.conf` (installed copy). Installer writes it during configuration phase. Schema unchanged from v0.9.

---

## 11. Installed layout on target system

Unchanged from v0.9 for compatibility:

```
/opt/glint-lite/
├── cgi-bin/          # Deployed from runtime/cgi/
├── lib/              # Deployed from runtime/lib/
├── static/
├── config/
├── data/
└── glintctl
```

The installer copies from `runtime/` subtree; internal v1.0 source paths differ but the installed tree remains familiar to operators and existing docs.

Although the source tree was reorganized for v1.0, the installed runtime layout intentionally remains stable to preserve compatibility with existing deployments, operational procedures, and documentation.

---

## 12. Migration map (v0.9 → v1.0 source)

| v0.9 path | v1.0 path |
|-----------|-----------|
| `lib/common.sh` | `runtime/lib/bootstrap/` + `shared/shell/` |
| `lib/cpu.sh` | `runtime/lib/collectors/cpu/*.sh` |
| `lib/memory.sh` | `runtime/lib/collectors/memory/*.sh` |
| `lib/storage.sh` | `runtime/lib/collectors/storage/*.sh` |
| `lib/network.sh` | `runtime/lib/collectors/network/*.sh` |
| `lib/services.sh` | `runtime/lib/collectors/services/*.sh` |
| `lib/logs.sh` | `runtime/lib/collectors/logs/*.sh` |
| `lib/health.sh` | `runtime/lib/collectors/health/*.sh` |
| `lib/system.sh` | `runtime/lib/collectors/system/` (new, extracted from health) |
| `lib/platform/*` | `runtime/lib/platform/` + `shared/platform/` |
| `lib/selinux.sh` | Split: runtime + installer security modules |
| `cgi-bin/*` | `runtime/cgi/*` |
| `glintctl` | `runtime/glintctl` |
| `installer/*` | `installer/` (reorganized lib/) |
| `static/` | `runtime/static/` |
| `config/` | `runtime/config/` |
| `tests/test_*.sh` | `tests/runtime/` |
| (new) | `tests/installer/`, `tests/integration/` |

---

## 13. Release Status

- Glint Lite v1.0 architecture is implemented and frozen.
- Runtime, installer, and shared layer separation is complete.
- Backend abstractions are established for package managers, web servers, init systems, and security frameworks.
- Runtime Contracts define stable interfaces for future releases.
- Future development should preserve backward compatibility and avoid architectural changes outside major releases.

---

## 14. Verification checklist

- [ ] No file under `runtime/` references `installer/`
- [ ] No file under `installer/` sources runtime collectors or health logic
- [ ] `shared/` contains no collector, dashboard, or install workflow logic
- [ ] All collectors use `COLLECTOR_VERSION` for cache read/write
- [ ] `GLINT_TRACE=1` produces diagnostics; no collector defines its own trace
- [ ] Health levels use v1.0 vocabulary internally; JSON backward-compatible
- [ ] Installed `/opt/glint-lite` layout matches v0.9
- [ ] Archive `archive/glint-lite-v0.9-pre-refactor.zip` untouched
- [ ] Runtime State is consumed consistently by Dashboard, Diagnostics, About, API, and glintctl.
- [ ] Capability detection executes once per runtime process.
- [ ] Installer remains capability-driven with no shared workflow distribution branching.
- [ ] Backend abstraction is preserved for package managers, web servers, init systems, and security frameworks.
- [ ] Runtime, installer, and shared layers remain isolated.

---

## 15. Related documents

- [RUNTIME.md](RUNTIME.md) — Collector lifecycle, cache, API, capabilities, health flow
- [INSTALLER.md](INSTALLER.md) — Installer phases, backend selection, security configuration
- [BACKENDS.md](BACKENDS.md) — Backend interface specifications
- [SECURITY.md](SECURITY.md) — SELinux/AppArmor split responsibilities
- [SELINUX_RUNTIME_VALIDATION.md](SELINUX_RUNTIME_VALIDATION.md) — **Mandatory** SELinux-aware runtime validation and acceptance criteria
- [ROADMAP.md](ROADMAP.md) — Active implementation roadmap (Direction B)
- [RUNTIME_CONTRACTS.md](RUNTIME_CONTRACTS.md) — **Frozen** runtime contracts (P0 gate)
- [TESTING.md](TESTING.md) — Test suite organization and CI strategy
- [PLATFORM_SUPPORT.md](PLATFORM_SUPPORT.md) — Supported CPU architectures, Linux families, web servers, package managers, init systems, and security backends.
