# Glint Lite v1.0 Documentation

## Released architecture reference

These documents define the released Glint Lite v1.0 architecture, runtime contracts, installer boundaries, and validation requirements. They are the implementation reference for v1.0.x maintenance and future compatibility-preserving work.

| Document | Purpose |
|----------|---------|
| [ARCHITECTURE.md](ARCHITECTURE.md) | Overall system architecture, directory layout, product boundaries |
| [RUNTIME.md](RUNTIME.md) | Collector lifecycle, cache, API, capabilities, health flow |
| [INSTALLER.md](INSTALLER.md) | Installer phases, backend selection, security configuration |
| [BACKENDS.md](BACKENDS.md) | Init, package manager, web server, security backend interfaces |
| [SECURITY.md](SECURITY.md) | SELinux/AppArmor split between installer and runtime |
| [SELINUX_RUNTIME_VALIDATION.md](SELINUX_RUNTIME_VALIDATION.md) | **Mandatory** SELinux-aware runtime validation, failure classification, and acceptance criteria |
| [ROADMAP.md](ROADMAP.md) | **Active** implementation roadmap — Direction B (runtime framework first) |
| [RUNTIME_CONTRACTS.md](RUNTIME_CONTRACTS.md) | **Frozen** runtime lifecycle, state schema, APIs — gate before P1.1 |
| [TESTING.md](TESTING.md) | Test suite organization and acceptance gates |
| [BRANDING.md](BRANDING.md) | Official logo assets, favicon layout, regeneration |

## Compatibility and operator documentation

The following docs preserve operator workflows and compatibility details. Some keep v0.9 migration context intentionally so maintainers can distinguish the installed layout from the v1.0 source layout.

- `installation.md`, `uninstallation.md`, `compatibility.md`
- `RUNTIME_ARCHITECTURE.md` (superseded by RUNTIME.md)
- `PLATFORM_SUPPORT.md`, `COMMAND_DEPENDENCIES.md`, `SELINUX.md`

Unchecked acceptance checklists in the design documents are release and validation gates, not placeholder TODOs, unless a document explicitly marks them as pending work.

## Archive

The complete v0.9 tree is preserved at:

```
../archive/glint-lite-v0.9-pre-refactor.zip
```

Do not modify the archive.
