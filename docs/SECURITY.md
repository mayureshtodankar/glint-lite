# Glint Lite v1.0 — Security Design

> This document defines the security architecture implemented in Glint Lite v1.0. It is the authoritative reference for runtime security reporting, installer security configuration, and supported mandatory access control (MAC) frameworks.

**Status:** Implemented for v1.0 (installer configures; runtime reports)  
**License:** GNU Affero General Public License v3 — see [LICENSE](../LICENSE) and [NOTICE](../NOTICE)  
**Companion:** [ARCHITECTURE.md](ARCHITECTURE.md), [INSTALLER.md](INSTALLER.md), [RUNTIME_CONTRACTS.md](RUNTIME_CONTRACTS.md)

This document defines how SELinux and AppArmor responsibilities are split between Installer and Runtime.

**Mandatory companion:** [SELINUX_RUNTIME_VALIDATION.md](SELINUX_RUNTIME_VALIDATION.md) — production assumptions, failure classification, trace/logging, and acceptance criteria for hardened environments.

**Runtime API:** `runtime_security_status` / `runtime_security_field` in `runtime/lib/security/status.sh` (single source of truth for About, Diagnostics, and `glintctl doctor`).

---

## Security Philosophy

Glint Lite follows a least-privilege, read-only monitoring model.

Core principles:
- Runtime never modifies the operating system security configuration.
- Installer performs security configuration only when explicitly required.
- Mandatory access control frameworks are supported rather than bypassed.
- Capability detection and graceful degradation are preferred over elevated privileges.
- Disabling SELinux or AppArmor is never recommended as a solution.

Glint Lite assumes the underlying operating system, web server, and installed packages are trusted, properly configured, and regularly maintained. The project complements operating system security but does not replace system hardening, vulnerability management, or timely security updates.

## 1. Core principle

```
┌──────────────────────────────────────────────────────────────┐
│  INSTALLER                        RUNTIME                    │
│  Configure security               Report security state      │
│  Install policies/profiles        Never mutate policy        │
│  Set file contexts                Never run semodule          │
│  Validate post-config             Query mode + impact        │
└──────────────────────────────────────────────────────────────┘
```

Runtime answers: *"What is the security posture and how does it affect monitoring?"*  
Installer answers: *"How do we configure the host so Glint works under confinement?"*

---

## 2. SELinux

### 2.1 Runtime (`runtime/lib/security/selinux.sh`)

**Read-only** functions:

| Function | Purpose |
|----------|---------|
| `selinux_mode` | Enforcing / Permissive / Disabled |
| `selinux_policy_installed` | Glint policy module present |
| `selinux_contexts_ok <dir>` | Data/cache contexts correct |
| `selinux_cache_writable <dir>` | Web user can write cache |
| `selinux_monitoring_impact` | e.g., `ip` blocked → proc fallbacks |
| `selinux_status_label` | Human-readable summary for diagnostics |

Uses `HAS_SELINUX` from capabilities. Falls back gracefully when SELinux absent.

**Forbidden in runtime:**
- `semodule -i`
- `semanage fcontext`
- `restorecon`
- Policy compilation

### 2.2 Installer (`installer/lib/security/selinux.sh`)

**Mutating** functions:

| Function | Purpose |
|----------|---------|
| `selinux_install_policy` | Build/install from `extras/selinux/` |
| `selinux_configure_contexts <dir>` | fcontext + restorecon |
| `selinux_validate <dir>` | Post-config verification |
| `selinux_detect` | Populate installer summary variables |

Sources policy artifacts from `extras/selinux/`:
- `glint-lite.te`
- `build.sh` → `glint_lite.pp`
- `install.sh` (invoked by installer module)

Installer security configuration is idempotent. Reinstall, repair, and upgrade operations must safely validate and reuse existing policy configuration without creating duplicate rules or contexts.

**Must not** source `runtime/lib/security/selinux.sh`.

### 2.3 Shared detection only

`shared/platform/detect.sh` may expose:

```sh
platform_selinux_present    # 0/1
platform_selinux_mode       # string
```

Both products use this; neither duplicates `getenforce` parsing.

### 2.4 Diagnostics integration

- Dashboard diagnostics page: runtime `selinux_status_label`
- Installer summary: installer `selinux_detect` output
- `glintctl report`: runtime read-only bundle

### 2.5 AVC audit tool

`tools/selinux/avc-audit.sh` remains a **developer/operator tool**, not part of runtime or installer core. Documents in `extras/selinux/README.md`.

---

## 3. AppArmor

### 3.1 Runtime (`runtime/lib/security/apparmor.sh`)

**Read-only:**

| Function | Purpose |
|----------|---------|
| `apparmor_enabled` | AA framework active |
| `apparmor_profile_loaded` | Glint profile in enforce/complain mode |
| `apparmor_monitoring_impact` | Blocked commands list (best effort) |
| `apparmor_status_label` | Diagnostics string |

Uses `HAS_APPARMOR` from capabilities.

### 3.2 Installer (`installer/lib/security/apparmor.sh`)

**Mutating:**

| Function | Purpose |
|----------|---------|
| `apparmor_install_profile` | Deploy from `extras/apparmor/` |
| `apparmor_reload` | `apparmor_parser -r` |
| `apparmor_validate` | Confirm profile loaded |
| `apparmor_detect` | Installer summary |

New artifacts:

```
extras/apparmor/
├── glint-lite              # Profile
├── README.md
└── install.sh              # Standalone helper (optional)
```

### 3.3 Priority

On hosts with both SELinux and AppArmor (rare), installer configures both if enabled. Runtime reports both independently.

If neither SELinux nor AppArmor is present, runtime reports `None` as the active security backend and continues normal operation.

---

## 4. Capability flags

| Flag | Set by | Used by |
|------|--------|---------|
| `HAS_SELINUX` | capabilities/probe.sh | Runtime collectors, runtime security |
| `HAS_APPARMOR` | capabilities/probe.sh | Runtime collectors, runtime security |

Installer detection for install decisions uses `shared/platform/detect.sh` at install time (separate process — capabilities not shared with future runtime).

Capability detection executes once during runtime bootstrap and serves as the single source of truth for runtime security feature availability.

---

## 5. Impact on collectors

When SELinux Enforcing blocks `ip`:

```
platform_network_use_ip → false (runtime/lib/platform/commands.sh)
network/collect.sh → /proc/net/* or /sys fallbacks when permitted
Health: unknown IP + known iface → warning (not unavailable)
Diagnostics: report ip_denied + fallback state (not collapsed to empty)
```

When `/proc` or `systemctl` access is denied:

```
Collector classifies result → permission_denied (not unavailable)
Trace (GLINT_TRACE=1) → path, errno, domain context, AVC hint
Log → structured entry in glint.log
Dashboard → valid response with classified status
```

When cache directory lacks write context:

```
services/collect.sh → read mode (no cache write)
Health: services still populated in memory when backend permits
Diagnostics: selinux_cache_writable → No; result → permission_denied for cache write only
```

Installer fix: `selinux_configure_contexts` during install.

See [SELINUX_RUNTIME_VALIDATION.md](SELINUX_RUNTIME_VALIDATION.md) §4–7 for full backend validation matrix.

---

## 6. HTTP and access security (unchanged)

Not MAC frameworks — configured by installer, enforced by runtime:

| Feature | Installer sets | Runtime enforces |
|---------|----------------|------------------|
| HTTP Basic Auth | `htpasswd`, `HTTP_AUTH=1` | `bootstrap/access.sh` |
| LAN-only | `LAN_ONLY=1` | Client IP check |
| CGI permissions | `filesystem/permissions.sh` | — |
| Runtime diagnostics | — | Reports authentication and security state only |

---

## 7. Threat model notes

- Glint Lite is a **read-only monitoring** tool; no remote code execution surface beyond configured CGI
- Installer runs as root — validation before reload prevents broken web server configs
- Policy modules grant minimum privileges for CGI user to read `/proc`, `/sys`, init status
- No secrets in repository; `htpasswd` generated at install
- Runtime never installs packages or modifies services.
- Runtime never changes filesystem labels or security policy.
- Installer validates configuration before reloading supported web servers.
- Security failures degrade gracefully and are classified through Runtime State.

---

## 8. Testing

| Test | Layer |
|------|-------|
| `tests/runtime/test_selinux_status.sh` | Runtime read-only mocks |
| `tests/installer/test_selinux_install.sh` | Fixture: mock semodule |
| `tests/installer/test_apparmor_install.sh` | Fixture: mock apparmor_parser |
| Integration (RHEL Enforcing) | Manual / CI VM |

---

## 9. Acceptance criteria

- [ ] Zero `semodule` / `restorecon` calls under `runtime/`
- [ ] Zero collector logic under `installer/lib/security/`
- [ ] Runtime diagnostics accurate on Permissive and Enforcing hosts
- [ ] Fresh install on RHEL Enforcing configures contexts automatically
- [ ] v0.9 SELinux behavior preserved or improved
- [ ] [SELINUX_RUNTIME_VALIDATION.md](SELINUX_RUNTIME_VALIDATION.md) §11 compliance verified on RHEL Enforcing VM
- [ ] `permission_denied` reported distinctly from `unavailable` in health and diagnostics
- [ ] No runtime documentation or error suggests disabling SELinux


---

## Related Documents

- ARCHITECTURE.md
- RUNTIME.md
- INSTALLER.md
- BACKENDS.md
- RUNTIME_CONTRACTS.md
- SELINUX_RUNTIME_VALIDATION.md
- PLATFORM_SUPPORT.md

Together these documents define the complete Glint Lite v1.0 security architecture.
