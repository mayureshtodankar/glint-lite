# Glint Lite v1.0 — SELinux-Aware Runtime Validation

**Status:** Mandatory design contract  
**Companion:** [SECURITY.md](SECURITY.md), [RUNTIME.md](RUNTIME.md), [TESTING.md](TESTING.md), [SELINUX.md](SELINUX.md)

This document is **not** a request to disable or bypass SELinux.

Glint Lite v1.0 must be designed to operate correctly on systems where SELinux is in **Enforcing** mode. SELinux support is a **first-class requirement** for the runtime, installer, and diagnostics.

Development on an unrestricted root VM is **not representative** of production. Hardened enterprise Linux (RHEL, Rocky Linux, AlmaLinux, Oracle Linux, Fedora, and openSUSE with SELinux enabled) is the primary deployment target.

---

## 1. Production environment assumption

Unless explicitly documented otherwise, assume the following production configuration:

| Parameter | Value |
|-----------|-------|
| SELinux | **Enforcing** |
| Runtime user | `glint`, `www-data`, or `apache` (web server account) |
| Privileges | **No root** |
| Execution model | CGI executed by web server |
| Security posture | Least-privilege execution |

Do **not** assume unrestricted access to:

- `/proc`
- `/sys`
- `/run`
- `/etc`
- systemd D-Bus
- Network configuration utilities
- Journal
- Temporary directories

Every collector must tolerate permission restrictions gracefully.

---

## 2. Investigation requirements

Before modifying any collector, determine whether failures are caused by:

1. SELinux policy
2. Linux permissions (DAC)
3. Missing capabilities
4. Unsupported platform
5. Collector logic

**Do not assume collector logic is at fault** when a metric is empty. Root-cause analysis must distinguish environment restrictions from code defects.

Recommended investigation order:

```
Environment restriction?
  ├── SELinux AVC / domain context
  ├── File permissions (EACCES / EPERM)
  ├── Capability probe result (HAS_*)
  └── Init/backend availability
Collector logic?
  └── Only after environment ruled out
```

---

## 3. Runtime diagnostics — status vocabulary

Runtime diagnostics must distinguish between these states. They are **not interchangeable**.

Canonical status strings are defined in [RUNTIME_CONTRACTS.md](RUNTIME_CONTRACTS.md) §P0.4. Health display levels map from those strings as follows:

| Status (state/diagnostic) | Meaning |
|---------------------------|---------|
| `SUCCESS` | Metric collected successfully |
| `WARNING` | Metric collected with degraded or uncertain quality |
| `CRITICAL` | Metric collected; value exceeds configured threshold |
| `UNAVAILABLE` | Source absent or not applicable on this platform |
| `UNSUPPORTED` | Platform lacks the required backend entirely |
| `PERMISSION_DENIED` | Access blocked by MAC (SELinux/AppArmor) or DAC |

**Permission denied is not the same as unavailable.**

### Example (temperature)

Incorrect:

```
Temperature: Unavailable
```

Correct:

```
Temperature: PermissionDenied
SELinux prevented reading thermal sensors.
```

Diagnostics, health banner, and `glintctl doctor` must surface the distinction.

---

## 4. Collector behaviour — failure classification

Each collector must classify failures. Do **not** collapse every failure into an empty dataset.

### Required result codes (per collector operation)

| Code | Meaning |
|------|---------|
| `SUCCESS` | Data collected |
| `UNSUPPORTED` | Backend not present on this platform |
| `PERMISSION_DENIED` | Access blocked (SELinux, AppArmor, or DAC) |
| `UNAVAILABLE` | Source exists but returned no usable data |

Collectors may still return partial data when some operations succeed and others fail. Empty output with no classified reason is **non-compliant**.

### Implementation guidance

- Record the classification in collector globals (e.g. `GLINT_STORAGE_STATUS`, `GLINT_STORAGE_STATUS_REASON`).
- Health aggregation must map `permission_denied` to a distinct health level and detail string.
- JSON APIs must expose status and reason where v0.9 schema allows extension; internal diagnostics must always include them.

---

## 5. SELinux trace mode

When `GLINT_TRACE=1`, collectors must report every denied operation with enough context to diagnose policy gaps without disabling SELinux.

### Example trace output

```
glint-trace [storage]: Reading /proc/mounts
glint-trace [storage]: Permission denied (EACCES)
glint-trace [storage]: SELinux context: httpd_t
glint-trace [storage]: Target context: proc_t (expected)
glint-trace [storage]: Possible SELinux denial — check: ausearch -m avc -ts recent
```

Trace output goes to **stderr only**. It must never affect stdout (HTML/JSON).

---

## 6. Runtime logging

Whenever a collector returns zero results, record a structured log entry:

| Field | Example |
|-------|---------|
| Collector | `Services` |
| Backend | `systemd` |
| Result | `PermissionDenied` |
| Fallback attempted | `yes` |
| Fallback succeeded | `no` |
| Detail | `systemctl list-units: EACCES` |

Log destination: `${GLINT_DATA}/glint.log` (best effort; must not fail the request).

This applies even when the dashboard renders an empty table — the log must explain **why**.

---

## 7. Backend validation matrix

Diagnostics (`glintctl doctor`, diagnostics CGI) must report backend availability and restriction state for each collector domain.

### Storage

| Check | Report value |
|-------|--------------|
| `/proc/mounts` readable | `proc_readable` / `proc_blocked` |
| `df` available (per-mount) | `df_available` / `df_denied` |
| `stat` fallback usable | `stat_fallback_ok` / `stat_fallback_failed` |
| `findmnt` available | `findmnt_available` / `findmnt_absent` (informational only; not required) |

### Network

| Check | Report value |
|-------|--------------|
| `ip` command usable | `ip_usable` |
| `ip` denied (SELinux or DAC) | `ip_denied` |
| sysfs fallback active | `sysfs_fallback` |
| proc fallback active | `proc_fallback` |
| Active interfaces discovered | count + `none` if zero |

### Services

| Check | Report value |
|-------|--------------|
| Backend detected | `systemd` / `openrc` / `sysv` / `runit` / `s6` / `unknown` |
| Backend usable | `backend_ok` |
| Permission denied | `permission_denied` |
| Backend unavailable | `backend_unavailable` |

---

## 8. SELinux-specific validation

When SELinux is detected, diagnostics must record:

| Item | Source |
|------|--------|
| Mode | `getenforce` or `/sys/fs/selinux/enforce` |
| Full status | `sestatus` (when available) |
| SELinux mode | Enforcing / Permissive / Disabled |
| Current domain | Process context of CGI or `glintctl` |
| Executable context | `ls -Z` on CGI script |
| Data directory context | `ls -Zd` on `${GLINT_DATA}` |
| CGI context | Apache/httpd domain (e.g. `httpd_t`) |

Implemented in `runtime/lib/security/selinux.sh`; surfaced via `glintctl doctor --security` and diagnostics panel.

---

## 9. AVC awareness

When tracing is enabled and an operation fails with `EACCES` or `EPERM`:

1. Determine whether an SELinux denial is **likely** (SELinux present + Enforcing + known restricted domain).
2. If likely, suggest:

   ```
   Possible SELinux denial.
   Check:
     ausearch -m avc -ts recent
   or:
     journalctl -t setroubleshoot
   ```

3. Do **not** automatically label every permission error as SELinux-related unless there is supporting evidence (SELinux active, AVC correlation, or `glintctl doctor --security` impact report).

Use `tools/selinux/avc-audit.sh` for structured AVC classification during policy maintenance.

---

## 10. Runtime philosophy

Glint Lite must **never** recommend:

- `setenforce 0`
- Disabling SELinux

to solve runtime problems.

The correct response to a restriction is:

1. **Detect** the restriction
2. **Classify** the restriction (`permission_denied` vs `unsupported` vs `unavailable`)
3. **Report** the restriction in diagnostics, trace, and logs
4. **Continue operating** with reduced functionality where possible

Installer responsibility: configure policy and file contexts so restrictions are minimized. Runtime responsibility: behave correctly when restrictions remain.

---

## 11. Acceptance criteria

The runtime is considered **SELinux-compliant** only if it behaves correctly on all of the following:

| Environment | Expected result |
|-------------|-----------------|
| SELinux Disabled | Full functionality |
| SELinux Permissive | Full functionality; AVCs logged where applicable |
| SELinux Enforcing (correct policy) | Full functionality |
| SELinux Enforcing (restricted policy) | Graceful degradation with accurate `permission_denied` reporting |
| AppArmor Enforcing | Graceful degradation using the same status vocabulary |
| No MAC framework | Full functionality |

### Compliance checklist

- [ ] Empty collector output always has a classified reason in trace/log
- [ ] `permission_denied` distinct from `unavailable` in health and diagnostics
- [ ] `GLINT_TRACE=1` reports denied operations with context
- [ ] No documentation or error message suggests disabling SELinux
- [ ] Dashboard and APIs return valid responses (not 500) under restriction
- [ ] Integration tests pass on RHEL Enforcing with web-server user (not root)

---

## 12. Collector development lifecycle requirement

**Every new collector** introduced in Glint Lite must be tested in **both**:

1. A standard Linux environment (developer workstation or CI)
2. A **hardened SELinux Enforcing** environment (RHEL-family VM or container with `httpd`/`nginx` CGI user)

before it can be considered production-ready.

This ensures SELinux compatibility is part of the development lifecycle, not an afterthought.

### Minimum test matrix per collector

| Test | Environment |
|------|-------------|
| Unit tests with fixtures | CI (any OS) |
| Integration with `GLINT_TEST_MODE=1` | CI |
| CGI smoke test as web-server user | RHEL Enforcing VM |
| `glintctl doctor` backend report | RHEL Enforcing VM |
| AVC audit after workload | RHEL Enforcing VM (`tools/selinux/avc-audit.sh`) |

See [TESTING.md](TESTING.md) § SELinux integration gates.

---

## 13. Related documents

| Document | Relationship |
|----------|--------------|
| [RUNTIME_CONTRACTS.md](RUNTIME_CONTRACTS.md) | Canonical status vocabulary (§P0.4), logging, lifecycle |
| [SELINUX.md](SELINUX.md) | Policy installation, file contexts, AVC maintenance |
| [SECURITY.md](SECURITY.md) | Installer vs runtime security split |
| [RUNTIME.md](RUNTIME.md) | Bootstrap, collectors, trace, diagnostics |
| [COMMAND_DEPENDENCIES.md](COMMAND_DEPENDENCIES.md) | Command inventory and SELinux impact |
| [BACKENDS.md](BACKENDS.md) | Init and platform backend interfaces |
