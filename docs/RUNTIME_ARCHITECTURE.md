# Glint Lite Runtime Architecture

This document describes how Glint Lite collectors produce runtime state for the
dashboard, JSON APIs, and `glintctl`. It covers cache ownership, read/write
modes, and trace diagnostics.

## Overview

All runtime paths share the same shell libraries under `lib/`. CGI entry points
source collectors, call `glint_init`, run collectors, then serialize in-memory
globals to HTML or JSON. No collector should destroy valid in-memory state
because a cache write failed, and stale cache must not overwrite fresher
discovery output.

```
Dashboard / Health API / glintctl doctor --runtime
    -> collect_health_data()
        -> per-collector steps (isolated; failures do not abort others)

Services API / glintctl services
    -> collect_services 0 read
    -> get_services_json()

Storage API / dashboard storage panel
    -> get_storage_filesystems()
    -> get_storage_json() / render_storage_section()
```

## Cache versioning

`COLLECTOR_VERSION` in `lib/common.sh` is the single version stamp for collector
caches. `cache_valid()` rejects entries whose stored version does not match.
`cache_write()` defaults to `COLLECTOR_VERSION` when no version is passed.

Every collector must read and write using the same version. Bump
`COLLECTOR_VERSION` when cache body format or collector semantics change.

## Read mode vs write mode

| Collector | Default (dashboard/health) | API / read-only user |
|-----------|---------------------------|----------------------|
| Services  | `collect_services` (write when cache writable) | `collect_services 0 read` |
| Storage   | `get_storage_filesystems` writes when non-empty | same |
| Network   | `collect_network` writes blob | same |
| CPU/Memory| collectors write on refresh | same |

**Read mode (services):** discovers live state, populates `GLINT_SERVICE_DATA`
in memory, and returns without requiring cache write permission. Used by the
services API when running as the web server user.

**Write mode (services):** after discovery, persists `svc_detected` and
`svc_status_data`. If write fails, fresh in-memory data is preserved
(`refresh_failed_memory`); stale cache is only loaded when memory is empty.

Health collection uses `collect_services 0 read` so dashboard and health API
match the services API without needing cache write access.

## Services pipeline

```
collect_services [force] [read]
    -> cache hit (valid TTL + version + signatures)
    -> discovery (_services_discover)
    -> optional cache load if signatures match
    -> _build_service_status_data
    -> [write mode] _services_write_caches
    -> GLINT_SERVICE_DATA (memory)
        -> get_services_json / render_services_section / health
```

Globals:

- `GLINT_SVC_DETECTED` — discovered unit names
- `GLINT_SERVICE_DATA` — `name|status` lines
- `GLINT_SVC_CACHE_STATE` — `read_ok`, `read_ok_memory`, `refresh_ok`, etc.

Cache keys: `svc_detected`, `svc_status_data` (+ `.sig` sidecars).

## Storage pipeline

```
get_storage_filesystems
    -> cache hit (non-empty body, valid version)
    -> _storage_collect_from_mounts
        -> /proc/mounts
        -> is_monitorable_filesystem (platform/filesystem.sh)
        -> per-mount platform_df -kP <mount>
        -> stat -f fallback on failure
    -> cache_write (only when non-empty)
    -> GLINT_STORAGE_FS
```

Rules:

- `/`, `/boot`, and `/boot/efi` are monitored when present.
- Pseudo filesystem types (tmpfs, proc, selinuxfs, …) are excluded; `vfat` is
  not pseudo.
- Global `df` is never executed.

## Network pipeline

```
collect_network
    -> cache hit (network_blob)
    -> _read_iface_ip_map (ip or /proc fallbacks)
    -> _pick_primary_iface, gateway, DNS, link status
    -> GLINT_NET_SUMMARY, GLINT_NET_IFACES
    -> cache_write network_blob
```

Under SELinux Enforcing, `platform_network_use_ip()` may be false; proc/sysfs
fallbacks still populate interface, IP, gateway, and link status.

Health treats **offline** only when there is no interface or the link is
genuinely disconnected. Unknown IP with a known interface is **warning**, not
offline.

## Health pipeline

```
collect_health_data
    -> System, CPU, Memory, Storage, Network
    -> Services (read mode)
    -> Activity
    -> _compute_health_levels
```

Levels: `ok`, `warning`, `critical`, `offline`, `unavailable`.

- `unavailable` — collector could not produce data (empty storage, empty
  services, network summary missing but not truly offline).
- `offline` — network genuinely down (no interfaces or disconnected link).

## Trace mode

Set `GLINT_TRACE=1` to emit concise diagnostics to stderr (Apache error log for
CGI). Trace output never affects JSON or HTML.

Examples:

```text
glint-trace [services]: discovery count=28 mode=read
glint-trace [storage]: accepted mount / (xfs)
glint-trace [network]: summary primary=enp2s0 ip=172.16.56.131 gateway=172.16.56.2
glint-trace [health]: services count=28 state=read_ok
```

`DEBUG=1` / `GLINT_DEBUG=1` enable broader `glint_debug` messages.

## Verification

```sh
glintctl doctor --runtime
```

Reports detected counts for services, storage, and network plus health readiness.

Run regression tests:

```sh
tests/run_tests.sh
```

## Collector responsibilities

| Module | Owns | Cache key(s) |
|--------|------|--------------|
| `lib/services.sh` | Service discovery and status | `svc_detected`, `svc_status_data` |
| `lib/storage.sh` | Filesystem usage | `storage_fs` |
| `lib/network.sh` | Interfaces, routing, DNS | `network_blob` |
| `lib/cpu.sh` | CPU usage and temperature | `cpu_info`, `cpu_usage`, … |
| `lib/memory.sh` | Memory metrics | `memory_info` |
| `lib/health.sh` | Aggregated health levels | none (derived) |

Platform filtering and safe command execution live in `lib/platform/`.
