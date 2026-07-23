# Security Policy

Glint Lite takes security seriously. This document is the public security policy for the project. It explains which releases receive security updates, how to report vulnerabilities responsibly, and where to find the detailed technical security documentation.

**Version:** 1.0.0  
**License:** GNU Affero General Public License v3  
**Copyright:** © 2026 Mayuresh Todankar

Source code is publicly available under the GNU Affero General Public License v3 (AGPL v3) to support independent review, transparency, and responsible vulnerability disclosure.

For design details (installer vs runtime security responsibilities), see [docs/SECURITY.md](docs/SECURITY.md) and [docs/SELINUX_RUNTIME_VALIDATION.md](docs/SELINUX_RUNTIME_VALIDATION.md).

---

## Supported Versions

Only the latest stable release line receives security fixes.

| Version | Supported |
|---------|-----------|
| 1.x | Yes |
| &lt; 1.0 | No |

Backports to older minor releases are not guaranteed.

---

## Reporting Security Issues

Please report security vulnerabilities **privately**. Do not open a public GitHub issue for exploitable flaws until a fix is available or the maintainer confirms disclosure is appropriate.

### Preferred contact

1. **GitHub Security Advisories** for the Glint Lite repository (preferred when available).
2. If GitHub Security Advisories are unavailable, contact the maintainer through the repository's published contact information or the GitHub profile at [github.com/mayureshtodankar](https://github.com/mayureshtodankar).

### Please include

- A clear description of the issue and its impact
- Affected Glint Lite version (`glintctl version` or install path)
- Operating system, architecture, and web server (Lighttpd, Nginx, or Apache)
- Whether SELinux or AppArmor is enabled, and the mode if known
- Steps to reproduce
- Relevant logs (for example installer output or `data/glint.log`), with secrets redacted
- Any proof-of-concept limited to demonstrating the issue

### Disclosure

Do not publish exploit details, credentials, or working attack scripts until the issue is addressed or coordinated disclosure is agreed.

The maintainer will acknowledge reports as promptly as practical and will communicate status until the issue is closed or declined with rationale.

---

## Security Philosophy

Glint Lite is designed for a small attack surface:

- POSIX shell (`/bin/sh`) CGI runtime — no application daemon
- No database and no background agent
- Least privilege: the web-facing process should not need broad root rights at runtime
- Capability detection and graceful degradation instead of hard failures
- Installer performs deployment-time security configuration; runtime remains read-only and reports security state without modifying SELinux, AppArmor, or other mandatory access control frameworks
- No telemetry or automatic transmission of monitoring data

Glint Lite assumes the underlying operating system, web server, and installed packages are trusted, properly configured, and regularly maintained. The project complements operating system security but does not replace system hardening, vulnerability management, or timely security updates.

## Security Scope

Glint Lite provides monitoring, diagnostics, and system visibility. It is not intended to replace:

- Operating system hardening
- Vulnerability management
- Endpoint protection
- Intrusion detection or prevention systems
- Firewall management
- Security patch management

Glint Lite complements these controls by reporting system state and assisting with diagnostics.

## Deployment Assumptions

Glint Lite assumes:

- A trusted and supported Linux installation.
- A supported web server.
- Correct filesystem ownership and permissions.
- A supported package manager.
- A properly maintained operating system.

Running Glint Lite as the root user for normal operation is not recommended unless explicitly documented for a specific administrative task.

---

## Supported Security Features

Glint Lite provides or integrates with:

- Optional HTTP Basic Authentication
- Optional LAN-only access restrictions
- SELinux awareness (mode, policy visibility, diagnostics, optional policy extras)
- AppArmor awareness (detection and reporting)
- Runtime Security Status API shared by About, Diagnostics, and `glintctl doctor`
- Secure-by-default installer choices (validated config, rollback on failed activation)
- Local diagnostics without phoning home

## Security Response

When a valid security issue is reported, the project aims to:

- Acknowledge receipt as soon as practical.
- Assess severity and reproducibility.
- Develop and validate an appropriate fix.
- Coordinate responsible disclosure where appropriate.
- Publish the fix in the next suitable security or maintenance release.

Response times depend on maintainer availability and the complexity of the reported issue.

The project does not guarantee specific response or remediation timeframes. Every report is evaluated based on its severity, reproducibility, potential impact, and maintainer availability.

---

## Out of Scope

The following are generally outside Glint Lite’s responsibility:

- Bugs in third-party packages (web servers, kernels, distro tooling)
- Kernel or libc vulnerabilities
- Host misconfiguration unrelated to Glint Lite
- Unsupported OS or filesystem modifications
- Compromised credentials chosen by the operator
- Attacks that require prior administrative access to the host

Reports in these areas may still be useful as documentation, but they are not treated as Glint Lite product defects unless Glint Lite uniquely worsens exposure.

Glint Lite is a monitoring application. It is not a security appliance, intrusion detection system, antivirus solution, or compliance framework.

---

## Safe Harbor

Good-faith security research that follows this policy and avoids privacy violations, service disruption, or data destruction is welcome.

---

## Additional Documentation

This document is the public security policy for the Glint Lite project.

For the detailed security architecture and implementation reference, see:

- [docs/SECURITY.md](docs/SECURITY.md) — Runtime and installer security architecture, security backends, capability model, and threat model.
- [docs/SELINUX_RUNTIME_VALIDATION.md](docs/SELINUX_RUNTIME_VALIDATION.md) — SELinux runtime validation contract, failure classification, diagnostics, and acceptance criteria.
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) — Overall system architecture and product boundaries.
- [docs/RUNTIME.md](docs/RUNTIME.md) — Runtime lifecycle, capabilities, collectors, and security reporting.
- [docs/RUNTIME_CONTRACTS.md](docs/RUNTIME_CONTRACTS.md) — Stable runtime interfaces, state model, and failure classification.
- [docs/INSTALLER.md](docs/INSTALLER.md) — Installer architecture, security configuration, and deployment responsibilities.

These documents provide the technical implementation details that complement this security policy.

For general contribution guidelines, see [CONTRIBUTING.md](CONTRIBUTING.md). For community expectations, see [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md).

Official releases include SHA256 checksums for release artifact verification. Future releases may also include cryptographic signatures.
