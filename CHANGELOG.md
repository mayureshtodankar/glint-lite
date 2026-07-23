# Changelog


All notable changes to Glint Lite are documented in this file.
The format is based on Keep a Changelog and follows Semantic Versioning for public releases.

## [1.0.0] - 2026-06-28

First stable public release.
This release establishes the frozen v1.0 architecture and marks the first production-ready public release of Glint Lite.

### Added

- GNU AGPL v3 license and release documentation
- Official logo branding pack under `runtime/static/assets/logo/` with favicon + web metadata
- Runtime Security Status API (`runtime_security_status`) shared by About, Diagnostics, and doctor
- UI consistency regression test (`tests/test_ui_consistency.sh`) for v1.0 UI freeze
- Clean public URLs without `.sh` suffix (`/glint/`, `/glint/diagnostics`, `/glint/about`)
- Mobile navigation menu (hamburger) for viewports under 700px
- Diagnostics health banner with specific status messages
- Cached vs current execution labels on diagnostics metrics

- Runtime/Installer separation with shared platform abstraction layer
- Capability-driven platform detection for Linux families, init systems, package managers, web servers, and security backends
- Comprehensive project governance documentation (SECURITY, CONTRIBUTING, CODE_OF_CONDUCT, ROADMAP)
- Release validation pipeline with documentation, architecture, POSIX, ShellCheck, license, and packaging audits
- SHA256 release checksum generation for published artifacts

### Changed

- v1.0.0 is monitoring-only: web reboot/shutdown UI, routes, and installer power helper removed; CLI power actions remain in `glintctl`
- Professional application header with fixed height and consistent alignment
- Navigation active state uses bold text and bottom accent border
- Footer simplified to two-line refresh/update format
- Light theme uses softer backgrounds (`#F5F7FA` / `#FAFBFC`)
- Dark theme increases contrast between background, cards, and header
- About page redesigned for v1.0: project, runtime, platform, resources, support, and AGPL license cards
- Installer generates URL rewrite rules for Lighttpd, Nginx, and Apache
- Installer copies LICENSE to the install directory

- Runtime architecture frozen for the v1.x release series with stable Runtime Contracts
- Installer and uninstaller redesigned around backend abstractions and capability detection rather than distribution-specific workflows
- Cross-platform support standardized around Linux families instead of individual distributions

### Fixed

- Diagnostics performance labels clarified (Last Dashboard Render, HTML Generation, Dashboard Total)
- Consistent header, footer, and spacing across Dashboard, Diagnostics, and About pages

- Cross-platform installer and uninstaller compatibility across supported Linux families and web servers
- Authentication verification and backend validation improvements
- SELinux-aware runtime reporting and diagnostics consistency
- Runtime bootstrap ordering and platform abstraction consistency

### Security

- Public security policy and coordinated vulnerability disclosure process.
- Technical security architecture and SELinux runtime validation documentation.
- Read-only runtime security model with installer-managed security configuration.

## [1.0.0-rc2] - 2026-06

Second release candidate focused on runtime stabilization, collector improvements, cache enhancements, service detection, and user interface refinement prior to the v1.0 release.

## [1.0.0-rc1] - 2026-06

Initial release candidate establishing the foundation for the cross-platform Glint Lite v1.0 architecture.

---

For release artifacts, verification information, and project documentation, refer to the GitHub Releases page and the accompanying release notes.
