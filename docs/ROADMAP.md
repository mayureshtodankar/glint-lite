# Glint Lite v1.0 — Implementation Roadmap

**Status:** Active — Direction B adopted  
**Decision date:** 2026-07-08  
**Companion:** [RUNTIME_CONTRACTS.md](RUNTIME_CONTRACTS.md) (frozen before P1), [ARCHITECTURE.md](ARCHITECTURE.md), [RUNTIME.md](RUNTIME.md), [SELINUX_RUNTIME_VALIDATION.md](SELINUX_RUNTIME_VALIDATION.md)

---

## Implementation gate

**No P1.1 bootstrap code until [RUNTIME_CONTRACTS.md](RUNTIME_CONTRACTS.md) is accepted.**

Architecture is frozen at contract level. Implementation is mechanical after P0.

## Strategic decision: Direction B

**Do not patch Storage/Network/Services directly.**

The current dashboard gap (empty storage, network, and services data while CPU works) is treated as the **first validation case** for the new diagnostics layer — not the next development task.

### Rationale

| Observation | Implication |
|-------------|-------------|
| Collector logic passes fixture tests | Code is likely sound; environment restrictions are suspect |
| CPU works; platform-heavy collectors do not | Divergence is at permissions/backends, not render/load |
| Development on unrestricted root VM is unrepresentative | SELinux Enforcing + web-server user is the real target |
| `_health_collect_step` suppresses stderr | Failures are invisible today |

### Policy from this point forward

1. **No implementation** until P0 contracts are accepted.
2. **No new features** until the runtime framework (P1) is complete.
3. **No collector rewrites** until `glintctl doctor` can explain why each collector succeeds or fails.
4. **SELinux Enforcing** is a permanent design target, not a compatibility layer.
5. **Storage/Network/Services** are revisited only after P1–P3; root cause should then be obvious from diagnostics output.

---

## Runtime stack (target architecture)

Frozen after P1. All subsequent work builds on this stack and [RUNTIME_CONTRACTS.md](RUNTIME_CONTRACTS.md):

```
glint_init()
    ↓
glint_runtime_bootstrap()
    ├── platform_load()
    ├── platform_capabilities_init()
    ├── cache_init()
    ├── state_engine_init()
    └── logging_init()
    ↓
collector_execution()   (when needed)
    ↓
health()                (when needed)
    ↓
render()                (when needed)
```

Legacy v0.9 globals (`GLINT_CPU`, `GLINT_STORAGE_FS`, etc.) remain during P1–P3 for backward compatibility. P4 migrates collectors to the Runtime State Engine.

---

## Phase status overview

| Phase | Name | Status | Code churn |
|-------|------|--------|------------|
| **Shared** | Shared layer extraction | **Done** | — |
| **P0** | Runtime contracts freeze | **Active** — design only | **None** |
| **P1** | Bootstrap, context, capabilities, cache, state engine | Blocked on P0 | Low |
| **P2** | Runtime doctor + diagnostics | Not started | Low |
| **P3** | Health engine 2.0 | Not started | Medium |
| **P4** | Collector migration | Not started | Medium |
| **P5** | Installer completion | Not started | Low |

---

## P0 — Runtime contracts freeze (design only)

**Goal:** Freeze lifecycle, module ownership, state schema, status vocabulary, capabilities, logging, bootstrap rules, and public API. **No implementation.**

**Deliverable:** [RUNTIME_CONTRACTS.md](RUNTIME_CONTRACTS.md)

| Sub-phase | Contract |
|-----------|----------|
| P0.1 | Runtime lifecycle (single path for CGI, CLI, tests) |
| P0.2 | Module responsibilities (ONLY / NEVER per module) |
| P0.3 | Runtime state schema (`GLINT_STATE_<DOMAIN>_*`) |
| P0.4 | Error vocabulary (`SUCCESS`, `PERMISSION_DENIED`, …) |
| P0.5 | Capability flags (`GLINT_CAP_*`) |
| P0.6 | Logging format (structured pipe-delimited lines) |
| P0.7 | Bootstrap specification (`glint_init` vs `glint_runtime_bootstrap`) |
| P0.8 | Public API surface |

**Exit criteria:**

- [ ] RUNTIME_CONTRACTS.md reviewed and **Accepted**
- [ ] No conflicting lifecycle in RUNTIME.md / ARCHITECTURE.md
- [ ] ROADMAP and TESTING reference P0 gate
- [ ] **Zero** P1.1 implementation PRs merged before acceptance

**Estimated effort:** 1–2 days review; saves future refactors.

---

## P1 — Runtime core (implementation)

**Goal:** Implement frozen contracts. **No collector changes.**

**Blocked until:** P0 accepted.

### P1.1 Bootstrap

Implement lifecycle from [RUNTIME_CONTRACTS.md](RUNTIME_CONTRACTS.md) §P0.1 and §P0.7:

```
glint_init()
    ↓
glint_runtime_bootstrap()
    ↓
glint_platform_init()        # platform_load()
    ↓
glint_capability_init()      # platform_capabilities_init()
    ↓
glint_cache_init()
    ↓
glint_state_init()
    ↓
glint_logger_init()
```

| Deliverable | Location |
|-------------|----------|
| Idempotent bootstrap guard | `runtime/lib/bootstrap/init.sh` |
| Config load with defaults | `runtime/lib/bootstrap/init.sh` |
| Single bootstrap entry | `glint_runtime_bootstrap()` only |
| No collector sourcing in bootstrap | Enforced |

**Exit criteria:**

- [ ] `glint_init` → bootstrap → platform → capabilities → cache runs in documented order every CGI/CLI invocation
- [ ] Bootstrap executes exactly once per process (`GLINT_RUNTIME_BOOTSTRAPPED`)
- [ ] No cache operations before `GLINT_CACHE` is set
- [ ] All CGI entrypoints use identical bootstrap sequence

### P1.2 Capability engine

Implement `GLINT_CAP_*` per [RUNTIME_CONTRACTS.md](RUNTIME_CONTRACTS.md) §P0.5. Immutable after startup.

### P1.3 Runtime context

Implement context block per §P0.3. Module: `runtime/lib/context/`.

### P1.4 State engine

Implement `GLINT_STATE_<DOMAIN>_*` read/write API per §P0.3. Module: `runtime/lib/state/`.

### P1.5 Logging

Implement structured `glint_log()` per §P0.6. Module: `runtime/lib/logging/`.

### P1.6 Trace and diagnostics foundation

Diagnostics layer per [SELINUX_RUNTIME_VALIDATION.md](SELINUX_RUNTIME_VALIDATION.md). Module: `runtime/lib/diagnostics/`. Full doctor UI is P2.

---

## P2 — Runtime Doctor

**Goal:** `glintctl doctor` becomes the primary operator and developer tool for runtime health.

### Target output

```
Platform
  ✓ Architecture     arm64
  ✓ Init               systemd
  ✓ Package Manager    dnf
  ✓ Web Server         nginx
  ✓ SELinux            Enforcing (glint_lite policy installed)

Collectors
  ✓ CPU                /proc/stat — 4 cores, 12% usage
  ✓ Memory             /proc/meminfo — 62% used

  ⚠ Storage
      Backend:          /proc/mounts + per-mount df
      Capability:       HAS_PROC=1 HAS_DF=1
      Permission:       denied (EACCES)
      SELinux:          httpd_t → proc_t
      Fallback:         stat — failed
      Result:           0 filesystems
      Status:           permission_denied

  ⚠ Network
      Backend:          ip / sysfs fallback
      Permission:       ip denied (SELinux Enforcing)
      Fallback:         /sys/class/net — permitted
      Result:           0 interfaces
      Status:           permission_denied

  ⚠ Services
      Backend:          systemd
      Permission:       systemctl denied
      Fallback:         sysv — unavailable
      Result:           0 services
      Status:           permission_denied
```

### Commands

| Command | Scope |
|---------|-------|
| `glintctl doctor` | Full platform + collector diagnostic report |
| `glintctl doctor --runtime` | Collectors and cache only |
| `glintctl doctor --security` | SELinux/AppArmor + context validation |
| `glintctl doctor --collector <name>` | Single collector deep-dive |

**Exit criteria:**

- [ ] Doctor explains Storage/Network/Services failure on Enforcing RHEL without code changes to collectors
- [ ] Output distinguishes `permission_denied` from `unavailable` from `unsupported`
- [ ] Diagnostics CGI panel consumes same data as doctor

---

## P3 — Health Engine 2.0

**Goal:** Rich status vocabulary aligned with [SELINUX_RUNTIME_VALIDATION.md](SELINUX_RUNTIME_VALIDATION.md).

### Level vocabulary

| Level | When |
|-------|------|
| `healthy` | Within warn threshold |
| `warning` | Degraded but operational |
| `critical` | Threshold exceeded or service failed |
| `unavailable` | No usable data; source absent |
| `unsupported` | Platform lacks backend |
| `permission_denied` | MAC or DAC blocked access |

Health engine reads from **diagnostics state** (P1.4) and **runtime state** (P4), not raw empty globals.

**Exit criteria:**

- [ ] Health banner shows `permission_denied` with reason string
- [ ] JSON API exposes status + detail where schema permits
- [ ] Overall health uses worst-known ordering including `permission_denied`

---

## P4 — Collector migration

**Goal:** Migrate collectors one at a time to the unified lifecycle. **Only after P1–P3.**

### Migration order

1. CPU
2. Memory
3. Storage ← first validation case for diagnostics
4. Network
5. Services
6. Logs
7. Health (orchestrator only; aggregation logic in P3)

### Per-collector lifecycle

```
collect()
    ↓
validate()      # classify result → diagnostics + state
    ↓
cache()         # read/write via cache layer
    ↓
json()          # API serialization
    ↓
render()        # HTML fragment
```

Each collector directory:

```
runtime/lib/collectors/<name>/
├── load.sh       # sources all modules
├── collect.sh
├── validate.sh   # NEW — status classification
├── cache.sh
├── json.sh
└── render.sh
```

**Exit criteria per collector:**

- [ ] Adopts full lifecycle; no logic-only-in-`collect.sh`
- [ ] Reports into Runtime State Engine
- [ ] Passes three-environment test matrix (see [TESTING.md](TESTING.md) §8)
- [ ] Doctor shows pass/fail with reason

---

## P5 — Installer completion

**Goal:** Complete installer after runtime is stable.

| Area | Scope |
|------|-------|
| SELinux | Policy install, file contexts, validation |
| AppArmor | Profile install where applicable |
| Web server backends | Apache, nginx, lighttpd, Caddy |
| Package manager backends | apt, dnf, yum, zypper, pacman, apk |
| Upgrade / repair | Preserve config; refresh runtime files |

**Blocked until:** P4 complete; doctor passes on reference Enforcing host.

---

## Runtime State Engine

Fully specified in [RUNTIME_CONTRACTS.md](RUNTIME_CONTRACTS.md) §P0.3. Implemented in P1.4.

Legacy globals (`GLINT_CPU`, etc.) remain as compatibility shims during P1–P3; P4 migrates collectors to write `GLINT_STATE_*` only.

## Testing strategy

Every feature is **done** only after passing **three environments**:

| Environment | Purpose | Typical target |
|-------------|---------|----------------|
| **Developer VM** | Functional correctness, rapid iteration | Debian 12 / Ubuntu 24.04 |
| **Enterprise VM** | SELinux Enforcing, permissions, web-server user | RHEL 9 / Rocky 9 / Alma 9 |
| **Lightweight platform** | Portability, performance, minimal deps | Raspberry Pi OS (ARM) / Alpine |

### Per-phase gates

| Phase | Developer VM | Enterprise VM | Lightweight |
|-------|--------------|---------------|-------------|
| P1 | Bootstrap + context unit tests | Doctor context on Enforcing | ARM smoke: `glint_init` |
| P2 | Doctor output fixtures | Full doctor on Enforcing CGI user | Doctor on Pi |
| P3 | Health level unit tests | `permission_denied` visible in banner | Health API on Pi |
| P4 | Per-collector fixtures | Each collector on Enforcing | Each collector on Pi/Alpine |
| P5 | Install dry-run | Fresh install Enforcing | Install on Pi/Alpine |

---

## Validation case: Storage / Network / Services

**Current symptom:** Dashboard shows empty storage table, no network interfaces, no services; CPU and memory work.

**Do not fix by editing collector gather logic yet.**

### Resolution path

```
P1.4  Add diagnostics hooks → record why gather returns empty
P2    glintctl doctor → show permission/backend/fallback chain
P3    Health banner → permission_denied with reason (not blank unavailable)
P4.3  Migrate storage collector → state engine + validate()
P4.4  Migrate network
P4.5  Migrate services
      → Re-test on Enforcing RHEL; doctor explains any remaining gap
```

If doctor shows `permission_denied` with SELinux context → installer/policy fix (P5), not collector rewrite.

If doctor shows `unsupported` → platform backend gap → BACKENDS.md work.

If doctor shows `SUCCESS` with zero data → then and only then → collector logic bug.

---

## Legacy phase map (superseded)

The original P1–P8 plan (collector split first) is **superseded** by this roadmap:

| Old phase | New home |
|-----------|----------|
| P1 Runtime bootstrap | **P1.1** (expanded) |
| P2 Collector split | **P4** (deferred) |
| P3 Platform backends | **P1.2** + **P5** |
| P4 CGI + render | **P4** render stage |
| P5 Installer | **P5** |
| P6 Security split | **P1.4** + **P5** |
| P7 Integration tests | **Testing strategy** (three environments) |
| P8 Documentation | Ongoing |

Partial P2 work (collector directories with v0.9 logic in `collect.sh`) remains as **migration starting point** for P4 — not production-complete.

---

## Related documents

| Document | Role |
|----------|------|
| [RUNTIME_CONTRACTS.md](RUNTIME_CONTRACTS.md) | **Frozen** lifecycle, state, API contracts (P0) |
| [ARCHITECTURE.md](ARCHITECTURE.md) | Product boundaries, directory layout |
| [RUNTIME.md](RUNTIME.md) | Runtime module specifications |
| [SELINUX_RUNTIME_VALIDATION.md](SELINUX_RUNTIME_VALIDATION.md) | Mandatory Enforcing-environment contract |
| [TESTING.md](TESTING.md) | Test layout and three-environment gates |
| [SECURITY.md](SECURITY.md) | Installer vs runtime security split |
| [INSTALLER.md](INSTALLER.md) | P5 installer scope |
