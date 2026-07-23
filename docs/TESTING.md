# Glint Lite v1.0 — Testing Strategy

**Status:** Design contract (pre-implementation)  
**Companion:** [ARCHITECTURE.md](ARCHITECTURE.md), [RUNTIME.md](RUNTIME.md), [INSTALLER.md](INSTALLER.md)

This document defines the test suite organization, fixtures, CI strategy, and acceptance gates for v1.0.

**Mandatory:** [SELINUX_RUNTIME_VALIDATION.md](SELINUX_RUNTIME_VALIDATION.md) §12 — every collector must pass both standard CI and SELinux Enforcing integration before production-ready.

**Roadmap:** [ROADMAP.md](ROADMAP.md) — three-environment definition of done (§Testing strategy).

**Contracts:** [RUNTIME_CONTRACTS.md](RUNTIME_CONTRACTS.md) — P0 gate; tests must use frozen status vocabulary only.

---

## 1. Test suite layout

```
tests/
├── run_tests.sh              # Top-level runner
├── runtime/                  # Runtime product tests
│   ├── collectors/
│   │   ├── test_cpu.sh
│   │   ├── test_memory.sh
│   │   ├── test_storage.sh
│   │   ├── test_network.sh
│   │   ├── test_services.sh
│   │   ├── test_logs.sh
│   │   └── test_health.sh
│   ├── test_cache.sh
│   ├── test_capabilities.sh
│   ├── test_bootstrap.sh
│   ├── test_api_routes.sh
│   ├── test_render.sh
│   ├── test_platform_layer.sh
│   └── test_trace.sh
├── installer/                # Installer product tests
│   ├── test_pkg_apt.sh
│   ├── test_pkg_dnf.sh
│   ├── test_webserver_lighttpd.sh
│   ├── test_webserver_nginx.sh
│   ├── test_webserver_apache.sh
│   ├── test_webserver_caddy.sh
│   ├── test_install_dry_run.sh
│   ├── test_repair.sh
│   ├── test_uninstall.sh
│   ├── test_selinux_install.sh
│   ├── test_validation.sh
│   └── test_templates.sh
├── integration/              # End-to-end on real or VM distros
│   ├── debian/
│   ├── rhel/
│   ├── suse/
│   ├── arch/
│   └── alpine/
├── fixtures/                   # Shared mock data
│   ├── proc/
│   ├── sys/
│   └── commands/
└── lib/                        # Test helpers
    ├── assert.sh
    ├── mock_env.sh
    └── fixture_proc.sh
```

---

## 2. Test runners

### 2.1 `tests/run_tests.sh`

```sh
# Runs, in order:
# 1. tests/runtime/*.sh
# 2. tests/installer/*.sh
# 3. tests/integration/*.sh (if INTEGRATION=1)
```

Exit non-zero if any suite fails. Preserves v0.9 behavior for developer workflow.

### 2.2 Selective runs

```sh
RUNTIME_ONLY=1 tests/run_tests.sh
INSTALLER_ONLY=1 tests/run_tests.sh
INTEGRATION=1 tests/run_tests.sh
COLLECTOR=services tests/run_tests.sh   # Single collector
```

---

## 3. Runtime tests

### 3.1 Collector tests

Each collector test:

1. Sets `GLINT_ROOT` to temp dir
2. Sources bootstrap + target collector
3. Injects fixtures via `fixture_proc.sh` (bind-mount or env override paths)
4. Asserts memory globals and JSON output
5. Validates cache read/write with `COLLECTOR_VERSION`

| Test file | Key assertions |
|-----------|----------------|
| `test_cpu.sh` | `/proc/stat` delta calculation; temp from sysfs |
| `test_memory.sh` | MemTotal/MemAvailable parsing |
| `test_storage.sh` | Mount filtering; per-mount df; no global df |
| `test_network.sh` | Primary iface; offline vs warning semantics |
| `test_services.sh` | Read/write mode; cache signature; init mock |
| `test_health.sh` | Level vocabulary; aggregation; v0.9 JSON compat |
| `test_logs.sh` | Activity log parse |

### 3.2 Cache tests (`test_cache.sh`)

- Valid entry accepted
- Wrong `COLLECTOR_VERSION` rejected
- TTL expiry
- Write failure preserves memory
- Signature sidecar validation

### 3.3 Capabilities tests (`test_capabilities.sh`)

- Single probe per process (`GLINT_CAPABILITIES_READY`)
- `HAS_*` flags match mocked `command -v`
- Collectors do not call `command -v` for probed tools (static analysis + runtime check)

### 3.4 API tests (`test_api_routes.sh`)

Migrated from v0.9. Asserts:

- JSON keys unchanged
- Content-Type headers
- Health level strings backward compatible (`ok` in JSON)

### 3.5 Bootstrap tests (`test_bootstrap.sh`)

- `glint_init` idempotent
- Config defaults when file missing
- `GLINT_ROOT` required

### 3.6 Trace tests (`test_trace.sh`)

```sh
GLINT_TRACE=1 ... 2>trace.log
grep 'glint-trace \[services\]' trace.log
```

Stdout must not contain trace lines.

### 3.7 SELinux and permission-denied tests (`test_selinux_runtime.sh`)

Mandatory for v1.0 compliance. Tests (fixture or VM):

- Collector status classification: `SUCCESS`, `PERMISSION_DENIED`, `UNSUPPORTED`, `UNAVAILABLE`
- Health level `permission_denied` distinct from `unavailable`
- Trace output includes denied path when `GLINT_TRACE=1`
- Structured log line written when collector returns zero results
- No recommendation to disable SELinux in any error output

Fixture-based tests may mock `getenforce`, `EACCES` from `safe_read`, and init backend denial without a real Enforcing host.

### 3.8 Contract compliance tests (`test_contracts.sh`) — P0+

After [RUNTIME_CONTRACTS.md](RUNTIME_CONTRACTS.md) acceptance:

- Lifecycle: bootstrap tests do not invoke collectors
- Status strings: grep runtime for status literals outside allowed set
- Capabilities: no `command -v` in `collectors/` (static analysis)
- Logging: no `>> glint.log` outside `logging/`
- Public API: audit exports match §P0.8 list

---

## 4. Installer tests

### 4.1 Package backend tests

Mock package manager binaries in `PATH`:

```sh
# tests/fixtures/commands/apt-get
#!/bin/sh
case "$1" in
  install) exit 0 ;;
  *) ...
esac
```

Each backend test:
- `pkg_installed` true/false
- `pkg_install` invokes correct args
- Unsupported operation returns clear failure

### 4.2 Web server backend tests

- Template render: all `@@PLACEHOLDER@@` substituted
- `backend_dry_run_configs` lists expected paths
- `backend_validator_hint` non-empty
- Rollback on validation failure (mock validator exit 1)

### 4.3 Workflow tests

| Test | Scenario |
|------|----------|
| `test_install_dry_run.sh` | No files created in `INSTALL_DIR` |
| `test_repair.sh` | Config preserved; lib files refreshed |
| `test_uninstall.sh` | Snippets removed; optional keep-data |
| `test_validation.sh` | Each verify step isolated |

### 4.4 Security tests

- `test_selinux_install.sh`: mock `semodule`, assert call sequence
- Template/context functions with fake `matchpathcon` output

---

## 5. Integration tests

Run only when `INTEGRATION=1` or in CI VM matrix. Require root or container with systemd.

### 5.1 Matrix

| Distro | Init | PM | Web server | Test script |
|--------|------|-----|------------|-------------|
| Debian 12 | systemd | apt | lighttpd | `integration/debian/test_fresh_install.sh` |
| RHEL 9 | systemd | dnf | nginx | `integration/rhel/test_fresh_install.sh` |
| openSUSE | systemd | zypper | apache | `integration/suse/test_fresh_install.sh` |
| Arch | systemd | pacman | nginx | `integration/arch/test_manual_install.sh` |
| Alpine | openrc | apk | lighttpd | `integration/alpine/test_fresh_install.sh` |

### 5.2 Integration scenario (each distro)

```
1. Clone / copy glint-lite-v1
2. install.sh --yes [--webserver X]
3. curl -sf http://localhost/glint/api/health | jq .
4. curl -sf http://localhost/glint/api/services
5. glintctl doctor --runtime
6. install.sh --repair
7. Assert config preserved
8. uninstall.sh --yes
```

### 5.3 Integration exit criteria

- Health API returns 200 + valid JSON
- Dashboard returns 200
- `glintctl doctor --runtime` exit 0
- Repair does not reset `HTTP_AUTH` config

### 5.4 SELinux integration gates (mandatory)

Every collector is production-ready only after passing **both**:

| Gate | Environment | Method |
|------|-------------|--------|
| Standard | CI / developer host | `tests/runtime/collectors/test_*.sh` with fixtures |
| Hardened | RHEL 9+ Enforcing VM | CGI as `apache`/`nginx` user; not root |

Per-collector Enforcing checklist:

```
1. curl dashboard + all APIs → HTTP 200, valid JSON/HTML
2. glintctl doctor --runtime --security → backend matrix populated
3. GLINT_TRACE=1 single request → no silent empty collectors
4. sudo tools/selinux/avc-audit.sh --since recent → no Runtime bug class
5. Empty metric (if any) → permission_denied or unavailable with reason in log
```

Target distributions: RHEL, Rocky Linux, AlmaLinux, Oracle Linux, Fedora (SELinux Enforcing default).

AppArmor hosts (Debian/Ubuntu): same status vocabulary; `permission_denied` when profile blocks access.

See [SELINUX_RUNTIME_VALIDATION.md](SELINUX_RUNTIME_VALIDATION.md) §11–12.

---

## 6. Fixtures

### 6.1 Proc fixtures (from v0.9)

Preserved and extended:

```
fixtures/proc_stat_sample1.txt
fixtures/proc_stat_sample2.txt
fixtures/proc_net_route_sample.txt
fixtures/systemctl_list_units_sample.txt
fixtures/systemctl_list_units_rhel10.txt
fixtures/ip_addr_sample.txt
```

### 6.2 Fixture helper

```sh
# tests/lib/fixture_proc.sh
fixture_use_proc() {
    export GLINT_FIXTURE_PROC="$TEST_DIR/fixtures/proc"
    # Platform reads $GLINT_FIXTURE_PROC/stat instead of /proc/stat when set
}
```

Only active when `GLINT_TEST_MODE=1`.

---

## 7. Static analysis

Preserved from v0.9 `tools/audit/`:

| Check | Purpose |
|-------|---------|
| `02-shellcheck.sh` | Shell syntax/style |
| `03-posix.sh` | No bashisms |
| `07-installer.sh` | Installer structure |
| `22-runtime-architecture.sh` | Runtime/installer separation |
| `08-tests.sh` | Tests exist and run |

Update check `22` for v1.0 paths:

- No `runtime/` → `installer/` imports
- No `installer/` → `runtime/lib/collectors/` imports
- Collectors ≤4 files each

---

## 8. CI pipeline (recommended)

```yaml
# .github/workflows/test.yml
jobs:
  unit:
    runs-on: ubuntu-latest
    steps:
      - run: RUNTIME_ONLY=1 tests/run_tests.sh
      - run: INSTALLER_ONLY=1 tests/run_tests.sh
      - run: sh tools/audit/audit.sh --full

  integration:
    runs-on: ubuntu-latest
    strategy:
      matrix:
        distro: [debian-12, alpine-3.19]
    steps:
      - run: INTEGRATION=1 tests/run_tests.sh
```

RHEL/SUSE/Arch integration optional (self-hosted or scheduled).

---

## 9. v0.9 test migration

| v0.9 test | v1.0 location |
|-----------|---------------|
| `tests/test_cpu.sh` | `tests/runtime/collectors/test_cpu.sh` |
| `tests/test_health.sh` | `tests/runtime/collectors/test_health.sh` |
| `tests/test_services.sh` | `tests/runtime/collectors/test_services.sh` |
| `tests/test_storage.sh` | `tests/runtime/collectors/test_storage.sh` |
| `tests/test_network.sh` | `tests/runtime/collectors/test_network.sh` |
| `tests/test_api_routes.sh` | `tests/runtime/test_api_routes.sh` |
| `tests/test_platform*.sh` | `tests/runtime/test_platform_layer.sh` |
| `tests/runtime/test_*.sh` | `tests/runtime/test_bootstrap.sh` (merged) |
| (new) | `tests/installer/*` |
| (new) | `tests/integration/*` |

Migration strategy: copy v0.9 tests first, update `GLINT_ROOT` paths, make pass, then split.

---

## 10. Health level test cases

Explicit regression for v1.0 semantics:

| Condition | Expected level |
|-----------|----------------|
| CPU 50%, warn=70 | healthy |
| CPU 75%, warn=70 | warning |
| CPU 95%, crit=90 | critical |
| No thermal sysfs | unsupported |
| Empty storage discovery | unavailable |
| Interface up, no IP | warning |
| No interfaces | unavailable |
| Critical service stopped | critical |
| SELinux blocks /proc/mounts | permission_denied |
| No systemd on platform | unsupported |

JSON output maps `healthy` → `ok`.

---

## 8. Three-environment definition of done

Per [ROADMAP.md](ROADMAP.md), a feature is **production-ready** only after passing all three environments:

| Environment | Purpose | Typical target | How to run |
|-------------|---------|----------------|------------|
| **Developer VM** | Functional correctness, rapid iteration | Debian 12, Ubuntu 24.04 | `tests/run_tests.sh` on CI |
| **Enterprise VM** | SELinux Enforcing, web-server user, permissions | RHEL 9, Rocky 9, Alma 9, Fedora | `INTEGRATION=1` + Enforcing VM; CGI as `apache`/`nginx` |
| **Lightweight platform** | Portability, performance, minimal dependencies | Raspberry Pi OS (ARM), Alpine 3.x | Manual or scheduled ARM CI |

### Per-environment minimum

**Developer VM:**
- All unit tests pass
- Shellcheck / POSIX audit clean for changed files
- Fixture-based collector tests pass

**Enterprise VM:**
- Fresh install with SELinux Enforcing
- `glintctl doctor` reports platform + collector status with reasons
- Dashboard and APIs return HTTP 200 (not 500) under web-server user
- `tools/selinux/avc-audit.sh` shows no Runtime-bug class after workload
- Empty metrics classified (`permission_denied` ≠ `unavailable`)

**Lightweight platform:**
- Install succeeds on ARM or musl
- Dashboard loads within acceptable memory/time budget
- Collectors degrade gracefully when optional tools absent

### Phase gates

| Phase | Developer | Enterprise | Lightweight |
|-------|-----------|------------|-------------|
| P1 Runtime core | Bootstrap/context/capability unit tests | Doctor context on Enforcing | `glint_init` smoke |
| P2 Doctor | Output fixtures | Full doctor as CGI user | Doctor on Pi |
| P3 Health 2.0 | Level vocabulary tests | `permission_denied` in banner | Health API |
| P4 Collectors | Per-collector fixtures | Each collector Enforcing | Each on Pi/Alpine |
| P5 Installer | Dry-run tests | Fresh install Enforcing | Install Pi/Alpine |

---

## 11. Definition of done (testing)

A feature is **not done** until it passes all three environments (§8).

**P0 gate:** No P1 implementation tests required until [RUNTIME_CONTRACTS.md](RUNTIME_CONTRACTS.md) is accepted.

- [ ] P0: RUNTIME_CONTRACTS.md accepted; contract compliance tests defined
- [ ] Enterprise VM: Enforcing SELinux + web-server user validation
- [ ] Lightweight: smoke test on ARM or Alpine
- [ ] `glintctl doctor` explains collector pass/fail (P2+)
- [ ] No test assumes root or unrestricted `/proc` access
- [ ] Installer dry-run tests pass without root
- [ ] Integration matrix (§5) green when `INTEGRATION=1`
- [ ] Audit tool updated for v1.0 paths
- [ ] Health level tests (§10) including `permission_denied`
- [ ] All installer unit tests pass on Ubuntu CI
- [ ] Debian + Alpine integration smoke pass
- [ ] v0.9 JSON fixtures byte-match (modulo health label rename mapping)
- [ ] `tools/audit/audit.sh --full` zero failures
- [ ] No test requires network except integration curl checks
- [ ] Tests complete in &lt;60s (unit only)

---

## 12. Local developer commands

```sh
# From glint-lite-v1/
sh tests/run_tests.sh

# Runtime only
RUNTIME_ONLY=1 sh tests/run_tests.sh

# Single test
sh tests/runtime/collectors/test_services.sh

# Audit
sh tools/audit/audit.sh --full

# With trace debugging
GLINT_TRACE=1 sh tests/runtime/collectors/test_network.sh
```
