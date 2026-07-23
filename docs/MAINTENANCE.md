# Glint Lite — Doctor & Repair Framework

Maintenance utilities for administrators. Not part of the monitoring collector runtime.

## Commands

```text
glintctl doctor
glintctl repair permissions
glintctl repair cache
glintctl repair runtime
glintctl repair webserver
glintctl repair security
glintctl repair all
```

## Separation

| Command | Behavior |
|---------|----------|
| `doctor` | Read-only. Reports problems. Never modifies the system. |
| `repair` | Write. Safe, idempotent fixes only. |

## Repair rules

Repairs **must never**:

- Overwrite configuration
- Remove user data or logs
- Disable SELinux or AppArmor (`setenforce 0` forbidden)
- Reinstall packages
- Rewrite user-customized web server configuration

## `repair all` order

1. permissions  
2. cache  
3. runtime  
4. security  
5. webserver  
6. verification (`glintctl doctor`)

Running twice must produce no unnecessary changes.

## Implementation

| Path | Role |
|------|------|
| `runtime/lib/maintenance/` | Doctor + repair modules |
| `runtime/glintctl` | CLI dispatch |

Doctor consumes Runtime Contracts (state, diagnostics, platform abstractions). Collectors are probed via `diagnostics_probe_all`, not reimplemented.
