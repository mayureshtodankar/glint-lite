# Glint Lite v1.0 — Runtime Design

> **Release Status:** This document describes the finalized Glint Lite v1.0 runtime architecture. It is the implementation reference for the runtime product and supersedes any earlier design drafts.

**Status:** Design contract (pre-implementation)  
**Companion:** [ARCHITECTURE.md](ARCHITECTURE.md)

This document specifies the runtime product: bootstrap, capabilities, collectors, cache, rendering, APIs, health engine, and trace diagnostics.

**Mandatory:** [SELINUX_RUNTIME_VALIDATION.md](SELINUX_RUNTIME_VALIDATION.md) — production environment assumptions, failure classification, and SELinux acceptance criteria apply to all runtime design and implementation.

**Active roadmap:** [ROADMAP.md](ROADMAP.md) — Direction B: finish runtime framework (P1) before collector migration (P4). Storage/Network/Services dashboard gap is a validation case, not the next patch target.

**Contracts (immutable):** [RUNTIME_CONTRACTS.md](RUNTIME_CONTRACTS.md) — lifecycle, state schema, status vocabulary, capabilities, logging, public API. **No P1.1 implementation until P0 accepted.**

---

## 1. Runtime scope

The runtime product is everything needed to **observe** a Linux host and **present** metrics after installation:

| In scope | Out of scope |
|----------|--------------|
| Dashboard (HTML) | Package installation |
| CGI + JSON API | Web server configuration |
| `glintctl` diagnostics | Installer prompts / wizard |
| Collectors + cache | SELinux policy installation |
| Health aggregation | AppArmor profile installation |
| Read-only security status | Upgrade/repair/uninstall workflows |

---

## 2. Process model

Glint Lite remains **CGI-driven** with no background daemon. Each HTTP request or CLI invocation:

1. Starts a fresh shell process
2. Bootstraps once using the frozen runtime lifecycle (glint_init → glint_runtime_bootstrap → platform_load → platform_capabilities_init → cache initialization).
3. Probes capabilities once (`capabilities_probe`)
4. Runs requested collector(s)
5. Emits output and exits

This preserves the v0.9 low-memory profile. No long-lived worker processes.

### 2.1 Production environment assumption

Do not assume development-on-root is representative of production. Default assumptions:

| Parameter | Value |
|-----------|-------|
| SELinux | Enforcing |
| Process user | Web server account (`www-data`, `apache`, `glint`) |
| Privileges | None (no root) |
| Execution | CGI under web server |

Collectors must tolerate restricted access to `/proc`, `/sys`, `/run`, `/etc`, systemd D-Bus, network utilities, and journal. See [SELINUX_RUNTIME_VALIDATION.md](SELINUX_RUNTIME_VALIDATION.md) §1.

---

## 3. Bootstrap (`runtime/lib/bootstrap/`)

### 3.1 Module files

| File | Responsibility |
|------|----------------|
| `init.sh` | `glint_init`, path setup, config load |
| `version.sh` | `GLINT_VERSION`, `COLLECTOR_VERSION` |
| `trace.sh` | `glint_trace`, `GLINT_TRACE` handling |
| `access.sh` | HTTP auth check, LAN-only (from config) |
| `perf.sh` | Optional section timing (`perf_record_section`) |

### 3.2 `glint_init` sequence

```
glint_init
├── Validate GLINT_ROOT
├── glint_runtime_bootstrap (idempotent)
│   ├── source capabilities/probe.sh (deferred until first need)
│   ├── source platform/load.sh → platform_load
│   ├── platform_capabilities_init
│   └── set GLINT_RUNTIME_BOOTSTRAPPED=1
├── Set GLINT_CONFIG, GLINT_DATA, GLINT_CACHE
├── Initialize cache and runtime state directories (best effort)
└── load_config (source glint-lite.conf with defaults)
```

`GLINT_ROOT` is set by CGI scripts and `glintctl` before any library is sourced. Installed CGI uses `@@GLINT_INSTALL_DIR@@` placeholder (unchanged).

### 3.3 Configuration defaults

Preserved from v0.9 `load_config()` in `lib/common.sh`:

- `REFRESH_INTERVAL`, `CACHE_TTL`, thresholds (`CPU_WARN`, `MEM_WARN`, etc.)
- `MONITOR_SERVICES`, `AUTO_DETECT_SERVICES`, `CRITICAL_SERVICES`
- `HTTP_AUTH`, `LAN_ONLY`, `POWER_ACTIONS`

No schema changes.

---

## 4. Capability layer (`runtime/lib/capabilities/`)

### 4.1 Design principle

Capabilities are probed **once** per process. Collectors query flags; they never call `command -v` for infrastructure that capabilities already cover.

Capability detection executes once per runtime process and becomes the single source of truth for runtime feature availability. Collectors must never re-probe capabilities independently.

### 4.2 Probe output

`capabilities_probe` sets:

| Variable | Probe method |
|----------|--------------|
| `HAS_PROC` | `[ -r /proc/stat ]` |
| `HAS_SYS` | `[ -d /sys/class ]` |
| `HAS_SYSTEMD` | `command -v systemctl` or `systemd_bin` helper |
| `HAS_IP` | `command -v ip` (+ SELinux-safe override via platform) |
| `HAS_FINDMNT` | `command -v findmnt` |
| `HAS_ETHTOOL` | `command -v ethtool` |
| `HAS_WIFI` | `command -v iw` |
| `HAS_SELINUX` | `getenforce` or `selinuxenabled` |
| `HAS_APPARMOR` | `[ -d /sys/kernel/security/apparmor ]` |
| `HAS_CADDY` | `command -v caddy` |
| `HAS_NGINX` | `command -v nginx` |
| `HAS_LIGHTTPD` | `command -v lighttpd` |
| `HAS_APACHE` | `command -v apache2` or `httpd` |

### 4.3 Public API

```sh
capabilities_probe          # Run once; no-op if GLINT_CAPABILITIES_READY=1
capabilities_has HAS_IP     # Returns 0/1
capabilities_bin HAS_IP     # Prints resolved binary path
```

### 4.4 Data source priority

Encapsulated in `runtime/lib/platform/commands.sh`:

```
1. /proc, /sys          — always preferred
2. POSIX utilities      — df, awk, sed, stat
3. Linux tools          — ip, ethtool, findmnt (only if HAS_*)
4. Optional / legacy    — ifconfig, iw (graceful absence)
```

Collectors must not invoke heavy commands when `/proc` or `/sys` already provides the data.

---

## 5. Platform layer (`runtime/lib/platform/`)

### 5.1 Responsibilities

- Normalize architecture (`x86`, `x86_64`, `armv7`, `arm64`, `riscv64`, `riscv32`)
- Detect Linux family (Debian, RedHat, SUSE, Arch, Alpine, Gentoo*, Void*, NixOS*)
- Select init backend (systemd, openrc, sysv, runit, s6)
- Provide safe command wrappers (`platform_df`, `platform_ip`, etc.)
- Filesystem filtering (`is_monitorable_filesystem`)
- Provide runtime abstraction independent of Linux distribution or web server implementation

\* Best-effort families use detection heuristics; unsupported features degrade to `unsupported` health level.

### 5.2 Architecture abstraction

Collectors **never** branch on `uname -m`. They call platform helpers:

```sh
platform_arch_bits        # 32 or 64
platform_arch_family      # x86, arm, riscv
platform_read_int /proc/stat 1  # arch-safe numeric read
```

### 5.3 Init backend selection

`platform_load` sets `INIT_BACKEND` and sources exactly one of:

```
platform/init/systemd.sh
platform/init/openrc.sh
platform/init/sysv.sh
platform/init/runit.sh
platform/init/s6.sh
```

### 5.4 Init interface (collectors use this)

| Function | Returns |
|----------|---------|
| `init_list_units [pattern]` | Unit names (newline-separated) |
| `init_unit_active <unit>` | 0 if active/running |
| `init_unit_status <unit>` | `running\|stopped\|failed\|unknown\|…` |
| `init_unit_exists <unit>` | 0 if unit file or script exists |

Services collector calls these exclusively — no direct `systemctl`, `rc-status`, or `/etc/init.d/` access outside init backends.

### 5.5 Runtime State Engine (P1.4)

**Status:** Implemented for v1.0 in accordance with [RUNTIME_CONTRACTS.md](RUNTIME_CONTRACTS.md).

Nine fields per domain (`STATUS`, `REASON`, `MESSAGE`, `BACKEND`, `UPDATED`, `CACHE`, `DURATION_MS`, `DATA`, `COLLECTOR_VERSION`). Domains: `SYSTEM`, `CPU`, `MEMORY`, `STORAGE`, `NETWORK`, `SERVICES`, `LOGS`.

Module: `runtime/lib/state/`. Legacy globals remain as thin aliases until P4 migration completes.

---

## 6. Collector architecture

Each collector is a directory with four files:

```
runtime/lib/collectors/<name>/
├── collect.sh    # Gather data → in-memory globals
├── cache.sh      # Read/write cache keys for this collector
├── json.sh       # Serialize to JSON fragment
└── render.sh     # Serialize to HTML fragment
```

Collectors remain completely independent of installer logic. They must not perform package management, service installation, web server configuration, security policy changes, or any other deployment tasks.

Optional fifth file `levels.sh` for health-only collectors (health, services).

### 6.1 Collector registry

| Collector | Memory globals | Cache keys | Health contribution |
|-----------|------------------|------------|---------------------|
| `system` | `GLINT_SYSTEM_INFO` | — | System uptime, load |
| `cpu` | `GLINT_CPU_*` | `cpu_info`, `cpu_usage`, … | CPU %, temperature |
| `memory` | `GLINT_MEM_*` | `memory_info` | Memory % |
| `storage` | `GLINT_STORAGE_FS` | `storage_fs` | Disk % |
| `network` | `GLINT_NET_*` | `network_blob` | Link, IP, gateway |
| `services` | `GLINT_SERVICE_DATA` | `svc_detected`, `svc_status_data` | Critical services |
| `logs` | Activity log entries | — | Activity panel |
| `health` | `GLINT_HEALTH_*` | none (derived) | Aggregated levels |

### 6.2 Uniform collect signature

Every `collect.sh` exports:

```sh
# <name>_collect [force] [mode]
#   force=1  bypass cache TTL
#   mode=read|write  (default write where applicable)
# Returns 0 on success (data may still be partial)
```

Services and storage preserve v0.9 read/write semantics:

- **write mode:** persist cache when writable; preserve in-memory on write failure
- **read mode:** populate memory without requiring cache write permission (web server user)

### 6.3 Collector lifecycle

```
<name>_collect
├── cache_read (cache.sh) — if valid (TTL + COLLECTOR_VERSION + signature)
│   └── populate globals → return
├── _<name>_gather (collect.sh internal)
│   ├── use capabilities_has / platform commands
│   └── populate globals
├── cache_write (cache.sh) — if mode=write and data non-empty
└── return
```

Failures in one collector do not abort others. Health orchestrator runs each step in isolation (preserved from `_health_collect_step`).

### 6.4 Source priority examples

**Storage (`storage/collect.sh`):**
```
/proc/mounts → per-mount platform_df → stat -f fallback
Never global df
```

**Network (`network/collect.sh`):**
```
/proc/net/route, /sys/class/net → HAS_IP ? ip route : proc fallbacks
Primary iface, gateway, DNS, link state
```

**CPU (`cpu/collect.sh`):**
```
/proc/stat (two-sample delta) → /sys/class/thermal or /sys/devices virtual thermal
```

**Services (`services/collect.sh`):**
```
init_list_units → init_unit_status per unit
Cache signatures: unit list hash + status hash
```

### 6.5 Failure classification (mandatory)

Collectors must **not** return empty data without recording why. See [SELINUX_RUNTIME_VALIDATION.md](SELINUX_RUNTIME_VALIDATION.md) §4.

| Result | Meaning |
|--------|---------|
| `SUCCESS` | Data collected |
| `UNSUPPORTED` | Backend absent on this platform |
| `PERMISSION_DENIED` | MAC or DAC blocked access |
| `UNAVAILABLE` | Source present but no usable data |

Each collector should set status globals (e.g. `GLINT_STORAGE_COLLECT_STATUS`, `GLINT_STORAGE_COLLECT_REASON`) and log structured entries when result count is zero:

```
Collector: Storage | Backend: proc+df | Result: PermissionDenied | Fallback: stat | Fallback OK: no
```

Investigation order before changing collector logic: SELinux policy → Linux permissions → capabilities → platform → collector code.

---

## 7. Cache (`runtime/lib/cache/`)

### 7.1 Single implementation

| File | API |
|------|-----|
| `core.sh` | `cache_valid`, `cache_read`, `cache_write`, `cache_invalidate` |
| `signature.sh` | Sidecar `.sig` files for discovery/status pairs |
| `paths.sh` | Key → filesystem path under `$GLINT_CACHE` |

### 7.2 Version contract

- `COLLECTOR_VERSION` defined once in `bootstrap/version.sh`
- `cache_valid` rejects entries with mismatched version
- `cache_write` defaults version to `COLLECTOR_VERSION`
- Bump `COLLECTOR_VERSION` when any cache body format or collector semantics change

Collectors **must not** hardcode version integers in `cache.sh`.

### 7.3 TTL

`CACHE_TTL` from config (default 5 seconds). Collectors pass TTL to `cache_valid`.

### 7.4 Read/write failure behavior

Preserved from v0.9:

- Cache write failure → keep fresh in-memory data
- Stale cache → never overwrite fresher discovery output
- Empty discovery → load stale cache only if memory empty

---

## 8. Health engine (`runtime/lib/collectors/health/`)

### 8.1 Orchestration

```sh
health_collect
├── system_collect
├── cpu_collect
├── memory_collect
├── storage_collect
├── network_collect
├── services_collect 0 read    # read mode for health/API parity
├── logs_collect (activity)
└── health_compute_levels
```

Collectors execute independently. A failure in one collector must never prevent remaining collectors from executing or prevent the dashboard from rendering.

Each step wrapped in `_health_collect_step` for perf tracing.

**Requirement:** `_health_collect_step` must not blanket-suppress stderr in production builds. Permission denials and backend failures must be visible in trace and `${GLINT_DATA}/glint.log`. See [SELINUX_RUNTIME_VALIDATION.md](SELINUX_RUNTIME_VALIDATION.md) §5–6.

### 8.2 Level vocabulary (v1.0)

| Level | When |
|-------|------|
| `healthy` | Metric within warn threshold |
| `warning` | Metric ≥ warn threshold, or degraded but operational |
| `critical` | Metric ≥ crit threshold, or critical service failed |
| `unavailable` | Collector produced no usable data (source absent or empty) |
| `unsupported` | Platform lacks capability (e.g., no thermal on arch) |
| `permission_denied` | MAC or DAC blocked access to required source |

**`permission_denied` is not `unavailable`.** Diagnostics must show the distinction (e.g. "SELinux prevented reading thermal sensors").

**Semantic fix from v0.9:** Unknown IP with known interface → `warning`, not offline. Offline renamed to `unavailable` and reserved for genuinely disconnected links or missing interfaces.

### 8.3 Aggregation

`health_compute_levels` computes per-domain levels then overall worst-known:

```
overall = worst( system, cpu, memory, storage, network, services )
```

Worst-known ordering: `critical` > `warning` > `permission_denied` > `unavailable` > `unsupported` > `healthy`

JSON output maps `healthy` → `"ok"` for backward compatibility unless schema migration is explicitly approved.

### 8.4 Threshold sources

From `glint-lite.conf`: `CPU_WARN`, `CPU_CRIT`, `MEM_WARN`, `MEM_CRIT`, `DISK_WARN`, `DISK_CRIT`, `TEMP_WARN`, `TEMP_CRIT`, plus `CRITICAL_SERVICES`.

---

## 9. Rendering (`runtime/lib/render/`)

### 9.1 Module split

| File | Role |
|------|------|
| `layout.sh` | HTML shell, header, nav, theme |
| `dashboard.sh` | Assembles all sections |
| `sections.sh` | Dispatches to collector `render.sh` |
| `escape.sh` | `html_escape` (from v0.9 common.sh) |

Dashboard appearance **unchanged**. Section renderers move from monolithic `lib/*.sh` into collector `render.sh` files but produce identical HTML.

### 9.2 Dashboard flow

```
cgi/dashboard.sh
├── glint_init
├── check_access_allowed
├── health_collect (or per-section lazy collect — match v0.9 behavior)
├── render_dashboard
└── exit
```

---

## 10. API layer (`runtime/lib/api/`)

The public API remains backward compatible with the v0.9 JSON schema unless an explicitly approved schema revision is introduced.

### 10.1 Endpoints (unchanged)

| CGI path | Function | JSON source |
|----------|----------|-------------|
| `/api/health` | `get_health_json` | `health/json.sh` |
| `/api/system` | `get_system_json` | `system/json.sh` + cpu + memory |
| `/api/storage` | `get_storage_json` | `storage/json.sh` |
| `/api/services` | `get_services_json` | `services/json.sh` |

### 10.2 JSON contract

Schemas unchanged from v0.9. Internal level strings may map at serialization boundary:

```sh
_health_json_level() {
    case "$1" in
        healthy) printf 'ok' ;;
        *) printf '%s' "$1" ;;
    esac
}
```

### 10.3 Access control

`bootstrap/access.sh` implements `check_access_allowed`:

- HTTP Basic Auth when `HTTP_AUTH=1`
- LAN-only client IP check when `LAN_ONLY=1`

---

## 11. Security reporting (`runtime/lib/security/`)

Runtime is **read-only** for security frameworks.

Runtime components must never modify SELinux, AppArmor, filesystem labels, security policies, or mandatory access control configuration. Security configuration remains exclusively the responsibility of the installer.

### SELinux (`security/selinux.sh`)

Reports:
- Mode (Enforcing/Permissive/Disabled)
- Policy module installed (boolean)
- Data directory context correctness
- Cache writability under SELinux
- Monitoring capability impact (`platform_network_use_ip` equivalent)

Does **not**: install policy, run `semodule`, modify contexts.

### AppArmor (`security/apparmor.sh`)

Reports:
- Loaded profile status for glint paths
- Whether confinement limits collector commands

---

## 12. Web server detection (`runtime/lib/web/`)

Runtime detects which web server serves Glint for **diagnostics display only**:

```sh
web_detect_server    # Sets GLINT_WEB_SERVER=lighttpd|nginx|apache|caddy|unknown
web_server_status    # Running/stopped via init backend
```

No configuration files are read or written.

---

## 13. Trace and debug

### 13.1 Trace (`GLINT_TRACE=1`)

Central implementation in `bootstrap/trace.sh` and `platform/safe.sh`:

```sh
glint_trace() {
    # $1 = component, $2 = message
    [ "${GLINT_TRACE:-0}" = 1 ] || return 0
    printf 'glint-trace [%s]: %s\n' "$1" "$2" >&2
}
```

Collectors call `glint_trace "services" "discovery count=28 mode=read"`. Trace never affects stdout JSON/HTML.

**SELinux trace mode (mandatory):** When `GLINT_TRACE=1`, collectors must log every denied operation (`EACCES`/`EPERM`) with backend, path, and — when SELinux is Enforcing — domain context and AVC investigation hints. See [SELINUX_RUNTIME_VALIDATION.md](SELINUX_RUNTIME_VALIDATION.md) §5 and §9.

### 13.2 Debug (`DEBUG=1` / `GLINT_DEBUG=1`)

Broader `glint_debug` messages preserved for development. Not enabled in production CGI.

### 13.3 Structured collector logging

When a collector returns zero results, write a structured line to `${GLINT_DATA}/glint.log`:

```
collector=<name> backend=<backend> result=<status> fallback=<yes|no> fallback_ok=<yes|no> detail=<message>
```

See [SELINUX_RUNTIME_VALIDATION.md](SELINUX_RUNTIME_VALIDATION.md) §6.

---

## 14. glintctl integration

glintctl is a runtime administration and diagnostic utility. It shares runtime libraries with the dashboard but must never depend on installer modules or deployment logic.

`runtime/glintctl` sources bootstrap + selective collectors:

| Command | Collectors loaded |
|---------|-------------------|
| `doctor --runtime` | health, services, storage, network |
| `services` | services |
| `compatibility` | platform + capabilities (no install logic) |
| `report` | bundles diagnostics |

`glintctl` must not source installer modules.

---

## 15. Collector file size guideline

No collector directory should exceed ~400 lines total across four files. If a collector grows larger, split internal gather functions into `collect.d/` fragments sourced by `collect.sh`.

Target per file:

| File | Target lines |
|------|--------------|
| `collect.sh` | ≤150 |
| `cache.sh` | ≤80 |
| `json.sh` | ≤60 |
| `render.sh` | ≤120 |

---

## 16. Testing requirements (runtime)

See [TESTING.md](TESTING.md). Runtime tests must cover:

- Each collector with fixture-based `/proc` mocks
- Cache version invalidation on `COLLECTOR_VERSION` bump
- Read vs write mode for services
- Health level semantics (`permission_denied` vs `unavailable` vs `unsupported`)
- API JSON shape regression against v0.9 fixtures
- `GLINT_TRACE=1` output presence (stderr capture)
- **SELinux Enforcing integration** — each collector validated as web-server user on RHEL-family VM ([SELINUX_RUNTIME_VALIDATION.md](SELINUX_RUNTIME_VALIDATION.md) §12)

---

## 17. Acceptance criteria

- [ ] All v0.9 runtime tests pass when pointed at v1.0 paths
- [ ] Dashboard HTML byte-identical or semantically identical (health label text excepted)
- [ ] API JSON fixtures match v0.9 output
- [ ] No `command -v` in collectors except via capabilities layer
- [ ] `COLLECTOR_VERSION` appears in exactly one file
- [ ] `glintctl doctor --runtime` reports same counts as v0.9 on reference hosts
- [ ] SELinux compliance per [SELINUX_RUNTIME_VALIDATION.md](SELINUX_RUNTIME_VALIDATION.md) §11
- [ ] Empty collector output always has classified reason in trace/log
- [ ] No runtime message recommends `setenforce 0` or disabling SELinux
- [ ] Runtime executes consistently on all supported Linux families using the platform abstraction layer.
- [ ] Runtime remains completely independent of installer and uninstaller implementation.
- [ ] All runtime pages consume the shared Runtime State rather than performing duplicate detection.
- [ ] Runtime security reporting is consistent across Dashboard, Diagnostics, About, API, and glintctl.
- [ ] Capability detection executes exactly once per runtime process.
