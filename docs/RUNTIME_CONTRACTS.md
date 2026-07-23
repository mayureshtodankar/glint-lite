# Glint Lite v1.0 — Runtime Contracts

**Status:** Frozen — immutable after acceptance  
**Version:** 1.0.0-contract  
**Effective:** Before any P1.1 implementation  
**Companion:** [ROADMAP.md](ROADMAP.md), [RUNTIME.md](RUNTIME.md), [SELINUX_RUNTIME_VALIDATION.md](SELINUX_RUNTIME_VALIDATION.md)

---

## Purpose

This document freezes every contract that P1 implementation must follow. **No bootstrap, state engine, or collector code may be written until P0 is accepted.**

Architecture becomes immutable at v1.0. Implementation is mechanical once these contracts are fixed.

### Change policy

| Allowed after freeze | Forbidden after freeze |
|----------------------|------------------------|
| Bug fixes within contract | New lifecycle stages |
| Implementation of defined APIs | New public API functions without contract amendment |
| Collector DATA payload formats (versioned) | New status strings outside §4 vocabulary |
| Documentation clarifications | Module responsibility bleed (§3) |

Contract amendments require explicit version bump (`1.0.1-contract`) and roadmap review.

---

## P0.1 — Runtime lifecycle contract

Every execution of Glint Lite — CGI, CLI (`glintctl`), tests, doctor — follows **exactly one lifecycle**. This sequence is fixed for v1.0 and must not be reordered.

```
START
 │
 ▼
glint_init()
 │
 ▼
glint_runtime_bootstrap()
 │   ├── platform_load()              # glint_platform_init()
 │   ├── platform_capabilities_init() # glint_capability_init()
 │   ├── glint_cache_init()
 │   ├── glint_state_init()
 │   └── glint_logger_init()
 │
 ▼
collector_execution()    # optional; skipped for doctor-only / bootstrap tests
 │
 ▼
health()                 # optional; aggregation when collectors ran
 │
 ▼
render()                 # optional; HTML/JSON emission
 │
 ▼
END
```

### Rules

1. **`glint_init()` is the single entry point** for every runtime process. CGI scripts and `glintctl` call `glint_init()` before any other runtime work.
2. **`glint_runtime_bootstrap()` runs inside `glint_init()`** and is idempotent (`GLINT_RUNTIME_BOOTSTRAPPED`).
3. **Bootstrap never executes collectors, health, or render.** Configuration load and subsystem init only.
4. **Collector execution is explicit** — invoked by the caller after `glint_init()` (dashboard, API, doctor probe).
5. **Tests that only need bootstrap** stop after `glint_init()`; tests that need metrics call `collector_execution()` explicitly.
6. **One lifecycle per process.** No subprocess re-bootstrap without new process.

### Entry point mapping

| Caller | Runs through | Stops after |
|--------|--------------|-------------|
| `cgi-bin/dashboard.sh` | init → bootstrap → collectors → health → render | END |
| `cgi-bin/api/*.sh` | init → bootstrap → target collector(s) → json | END |
| `glintctl doctor` | init → bootstrap → diagnostics probe | END (no render) |
| `tests/runtime/test_bootstrap.sh` | init → bootstrap | bootstrap |
| `tests/runtime/collectors/*.sh` | init → bootstrap → single collector | collector |

---

## P0.2 — Module responsibilities

Each module owns a bounded concern. **Cross-module responsibility is forbidden.**

### `runtime/lib/bootstrap/`

| ONLY | NEVER |
|------|-------|
| Startup and environment validation | Collector logic |
| `glint_init`, `glint_runtime_bootstrap` | Rendering or HTML |
| Config loading (`load_config`) | Health aggregation |
| Path setup (`GLINT_ROOT`, `GLINT_DATA`, `GLINT_CACHE`) | Platform detection |
| Access control (`check_access_allowed`) | Cache read/write of collector data |
| CGI wrapper (`glint_cgi_run`) | State engine writes |
| Version constants (`COLLECTOR_VERSION`) | Direct `/proc` reads |

### `runtime/lib/context/`

| ONLY | NEVER |
|------|-------|
| Runtime context variables (§P0.3 context block) | Detection logic |
| `glint_context_init`, `glint_context_export` | Collector execution |
| Read-only accessors | Config file parsing |

### `runtime/lib/platform/`

| ONLY | NEVER |
|------|-------|
| OS / architecture detection | Collector-specific parsing |
| Init backend selection and dispatch | HTML/JSON output |
| Package manager identification | Health levels |
| SELinux/AppArmor **detection** (not install) | Cache management |
| Safe command wrappers (`platform_df`, `platform_ip`) | State engine |
| Filesystem mount filtering | Logging format |

### `runtime/lib/capabilities/`

| ONLY | NEVER |
|------|-------|
| Single capability probe pass | Collector gather logic |
| `GLINT_CAP_*` flags (§P0.5) | Rendering |
| `glint_capability_init` | Platform detection (reads context) |
| Binary path resolution | Ad-hoc `command -v` elsewhere |

### `runtime/lib/cache/`

| ONLY | NEVER |
|------|-------|
| `cache_valid`, `cache_read`, `cache_write`, `cache_delete` | Collector-specific cache key semantics |
| `glint_cache_init` | Metric interpretation |
| TTL and `COLLECTOR_VERSION` enforcement | Bootstrap config |
| Signature sidecars | Platform detection |

Collector modules define **which keys** to use; cache module defines **how** to store.

### `runtime/lib/state/`

| ONLY | NEVER |
|------|-------|
| `GLINT_STATE_<DOMAIN>_*` schema (§P0.3) | Collector gather logic |
| `glint_state_init`, `glint_state_set`, `glint_state_get` | Rendering |
| State reset between requests | Direct global `GLINT_CPU` writes (legacy shim only) |

### `runtime/lib/logging/`

| ONLY | NEVER |
|------|-------|
| Structured log lines (§P0.6) | Ad-hoc `printf` to log from other modules |
| `glint_logger_init`, `glint_log` | Collector logic |
| Log level filtering | HTML output |

### `runtime/lib/diagnostics/`

| ONLY | NEVER |
|------|-------|
| Diagnostic record storage and query | Collector gather |
| Doctor report formatting | Rendering dashboard |
| Backend validation matrix | Installer logic |
| Trace integration (`GLINT_TRACE=1`) | Policy installation |

### `runtime/lib/collectors/<name>/`

| ONLY | NEVER |
|------|-------|
| `collect`, `validate`, `cache`, `json`, `render` for one domain | Cross-collector globals |
| Writing own `GLINT_STATE_<DOMAIN>_*` | Bootstrap init |
| Recording diagnostics for own domain | Platform detection |
| | Direct `command -v` (use `GLINT_CAP_*`) |

### `runtime/lib/collectors/health/`

| ONLY | NEVER |
|------|-------|
| Orchestration (`health_collect`) | Per-domain gather logic |
| Level aggregation from state (§P0.4) | Rendering layout |
| Overall health computation | Bootstrap |

### `runtime/lib/render/`

| ONLY | NEVER |
|------|-------|
| HTML layout shell | Collector execution |
| Reading `GLINT_STATE_*` for display | Cache writes |
| Theme, nav, footer | Health computation |
| | Platform detection |

### `runtime/lib/security/`

| ONLY | NEVER |
|------|-------|
| Read-only SELinux/AppArmor status via `runtime_security_*` | Policy install (`semodule`) |
| Context verification reports | `restorecon`, `semanage` |
| Monitoring impact assessment | Collector gather |
| Single bootstrap probe into `GLINT_STATE_SECURITY_*` | Re-probing from About/Diagnostics/page render |

### `runtime/lib/common.sh`

| ONLY | NEVER |
|------|-------|
| Thin loader: source bootstrap, cache, render loaders | Business logic |
| Trigger auto-bootstrap when `GLINT_ROOT` set | Collector definitions |

### Forbidden patterns (any module)

- `command -v` outside `capabilities/`
- `getenforce` / `uname` / `init_detect` outside `platform/` or `context/`
- `printf` diagnostic text to `${GLINT_DATA}/glint.log` outside `logging/`
- Setting `GLINT_STATE_*` outside `state/` or collector `validate()`
- Sourcing `installer/` from `runtime/`

---

## P0.3 — Runtime state specification

### Context block (set once at init)

| Variable | Type | Set by | Immutable after |
|----------|------|--------|-----------------|
| `GLINT_ROOT` | path | Entry script | init |
| `GLINT_VERSION` | string | `bootstrap/version.sh` | init |
| `GLINT_PLATFORM` | string | `context/` | init |
| `GLINT_ARCH` | string | `context/` | init |
| `GLINT_INIT` | string | `context/` | init |
| `GLINT_SECURITY` | string | `context/` | init |
| `GLINT_CACHE` | path | `glint_cache_init` | init |
| `GLINT_DATA` | path | `glint_init` | init |
| `GLINT_CONFIG` | path | `glint_init` | init |
| `GLINT_RUNTIME_USER` | string | `context/` | init |
| `GLINT_TRACE` | 0\|1 | environment | init |

### State domains

Fixed domain identifiers (uppercase, no additions without contract amendment):

```
SYSTEM
CPU
MEMORY
STORAGE
NETWORK
SERVICES
LOGS
SECURITY
```

The `SECURITY` domain holds the Runtime Security Status snapshot (MAC framework).
It is populated once during bootstrap by `runtime_security_init`, not by a metric
collector. Additional fields beyond the common schema:

| Field | Description |
|-------|-------------|
| `GLINT_STATE_SECURITY_NAME` | Framework name (`SELinux`, `AppArmor`, `None`) |
| `GLINT_STATE_SECURITY_DETAILS` | Human-readable detection details |
| `GLINT_STATE_SECURITY_STATUS` | Mode/status (`Enforcing`, `Enabled`, `None`, …) |
| `GLINT_STATE_SECURITY_REASON` | Machine-oriented reason code |
| `GLINT_STATE_SECURITY_BACKEND` | Detection backend (`sysfs`, `getenforce`, `none`, …) |

Public API: `runtime_security_status`, `runtime_security_field`, `runtime_security_record`
in `runtime/lib/security/status.sh`. About, Diagnostics, and `glintctl doctor` must
consume this API only — never re-probe `getenforce` / AppArmor sysfs in page code.

### Per-domain field schema

For each domain `D` in the list above, these fields exist:

| Field variable | Type | Required | Description |
|----------------|------|----------|-------------|
| `GLINT_STATE_D_STATUS` | string | yes | Canonical status from §P0.4 |
| `GLINT_STATE_D_REASON` | string | yes | Machine-oriented reason code |
| `GLINT_STATE_D_MESSAGE` | string | yes | Human-readable explanation (may be empty on SUCCESS) |
| `GLINT_STATE_D_BACKEND` | string | yes | Backend used or attempted (e.g. `proc+df`, `systemd`) |
| `GLINT_STATE_D_UPDATED` | unix_ts | yes | Last successful or attempted collect timestamp |
| `GLINT_STATE_D_CACHE` | string | yes | Cache state: `hit`, `miss`, `bypass`, `write_ok`, `write_failed`, `none` |
| `GLINT_STATE_D_DURATION_MS` | integer | yes | Last collect duration in milliseconds |
| `GLINT_STATE_D_DATA` | string | no | Serialized metric payload (domain-specific format) |
| `GLINT_STATE_D_COLLECTOR_VERSION` | integer | yes | `COLLECTOR_VERSION` at collect time |

### Expanded examples

```
GLINT_STATE_CPU_STATUS
GLINT_STATE_CPU_REASON
GLINT_STATE_CPU_MESSAGE
GLINT_STATE_CPU_BACKEND
GLINT_STATE_CPU_UPDATED
GLINT_STATE_CPU_CACHE
GLINT_STATE_CPU_DURATION_MS
GLINT_STATE_CPU_DATA
GLINT_STATE_CPU_COLLECTOR_VERSION

GLINT_STATE_MEMORY_STATUS
… (same fields)

GLINT_STATE_STORAGE_STATUS
… (same fields)

GLINT_STATE_NETWORK_STATUS
… (same fields)

GLINT_STATE_SERVICES_STATUS
… (same fields)

GLINT_STATE_LOGS_STATUS
… (same fields)

GLINT_STATE_SYSTEM_STATUS
… (same fields)
```

### Consumer rules

| Consumer | Reads |
|----------|-------|
| Renderer | `GLINT_STATE_*_DATA`, `GLINT_STATE_*_STATUS`, `GLINT_STATE_*_MESSAGE` |
| JSON API | `GLINT_STATE_*_DATA`, `GLINT_STATE_*_STATUS`, `GLINT_STATE_*_REASON` |
| Health engine | `GLINT_STATE_*_STATUS`, `GLINT_STATE_*_REASON` |
| Doctor | All fields for all domains |
| Diagnostics log | Written from `validate()` via logging module |

### Legacy compatibility (P1–P3 only)

During migration, shims may mirror state to legacy globals:

```sh
GLINT_CPU="${GLINT_STATE_CPU_DATA:-}"    # removed in P4.7
```

New code must read `GLINT_STATE_*` only. Legacy globals are write-forbidden after P4.

---

## P0.4 — Error and status vocabulary

### Canonical runtime status strings

**Collectors and diagnostics must use only these values for `GLINT_STATE_*_STATUS` and diagnostic records.** No ad-hoc strings.

| Status | Meaning | Health mapping |
|--------|---------|----------------|
| `SUCCESS` | Data collected successfully | `healthy` (or `warning`/`critical` by threshold) |
| `WARNING` | Collected; degraded quality | `warning` |
| `CRITICAL` | Collected; threshold exceeded | `critical` |
| `UNSUPPORTED` | Platform lacks required backend | `unsupported` |
| `PERMISSION_DENIED` | MAC or DAC blocked access | `permission_denied` |
| `UNAVAILABLE` | Source absent or returned no data | `unavailable` |
| `NOT_IMPLEMENTED` | Collector stage not yet migrated (P4) | `unavailable` |
| `BACKEND_FAILED` | Backend present but operation failed (non-permission) | `unavailable` |
| `CACHE_EXPIRED` | Valid cache miss; re-collect attempted | (internal; maps to collect result) |
| `CONFIG_ERROR` | Configuration invalid for this collector | `unavailable` |

### Reason codes (`GLINT_STATE_*_REASON`)

Structured, lowercase, underscore-separated. Examples:

```
success
proc_unreadable
proc_permission_denied
df_unavailable
df_permission_denied
ip_unavailable
ip_selinux_denied
systemd_unavailable
systemd_permission_denied
sysfs_fallback_failed
cache_write_failed
empty_discovery
threshold_warning
threshold_critical
```

New reason codes require contract appendix entry. Collectors must not invent free-form reason strings.

### Health level vocabulary (aggregation only)

Health engine maps state status → display level:

| Health level | Source statuses |
|--------------|-----------------|
| `healthy` | `SUCCESS` within thresholds |
| `warning` | `WARNING`, or `SUCCESS` above warn threshold |
| `critical` | `CRITICAL`, or `SUCCESS` above crit threshold |
| `unavailable` | `UNAVAILABLE`, `BACKEND_FAILED`, `NOT_IMPLEMENTED`, `CONFIG_ERROR` |
| `unsupported` | `UNSUPPORTED` |
| `permission_denied` | `PERMISSION_DENIED` |

JSON API maps `healthy` → `"ok"` for v0.9 backward compatibility.

---

## P0.5 — Capability specification

### Naming convention

All capabilities use prefix `GLINT_CAP_`. Set once by `glint_capability_init()` in `runtime/lib/capabilities/`. **Immutable after init.**

### Frozen capability flags

| Flag | Probe | Used by |
|------|-------|---------|
| `GLINT_CAP_PROC` | `[ -r /proc/stat ]` | CPU, memory, storage, network |
| `GLINT_CAP_SYS` | `[ -d /sys/class ]` | CPU temp, network fallback |
| `GLINT_CAP_DF` | `command -v df` | Storage |
| `GLINT_CAP_IP` | `command -v ip` (+ SELinux gate) | Network |
| `GLINT_CAP_FINDMNT` | `command -v findmnt` | Storage (optional; informational) |
| `GLINT_CAP_STAT` | `command -v stat` | Storage fallback |
| `GLINT_CAP_SYSTEMCTL` | `systemd_bin` or `command -v systemctl` | Services |
| `GLINT_CAP_OPENRC` | `rc-service` / `rc-status` | Services |
| `GLINT_CAP_SYSV` | `[ -d /etc/init.d ]` | Services |
| `GLINT_CAP_RUNIT` | `[ -d /etc/runit/sv ]` | Services |
| `GLINT_CAP_S6` | `command -v s6-svstat` | Services |
| `GLINT_CAP_ETHTOOL` | `command -v ethtool` | Network |
| `GLINT_CAP_IW` | `command -v iw` | Network |
| `GLINT_CAP_IFCONFIG` | `command -v ifconfig` | Network fallback |
| `GLINT_CAP_HOSTNAME` | `command -v hostname` | System, network |
| `GLINT_CAP_UNAME` | `command -v uname` | System |
| `GLINT_CAP_JOURNALCTL` | `command -v journalctl` | Logs |
| `GLINT_CAP_SELINUX` | `getenforce` / `selinuxenabled` | Security, network gate |
| `GLINT_CAP_APPARMOR` | `[ -d /sys/kernel/security/apparmor ]` | Security |
| `GLINT_CAP_GETENFORCE` | `command -v getenforce` | Security diagnostics |

### Binary path variables

When capability is `1`, companion variable holds resolved path:

```
GLINT_CAP_DF_BIN
GLINT_CAP_IP_BIN
GLINT_CAP_SYSTEMCTL_BIN
… (pattern: GLINT_CAP_<NAME>_BIN)
```

### Public accessors

```sh
glint_cap_has DF          # returns 0/1
glint_cap_bin DF          # prints binary path or empty
glint_cap_network_ip_ok   # SELinux-aware ip usability (replaces platform_network_use_ip)
```

### Rules

1. **Only `capabilities/probe.sh` (via `glint_capability_init`) may run `command -v` or probe `/proc`.**
2. Collectors call `glint_cap_has`; never `command -v` directly.
3. `GLINT_CAP_*` values are `0` or `1` only after init.
4. Migration alias: legacy `GLINT_HAS_*` / `platform_has_*` delegate to `glint_cap_has` until P4.

---

## P0.6 — Logging specification

### Destination

| File | Purpose |
|------|---------|
| `${GLINT_DATA}/glint.log` | Structured runtime log (append) |
| stderr | Trace only when `GLINT_TRACE=1` |

### Log levels

| Level | Usage |
|-------|-------|
| `ERROR` | Unrecoverable runtime failure |
| `WARN` | Degraded operation; request continues |
| `INFO` | Significant state change (cache miss, backend switch) |
| `DEBUG` | Verbose; `GLINT_DEBUG=1` only |
| `TRACE` | `GLINT_TRACE=1`; also to stderr |

### Structured line format

Every log line written via `glint_log()` uses this pipe-delimited format:

```
TIMESTAMP|LEVEL|COMPONENT|COLLECTOR|BACKEND|CAPABILITY|STATUS|REASON|DURATION_MS|MESSAGE
```

| Field | Example |
|-------|---------|
| TIMESTAMP | `2026-07-08 23:30:00` |
| LEVEL | `INFO` |
| COMPONENT | `collector` |
| COLLECTOR | `storage` |
| BACKEND | `proc+df` |
| CAPABILITY | `GLINT_CAP_PROC=1,GLINT_CAP_DF=1` |
| STATUS | `PERMISSION_DENIED` |
| REASON | `proc_permission_denied` |
| DURATION_MS | `42` |
| MESSAGE | `safe_read /proc/mounts: EACCES` |

### Rules

1. **No ad-hoc `printf >> glint.log`** outside `logging/`.
2. **Zero-result collector runs must log one structured line** at `INFO` or `WARN`.
3. **CGI errors** use `cgi_log_error` which delegates to `glint_log ERROR`.
4. **Trace lines** use `glint_trace` (stderr); may duplicate key fields to log at `TRACE` level.

### Public API

```sh
glint_logger_init    # open log path, ensure GLINT_DATA exists
glint_log LEVEL COMPONENT COLLECTOR BACKEND CAPABILITY STATUS REASON DURATION_MS MESSAGE
```

---

## P0.7 — Bootstrap specification

### `glint_init()`

**Allowed:**

1. Validate `GLINT_ROOT` is set and directory exists
2. Call `glint_runtime_bootstrap()` (once)
3. Set `GLINT_CONFIG`, `GLINT_DATA`, `GLINT_CACHE` paths
4. `mkdir -p` data and cache directories (best effort)
5. Call `load_config()` — source `glint-lite.conf` with defaults
6. Call `glint_context_init()` — populate context block
7. Return 0

**Forbidden:** collector load, collector execution, health, render, HTML output.

### `glint_runtime_bootstrap()`

**Allowed (in this order):**

1. Guard: return 0 if `GLINT_RUNTIME_BOOTSTRAPPED=1`
2. `glint_platform_init()` — source and run `platform_load()`
3. `glint_capability_init()` — probe all `GLINT_CAP_*`
4. `glint_cache_init()` — validate cache path, load registry
5. `glint_state_init()` — reset all `GLINT_STATE_*` to defaults
6. `glint_logger_init()` — prepare log destination
7. Set `GLINT_RUNTIME_BOOTSTRAPPED=1`
8. Return 0

**Forbidden:** `load_config` (belongs in `glint_init`), collector execution, rendering, HTML, health aggregation.

### Idempotency

Both functions are safe to call multiple times; only the first call performs work.

### CGI auto-bootstrap exception

`common.sh` may call `glint_runtime_bootstrap` at source time **only** when `GLINT_SKIP_AUTO_BOOTSTRAP` is unset and `GLINT_ROOT` is set. Full `glint_init()` must still run in the handler. P1.1 implementation removes duplicate partial bootstrap paths.

---

## P0.8 — Public API surface

### Exported functions (runtime public API)

Only these functions are part of the stable v1.0 runtime API. All other functions are **module-private** (by convention: prefix `_` or documented as internal).

#### Initialization

| Function | Module | Purpose |
|----------|--------|---------|
| `glint_init` | bootstrap | Single entry point |
| `glint_runtime_bootstrap` | bootstrap | Subsystem init (called by glint_init) |
| `glint_platform_init` | platform | Alias for `platform_load` |
| `glint_capability_init` | capabilities | Probe `GLINT_CAP_*` |
| `glint_cache_init` | cache | Cache path and registry |
| `glint_state_init` | state | Reset state engine |
| `glint_logger_init` | logging | Log file setup |
| `glint_context_init` | context | Populate context block |

#### Capabilities

| Function | Module |
|----------|--------|
| `glint_cap_has` | capabilities |
| `glint_cap_bin` | capabilities |
| `glint_cap_network_ip_ok` | capabilities |

#### State

| Function | Module |
|----------|--------|
| `glint_state_set` | state |
| `glint_state_get` | state |
| `glint_state_reset` | state |
| `glint_state_domain_reset` | state |

#### Logging

| Function | Module |
|----------|--------|
| `glint_log` | logging |
| `glint_trace` | logging / bootstrap |
| `glint_debug` | logging |

#### Cache

| Function | Module |
|----------|--------|
| `cache_valid` | cache |
| `cache_read` | cache |
| `cache_write` | cache |
| `cache_delete` | cache |
| `cache_body` | cache |

#### CGI / access

| Function | Module |
|----------|--------|
| `glint_cgi_run` | bootstrap |
| `check_access_allowed` | bootstrap |
| `cgi_content_type` | bootstrap |

#### Collector lifecycle (per domain, P4)

| Function | Pattern |
|----------|---------|
| `<domain>_collect` | collectors |
| `<domain>_validate` | collectors |
| `<domain>_cache_read` / `_cache_write` | collectors |
| `<domain>_json` | collectors |
| `<domain>_render` | collectors |

#### Health

| Function | Module |
|----------|--------|
| `health_collect` | collectors/health |
| `health_compute_levels` | collectors/health |
| `get_health_json` | collectors/health |

#### Render

| Function | Module |
|----------|--------|
| `render_page_begin` | render |
| `render_page_end` | render |
| `render_dashboard` | render (or dashboard CGI) |

#### Diagnostics (P2)

| Function | Module |
|----------|--------|
| `diagnostics_record` | diagnostics |
| `diagnostics_query` | diagnostics |
| `diagnostics_render_doctor` | diagnostics |

### Private by convention

- Any function starting with `_`
- `platform_*` internals not listed above
- `init_*` backend implementations (`systemd_list_running_units`, etc.)
- Legacy compatibility shims (`runtime/lib/cpu.sh`, etc.) — removed in P4

---

## P0 acceptance checklist

P0 is **complete** when:

- [ ] This document reviewed and marked **Accepted**
- [ ] [ROADMAP.md](ROADMAP.md) reflects P0 gate before P1.1
- [ ] [RUNTIME.md](RUNTIME.md) references contracts; no conflicting lifecycle description
- [ ] [TESTING.md](TESTING.md) includes contract compliance checks (no ad-hoc status strings in tests)
- [ ] No P1.1 implementation code merged before checklist complete

---

## Related documents

| Document | Role |
|----------|------|
| [ROADMAP.md](ROADMAP.md) | Phase sequencing P0 → P5 |
| [SELINUX_RUNTIME_VALIDATION.md](SELINUX_RUNTIME_VALIDATION.md) | Enforcing-environment requirements |
| [RUNTIME.md](RUNTIME.md) | Module layout and behavior |
| [BACKENDS.md](BACKENDS.md) | Init/platform backend interfaces |
| [TESTING.md](TESTING.md) | Three-environment gates |
