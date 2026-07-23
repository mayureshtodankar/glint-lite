# Glint Lite v1.0 — Installer Design

**Status:** Design contract (pre-implementation)  
**Companion:** [ARCHITECTURE.md](ARCHITECTURE.md)

This document specifies the installer product: phases, backend selection, security configuration, validation, and separation from runtime.

---

## 1. Installer scope

The installer prepares a target system to run Glint Lite. It **never** collects monitoring metrics or renders dashboards.

| In scope | Out of scope |
|----------|--------------|
| Fresh install | CPU/memory/storage collection |
| Upgrade / repair / reconfigure | Health computation |
| Uninstall | Dashboard HTML |
| Package dependency installation | Runtime cache management |
| Web server configuration | CGI metric APIs |
| SELinux/AppArmor setup | `glintctl doctor --runtime` logic |
| File deployment to `/opt/glint-lite` | Collector capability probes at runtime |

---

## 2. Entry points

```
installer/install.sh       # Primary orchestrator
installer/uninstall.sh     # Uninstall orchestrator
install.sh                 # Root wrapper → installer/install.sh (compat)
uninstall.sh               # Root wrapper → installer/uninstall.sh (compat)
```

Wrappers remain thin (~3 lines) for backward compatibility with v0.9 documentation.

The installer and uninstaller are independent products from the runtime. They prepare, validate, repair, upgrade, and remove Glint Lite, but never execute runtime collectors or monitoring logic.

---

## 3. Module layout

```
installer/lib/
├── wizard/                 # UX: banners, prompts, colored output, CLI help
│   ├── ui.sh               # section, success, warn, error (from v0.9 core/common.sh)
│   ├── cli.sh              # parse_args, --help, --yes, --dry-run
│   └── banner.sh
├── validation/             # Pre/post checks
│   ├── preflight.sh        # root, disk space, shell
│   ├── environment.sh      # OS support tier, unsupported PM handling
│   ├── config.sh           # Template placeholder validation
│   └── postinstall.sh      # HTTP readiness, CGI smoke
├── security/               # Host security framework configuration
│   ├── selinux.sh          # Policy install, contexts, validation
│   ├── apparmor.sh         # Profile install, reload, validation
│   └── detect.sh           # Present/mode detection for installer UI
├── package/                # Package manager abstraction
│   ├── core.sh             # pkg_* dispatch
│   ├── detect.sh           # Select backend from shared/platform
│   └── backends/
│       ├── apt.sh
│       ├── dnf.sh
│       ├── yum.sh
│       ├── zypper.sh
│       ├── pacman.sh
│       └── apk.sh
├── webserver/              # Web server abstraction
│   ├── core.sh             # backend_* dispatch
│   ├── detect.sh           # Installed/running detection
│   ├── auth.sh             # htpasswd, HTTP Basic Auth
│   └── backends/
│       ├── lighttpd.sh
│       ├── nginx.sh
│       ├── apache.sh
│       └── caddy.sh        # New in v1.0
├── filesystem/             # Deploy runtime tree
│   ├── install.sh          # Copy runtime/ → INSTALL_DIR
│   ├── permissions.sh      # Ownership, modes
│   └── uninstall.sh        # Remove deployed files
├── summary/                # Final report, exit codes
├── repair/                 # --repair mode
├── upgrade/                # Version-differ upgrade path
└── uninstall/              # Full removal workflow
```

### Loader

`installer/lib/bootstrap/loader.sh` (new) sources all modules once — replaces v0.9 `installer/lib/core/loader.sh`. No ad-hoc sourcing in phase files.

---

## 4. Phase pipeline

Preserved semantics from v0.9 `installer/install.sh`:

```
install.sh
│
├── 1. parse_args / print_banner / require_root
├── 2. run_preflight          validation/preflight.sh + validation/environment.sh
├── 3. run_detection          shared/platform + package/detect + webserver/detect
├── 4. run_install_mode       repair/ + upgrade/ + wizard (fresh/reconfigure)
├── 5. run_webserver_select   webserver/detect + wizard prompts
├── 6. [dry-run exit]         if --dry-run
├── 7. run_dependencies       package/core → backend pkg_install
├── 8. run_installation       filesystem/install.sh
├── 9. run_configuration      webserver + security + config write
├── 10. run_reload            webserver backend_reload + post_reload
├── 11. run_verification      validation/postinstall.sh
└── 12. run_summary           summary/report.sh
```

Each phase sets `INST_STAGE` for logging. Failure sets `INST_FAILURE_REASON` and exits with documented code.

---

## 5. Detection and backend selection

### 5.1 Platform detection

Installer uses `shared/platform/detect.sh` for silent detection:

| Function | Sets |
|----------|------|
| `platform_detect_os` | `OS_NAME`, `OS_ID`, `OS_FAMILY` |
| `platform_detect_architecture` | `INST_ARCH` (normalized) |
| `platform_detect_init_system` | `INIT_SYSTEM`, `INIT_BACKEND` |
| `platform_detect_package_manager` | `PKG_MANAGER`, capabilities |
| `platform_detect_all` | Full suite |

Installer wrappers in `wizard/` print human-readable status lines. **No duplicate detection logic** in phase files.

### 5.2 Linux family support

| Tier | Linux Families | Package Manager Backends |
|------|----------------|--------------------------|
| Tier 1 | Debian Family (Debian, Ubuntu, Raspberry Pi OS, Linux Mint, Pop!_OS) | APT |
| Tier 1 | Red Hat Family (RHEL, Rocky, AlmaLinux, Fedora, Oracle Linux) | DNF / YUM |
| Tier 1 | SUSE Family (openSUSE Leap, openSUSE Tumbleweed, SLES) | Zypper |
| Tier 1 | Arch Family (Arch Linux, EndeavourOS, Manjaro) | Pacman |
| Tier 1 | Alpine Linux | APK |
| Best Effort | Gentoo, Void Linux, NixOS | Native package managers |

Installer behavior is capability-driven rather than distribution-version driven. Platform-specific logic is isolated inside backend implementations and shared platform abstractions.

### 5.3 Architecture support

| Arch | Support |
|------|---------|
| x86, x86_64 | Full |
| ARMv7, ARM64 | Full |
| RISC-V 64 | Full |
| RISC-V 32 | Best effort |

Detection only — installer does not ship arch-specific binaries (shell-only project).

### 5.4 Package manager backend selection

```
platform_detect_package_manager
└── sets PKG_MANAGER → package/core.sh dispatches:
        apt | dnf | yum | zypper | pacman | apk
```

Interface (unchanged from v0.9 `installer/lib/system/packages.sh`):

```sh
pkg_installed <name>
pkg_install <name> ...
pkg_remove <name> ...
pkg_update
pkg_version <name>
pkg_manager_label
dependency_packages    # Returns WS-specific package names
```

### 5.5 Web server backend selection

Detection order:
1. Existing Glint configuration (`INST_EXISTING_WS`)
2. Running service (init backend)
3. Installed binary presence (`HAS_NGINX`, etc. from shared detect)
4. User prompt (interactive) or `--webserver` flag

Selected backend stored in `SELECTED_WS`. All subsequent steps call `backend_*` — never branch on server name in phase files.

Supported backends for v1.0 are Apache HTTP Server, Lighttpd, Nginx (with FastCGI/CGI support where required), and Caddy. Shared workflow code must never contain distribution- or web-server-specific branching.

### 5.6 Init backend (installer use)

Installer uses init backend for:
- Reload/restart web server after configuration
- Service enable on boot

Same init interface as runtime (`shared/platform/init/` or installer-local copy that wraps shared detection). Installer does **not** implement service **monitoring** — only service **control** for web server reload.

---

## 6. Install modes

| Mode | CLI flag | Module | Behavior |
|------|----------|--------|----------|
| Fresh | (default) | — | New install to `INSTALL_DIR` |
| Repair | `--repair` | `repair/` | Re-copy runtime files; preserve config, logs, auth |
| Upgrade | (menu / auto) | `upgrade/` | Repair when versions differ |
| Reconfigure | `--reconfigure` | `wizard/` | Auth, LAN-only, web server only |
| Fresh clean | `--fresh` | `uninstall/` + install | Full remove then install |
| Dry-run | `--dry-run` | all | Detect + plan; no mutations |

Existing install detection (unchanged logic from v0.9 `reinstall.sh`):
- Install directory exists
- `glintctl` present
- Config file present
- Web server snippet references Glint

---

## 7. Filesystem deployment

### 7.1 Source → target mapping

Installer copies from **v1.0 runtime tree**, not v0.9 `lib/`:

| Source (repo) | Target (system) |
|---------------|-----------------|
| `runtime/cgi/*` | `$INSTALL_DIR/cgi-bin/` |
| `runtime/lib/*` | `$INSTALL_DIR/lib/` |
| `runtime/static/*` | `$INSTALL_DIR/static/` |
| `runtime/config/glint-lite.conf` | `$INSTALL_DIR/config/` (if missing) |
| `runtime/glintctl` | `$INSTALL_DIR/glintctl` |

### 7.2 Placeholder substitution

CGI scripts contain `@@GLINT_INSTALL_DIR@@`. `filesystem/install.sh` replaces with `$INSTALL_DIR` during copy.

Web server templates contain `@@GLINT_*@@` placeholders (unchanged set from v0.9).

### 7.3 Permissions

| Path | Owner | Mode |
|------|-------|------|
| `cgi-bin/*.sh` | root:webgroup | 755 |
| `lib/` | root:root | 644 files |
| `data/` | webuser:webgroup | 775 |
| `config/glint-lite.conf` | root:webgroup | 640 |
| `config/htpasswd` | root:webgroup | 640 |

Web user/group resolved by selected web server backend.

---

## 8. Web server configuration

### 8.1 Backend interface

Preserved from v0.9 `installer/lib/web/webserver.sh`:

| Function | Phase |
|----------|-------|
| `backend_install` | 5, 7 |
| `backend_prepare` | 8 |
| `backend_enable_modules` | 9 |
| `backend_configure` | 9 |
| `backend_verify_infrastructure` | 9 |
| `backend_pre_reload` | 10 |
| `backend_reload` | 10 |
| `backend_post_reload` | 10 |
| `backend_validator_hint` | 9, 11 |
| `backend_dry_run_configs` | 6 |

### 8.2 Templates

```
installer/templates/
├── lighttpd/
│   ├── 15-glint-cgi.conf.in
│   └── 95-glint-lite.conf.in
├── nginx/
│   └── glint-lite.conf.in
├── apache/
│   ├── glint-lite.conf.in
│   └── glint-lite-suse.conf.in
└── caddy/
    └── glint-lite.caddy.in     # New
```

### 8.3 Validation and rollback

Before activating config:
1. Render template to staging path
2. Run native validator (`apachectl configtest`, `nginx -t`, `lighttpd -tt`, `caddy validate`)
3. On failure → rollback previous config, abort with `INST_FAILURE_REASON`

Preserved from v0.9 behavior.

### 8.4 Caddy backend (new)

`webserver/backends/caddy.sh` implements standard `backend_*` interface:
- Reverse proxy or `file_server` + `cgi` directive depending on Caddy version
- Template uses Caddyfile snippet include pattern

---

## 9. Security configuration

Installer owns all **mutating** security operations. See [SECURITY.md](SECURITY.md).

The installer configures security frameworks. The runtime only reports security status. Runtime code must never modify SELinux, AppArmor, or other mandatory access control frameworks.

### 9.1 Phase integration

```
run_configuration
├── webserver backend_configure
├── security/detect.sh          # Report current state in summary
├── security/selinux.sh         # If Enforcing + RHEL family
│   ├── install policy module (extras/selinux/)
│   ├── set file contexts on INSTALL_DIR
│   └── validate cache writable
├── security/apparmor.sh        # If AppArmor enabled
│   ├── install profile
│   └── apparmor_parser -r
└── write glint-lite.conf
```

### 9.2 SELinux installer module

Migrated from v0.9 `installer/lib/system/security.sh` + `extras/selinux/`:

- **Must not** source `runtime/lib/security/selinux.sh`
- Duplicates minimal read helpers locally or uses `shared/` only
- Installs `glint_lite.pp` / `.te` build artifacts
- Runs `semanage fcontext` + `restorecon`
- Validates with `matchpathcon`

### 9.3 AppArmor installer module (new)

- Deploy profile from `extras/apparmor/glint-lite`
- Reload via `apparmor_parser`
- Validate `aa-status` shows profile

---

## 10. Validation pipeline

### 10.1 Preflight (`validation/preflight.sh`)

- EUID 0
- POSIX `/bin/sh` available
- Writable `/tmp` for staging
- Minimum disk space (warn if low)

### 10.2 Post-install (`validation/postinstall.sh`)

Linear pipeline (from v0.9 `verify.sh`):

```
verify_install_dir
verify_glintctl
verify_cgi_scripts
verify_config
verify_webserver_config
verify_http_response      # curl localhost (best effort)
verify_selinux_contexts   # if applicable
verify_summary
```

Verification also confirms runtime bootstrap readiness, CGI execution, authentication (when enabled), backend configuration validity, and dashboard accessibility before installation is considered successful.

Each step logs PASS/WARN/FAIL. Warnings do not fail install unless `--strict`.

### 10.3 Dry-run output

`--dry-run` prints planned actions without mutation:
- Detected OS, PM, web server
- Packages that would be installed
- Config files that would be written
- No `backend_reload`

---

## 11. Uninstall

`installer/uninstall.sh` → `uninstall/workflow.sh`:

1. Detect install (`INSTALL_DIR`, web server snippets)
2. Prompt confirm (unless `--yes`)
3. Remove web server config snippets (backend-specific)
4. Remove application files (`filesystem/uninstall.sh`)
5. Optional: remove packages installed solely for Glint (never by default)
6. Reload web server
7. Summary

The uninstaller is deterministic and idempotent. Running it multiple times must not fail because files, configuration, or integration artifacts have already been removed. Only Glint Lite managed resources are removed; third-party packages and unrelated web server configuration are preserved unless explicitly requested.

Preserves config/logs on `--keep-data` (if implemented; match v0.9).

---

## 12. Logging and UX

### 12.1 Installer logging

- Session log: `$INSTALL_DIR/data/glint-install.log` (or `/tmp` during first install)
- Activity log entry via deployed `glintctl` after install completes
- Platform log: `shared/logging/` helpers (no colors)

### 12.2 UI symbols (wizard/ui.sh only)

```
▶ Phase name
  ✔ Success
  • Information
  ⚠ Warning
  ✖ Error
```

No ad-hoc `echo` formatting in backend modules.

---

## 13. CLI reference (unchanged)

```
install.sh [--yes] [--dry-run] [--webserver NAME] [--auth] [--lan-only]
           [--repair] [--reconfigure] [--fresh] [--help] [--version]
```

All flags parsed in `wizard/cli.sh`. Behavior identical to v0.9.

---

## 14. Dependency on runtime tree

The installer **copies** the runtime product. It does not `source` runtime collectors at install time except:

- Optional smoke: execute `glintctl --version` after deploy
- No `collect_health_data` or similar during install

Build/packaging note: In development, `INSTALLER_RUNTIME_SRC=../runtime` points filesystem module at the v1.0 runtime subtree.

---

## 15. Testing requirements (installer)

See [TESTING.md](TESTING.md). Installer tests must cover:

- Each package backend with mocked `apt`, `dnf`, etc.
- Each web server backend template render + placeholder substitution
- Dry-run produces no filesystem changes
- Repair preserves config and htpasswd
- Uninstall removes snippets
- SELinux context functions (fixture-based, no real Enforcing required)
- Validation pipeline step isolation

---

## 16. Migration from v0.9 installer

| v0.9 path | v1.0 path |
|-----------|-----------|
| `installer/lib/core/common.sh` | `wizard/ui.sh` + `wizard/banner.sh` |
| `installer/lib/core/cli.sh` | `wizard/cli.sh` |
| `installer/lib/core/loader.sh` | `installer/lib/bootstrap/loader.sh` |
| `installer/lib/system/packages.sh` | `package/core.sh` + `package/backends/` |
| `installer/lib/system/files.sh` | `filesystem/install.sh` |
| `installer/lib/system/security.sh` | `security/selinux.sh` + `security/apparmor.sh` |
| `installer/lib/system/platform.sh` | Thin wrappers over `shared/platform/` |
| `installer/lib/web/webserver.sh` | `webserver/core.sh` |
| `installer/lib/web/backends/*` | `webserver/backends/*` |
| `installer/lib/workflow/phases.sh` | `installer/install.sh` + phase calls |
| `installer/lib/workflow/verify.sh` | `validation/postinstall.sh` |
| `installer/lib/workflow/reinstall.sh` | `repair/` + `upgrade/` |
| `installer/lib/workflow/summary.sh` | `summary/report.sh` |

---

## 17. Acceptance criteria

- [ ] `install.sh --dry-run` output matches v0.9 on Debian and RHEL fixtures
- [ ] Fresh install on Debian 12 + RHEL 9 produces working dashboard
- [ ] `--repair` preserves `config/glint-lite.conf` and htpasswd
- [ ] No installer module sources `runtime/lib/collectors/*`
- [ ] SELinux policy install works on Enforcing RHEL (manual QA)
- [ ] Caddy backend passes template validation in CI fixture
- [ ] Uninstall removes all installed snippets
- [ ] Installer passes validation on Debian, Red Hat, SUSE, Arch, and Alpine families.
- [ ] Apache, Lighttpd, Nginx, and Caddy backends complete installation and verification successfully.
- [ ] Installer remains capability-driven with no distribution-specific branching in shared workflow modules.
- [ ] Runtime and installer remain fully separated with no runtime collector execution during installation.
- [ ] Installer and uninstaller remain idempotent across repeated execution.
