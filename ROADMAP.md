# Roadmap


This roadmap describes the direction of Glint Lite after the v1.0 public release.

> This roadmap reflects the direction of the Glint Lite project after the v1.0 release. It is intended for planning and communication only. Features, priorities, and sequencing may change based on community feedback, security requirements, platform validation, and maintenance priorities.

**Version:** 1.0.0  
**License:** GNU Affero General Public License v3  
**Copyright:** © 2026 Mayuresh Todankar

Items listed here are **intentions**, not commitments. Scope and priority may change. No delivery dates are promised.

For architectural background, see [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) and [docs/RUNTIME_CONTRACTS.md](docs/RUNTIME_CONTRACTS.md).

---

## Current Release

### v1.0 — Feature complete

Glint Lite 1.0 is a monitoring-focused release:

- POSIX shell CGI dashboard (system, CPU, memory, storage, network, services, health, activity)
- JSON API endpoints for key metrics
- Diagnostics and About pages
- Shared Runtime Security Status (SELinux / AppArmor / none)
- Installer for Lighttpd, Nginx, and Apache with optional auth and LAN-only access
- `glintctl` administration (status, doctor, repair, compatibility, reports)
- Release pipeline, branding, and governance documentation
v1.0.x maintenance focuses on correctness, security, documentation accuracy, and portability. The About/Diagnostics UI is frozen for bug fixes only.

The v1.0 architecture is considered frozen. Future v1.x releases should preserve public runtime contracts, backend interfaces, installer/runtime separation, and backward compatibility unless a security or critical reliability issue requires otherwise.

---

## v1.1

The following areas are under consideration for the next minor release. Inclusion depends on implementation quality, platform validation, and available maintenance effort.

- Additional diagnostics and clearer operator guidance
- Broader automated testing (platforms, installers, regression coverage)
- Installer reliability and verification improvements
- Performance and cache efficiency improvements
- Native package generation experiments (distribution packages)
- Extended Linux validation on supported families
- Documentation migration of remaining legacy guides

---

## Long-Term Vision

Possible longer-term directions:

- Additional init or web-server backends where they remain lightweight
- Packaging and distribution improvements
- Enhanced diagnostics and supportability
- Optional localization, only if it can stay maintainable without heavy tooling

- Continued refinement of cross-platform compatibility.
- Expanded automated validation across supported Linux families.
- Ongoing performance optimization while preserving the lightweight design philosophy.

Glint Lite will continue to prioritize:

- Ultra-lightweight operation
- POSIX-first shell
- Minimal dependencies
- Installer / runtime separation
- Capability-based portability

---

## Explicit Non-Goals (near term)

Unless priorities change, Glint Lite does **not** plan to become:

- A multi-host fleet orchestrator
- A metrics time-series database
- A Node.js / Python / container-required stack
- A remote management or arbitrary remote-exec platform

- Replacing the POSIX shell runtime with a compiled or managed runtime.
- Introducing heavyweight dependencies that conflict with the project's lightweight philosophy.

---

## Release Philosophy

Glint Lite follows a stability-first release model.

Within the v1.x release series:

- Stability takes priority over new features.
- Backward compatibility is preferred whenever practical.
- Architectural changes are reserved for future major releases.
- Security, correctness, portability, and maintainability receive higher priority than feature expansion.

---

## Feedback

Suggestions that align with Glint Lite's engineering philosophy are welcome through GitHub Discussions or Issues. Security vulnerabilities should follow the coordinated disclosure process described in [SECURITY.md](SECURITY.md). Architectural proposals should reference the relevant design documents before implementation begins.
