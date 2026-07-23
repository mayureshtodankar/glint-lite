# SELinux support for Glint Lite

Glint Lite supports SELinux Enforcing mode on Enterprise Linux distributions such as
RHEL, Rocky Linux, AlmaLinux, Fedora, and openSUSE with SELinux enabled.

## Architecture overview

```text
Apache (httpd_t)
  └─ executes CGI scripts (httpd_sys_script_t) labelled httpd_sys_script_exec_t
       ├─ reads application tree (httpd_sys_content_t)
       ├─ reads /proc for CPU, memory, mounts (proc_t) via collectors
       ├─ executes utilities: ip, df, awk, systemctl (bin_t / shell_exec_t)
       └─ writes cache under data/ (httpd_sys_rw_content_t via file contexts)
```

Type enforcement (`glint_lite.pp`) and file contexts (`semanage fcontext`) are
**separate**. Cache write access is granted by correct labels on `data/`, not by
broad write rules in the Glint module.

## Runtime philosophy

1. **Avoid** accessing kernel-protected resources when a userspace alternative exists.
2. **Filter** pseudo filesystems and virtual mounts before running `df`.
3. **Degrade** gracefully — classify restrictions accurately (`permission_denied` ≠ `unavailable`).
4. **Shrink** policy — collectors were hardened to eliminate `proc_net_t` and `sysfs_t` rules.
5. **Never** disable SELinux (`setenforce 0`) for monitoring.

**Mandatory design contract:** [SELINUX_RUNTIME_VALIDATION.md](SELINUX_RUNTIME_VALIDATION.md) defines production assumptions, failure classification, trace requirements, logging, backend validation, and acceptance criteria. All runtime and collector work must comply.

Collectors use:

| Data | Primary source | Avoided under Enforcing |
|------|----------------|-------------------------|
| Network interfaces | `ip`, `ethtool`, `iw` | `/proc/net/*`, `/sys/class/net` |
| Storage | `/proc/mounts` + per-mount `df` | pseudo-fs bulk `df` |
| CPU / memory | `/proc/cpuinfo`, `/proc/meminfo` | — (requires `proc_t`) |
| Init detection | `/run/systemd/system` | `/proc/1/comm` |

See also: [COMMAND_DEPENDENCIES.md](COMMAND_DEPENDENCIES.md)

## Policy vs file contexts

| Component | Tool | Purpose |
|-----------|------|---------|
| **SELinux policy module** | `semodule -i glint_lite.pp` | Type enforcement: what CGI scripts may read/execute |
| **File contexts** | `semanage fcontext` + `restorecon` | Filesystem labels: which paths Apache may write |

Glint Lite does **not** ship Apache file contexts inside the policy module. File
contexts are configured by the installer using `semanage fcontext`.

### Why `restorecon` alone is insufficient

`restorecon` applies **existing** context mappings. It does not create them.

```sh
semanage fcontext -a -t httpd_sys_rw_content_t '/opt/glint-lite/data(/.*)?'
restorecon -Rv /opt/glint-lite
```

## Install

```sh
sudo sh installer/install.sh --selinux-policy
```

or:

```sh
cd extras/selinux
sudo GLINT_INSTALL_DIR=/opt/glint-lite ./install.sh
```

## File context mappings

| Path | SELinux type |
|------|--------------|
| `${INSTALL_DIR}/cgi-bin` | `httpd_sys_script_exec_t` |
| `${INSTALL_DIR}/static` | `httpd_sys_content_t` |
| `${INSTALL_DIR}/lib` | `httpd_sys_content_t` |
| `${INSTALL_DIR}/config` | `httpd_sys_content_t` |
| `${INSTALL_DIR}/data` | `httpd_sys_rw_content_t` |

## Policy scope

The `glint_lite` module grants only:

- Apache CGI execution for labelled scripts
- Read-only access to `/proc` for CPU, memory, mount, and uptime collectors
- Execute access for standard monitoring utilities (`ip`, `df`, `systemctl`, etc.)
- Cache read/write on `httpd_sys_rw_content_t` (`data/`)
- Optional rules for types that differ by distro (`dosfs_t`, `boot_t`,
  `home_root_t`, `proc_net_t`, …) — wrapped in `optional {}` so `semodule -i`
  succeeds when a type is absent (e.g. SUSE vs RHEL)

It does **not** grant write access to arbitrary types.

## Authoritative policy source

Keep `extras/selinux/glint-lite.te` as the production policy in Git.

| Tool | Role |
|------|------|
| `glint-lite.te` | **Authoritative** — all production allow rules |
| `audit2allow` | **Diagnostic only** — discover gaps after AVC review |
| `audit2allow -M` output | **Never** deploy verbatim as production policy |

### Policy maintenance process

1. Clear or rotate audit log on test host.
2. Exercise dashboard and all APIs under Enforcing.
3. Run `tools/selinux/avc-audit.sh` to classify denials.
4. For each **Policy gap**, add a minimal commented rule to `glint-lite.te`.
5. For **Runtime bug**, fix the collector — do not expand policy.
6. For **Incorrect file label**, fix `semanage fcontext` + `restorecon`.
7. Rebuild: `cd extras/selinux && ./build.sh && sudo semodule -i glint_lite.pp`

## Verification

### Doctor (recommended)

```sh
glintctl doctor --security
```

Reports: SELinux mode, policy module/version, file context mappings, applied labels,
writable cache, AVC count, last AVC timestamp, expected contexts, and recommendations.

### Manual checks

```sh
semodule -l | grep glint
semanage fcontext -l | grep /opt/glint-lite
ls -Zd /opt/glint-lite/{cgi-bin,static,data}
```

## AVC troubleshooting

```sh
# Classify recent denials
sudo tools/selinux/avc-audit.sh --since recent --install-dir /opt/glint-lite

# Raw AVC search
sudo ausearch -m avc -ts recent
```

| Classification | Action |
|----------------|--------|
| Runtime bug | Fix collector filtering; do not add policy |
| Policy gap | Add minimal rule to `glint-lite.te` after review |
| Incorrect file label | `semanage fcontext` + `restorecon` |
| Expected denial | Document and ignore (pseudo-fs, etc.) |
| Unknown | Manual review with `ausearch -m avc -c comm` |

## Enterprise deployment checklist

- [ ] SELinux Enforcing (`getenforce` → `Enforcing`)
- [ ] `glint_lite` module installed (`semodule -l | grep glint`)
- [ ] File context mappings present (`semanage fcontext -l`)
- [ ] Labels applied (`ls -Zd` shows expected types)
- [ ] Cache writable by Apache user (`glintctl doctor --security`)
- [ ] APIs return valid JSON under Enforcing
- [ ] AVC audit shows no **Runtime bug** class after workload test
- [ ] Policy changes reviewed in Git (`glint-lite.te`), not auto-generated modules

## Common administrator mistakes

| Mistake | Symptom | Fix |
|---------|---------|-----|
| `restorecon` without `semanage fcontext` | Labels unchanged | Add fcontext mappings first |
| Pasting `audit2allow` output into production | Over-broad policy | Merge minimal rules into `.te` manually |
| Labelling only `data/` but not `cgi-bin/` | CGI execution denials | Label full install tree |
| Adding write rules to `glint-lite.te` for cache | Unnecessary TE expansion | Use `httpd_sys_rw_content_t` on `data/` |
| `setenforce 0` for monitoring | Security compliance failure | Harden collectors instead |

## Distribution notes

| Distribution | SELinux default | Notes |
|--------------|-----------------|-------|
| RHEL 9 / 10, Rocky, Alma | Enforcing | Primary target; `iproute2` standard |
| Fedora | Enforcing | Same policy approach as RHEL |
| openSUSE Leap / SLES | Enforcing (when enabled) | Apache templates use shared API routes |
| Debian / Ubuntu | AppArmor default | SELinux optional; doctor reports Not Present |

Cross-platform JSON and dashboard output should be identical; only metric availability
may differ when optional tools (`ethtool`, `iw`, `sensors`) are absent.

## Removal

```sh
sudo semodule -r glint_lite
sudo semanage fcontext -d '/opt/glint-lite/data(/.*)?'
# ... remove other fcontext entries
```

## Related files

```text
docs/SELINUX_RUNTIME_VALIDATION.md  Mandatory runtime validation contract (Enforcing)
extras/selinux/glint-lite.te         Authoritative type enforcement
extras/selinux/build.sh              Build glint_lite.pp
extras/selinux/install.sh            Install module and configure contexts
runtime/lib/security/selinux.sh      Runtime verification helpers
tools/selinux/avc-audit.sh           AVC classification helper
docs/COMMAND_DEPENDENCIES.md         Runtime command inventory
```
