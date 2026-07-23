# Contributing to Glint Lite

Thank you for your interest in Glint Lite.

Glint Lite is a production-oriented, cross-platform Linux monitoring project. Contributions should preserve its core design principles: POSIX-first implementation, minimal dependencies, predictable behaviour, and long-term maintainability.

**Version:** 1.0.0  
**License:** GNU Affero General Public License v3  
**Copyright:** © 2026 Mayuresh Todankar

Contributions are welcome when they improve correctness, security, portability, documentation, or maintainability without increasing runtime weight.

---

## Philosophy

Glint Lite values:

- Simplicity over cleverness
- POSIX `/bin/sh` compliance (no Bash-only syntax in product scripts)
- Portability across supported Linux families
- Minimal dependencies
- Clear installer / runtime separation
- Capability detection and graceful degradation
- Runtime and installer remain independent products with well-defined interfaces.
- Backend abstractions are preferred over distribution-specific logic.
- Runtime State is the single source of truth for platform and security information.
- Long-term maintainability

If a change makes the codebase harder to reason about on a Raspberry Pi-class host, it is probably the wrong change.

---

## Before You Contribute

Please read:

1. [README.md](README.md)
2. [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
3. [docs/RUNTIME_CONTRACTS.md](docs/RUNTIME_CONTRACTS.md)
4. [docs/SELINUX_RUNTIME_VALIDATION.md](docs/SELINUX_RUNTIME_VALIDATION.md)
5. [SECURITY.md](SECURITY.md) (for security-related work)
6. [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md)

Understand the current layout:

- `runtime/` — installed monitoring product (CGI, collectors, UI, `glintctl`)
- `installer/` — installation, upgrade, repair, verification
- `shared/` — shared platform helpers
- `extras/` — optional extras (for example SELinux policy)
- `docs/` — design and operator documentation
- `tests/` — regression tests
- `tools/` — developer and release tooling (not required on target hosts)

---

## Coding Standards

- Use **POSIX shell** for product scripts (`runtime/`, `installer/`, `shared/`, most of `tests/`).
- Do not introduce Bash arrays, `[[ ]]`, process substitution, or other Bashisms in product paths.
- Do not add language runtimes, databases, or heavy frameworks to the runtime.
- Prefer extending existing abstractions (platform, capabilities, security status, state) over page-local probes.
- Never introduce Linux distribution checks (`if Ubuntu`, `if Fedora`, etc.) into runtime or shared workflow code. Extend backend abstractions instead.
- Preserve **installer configures / runtime reports** for SELinux and AppArmor.
- Keep the UI lightweight: no JS frameworks, no external CDNs, no web fonts.
- Match existing style: quoting, error handling, and logging patterns already used in nearby files.
- Avoid unrelated reformatting in pull requests.

Changes that violate [Runtime Contracts](docs/RUNTIME_CONTRACTS.md) will not be accepted.

---

## Pull Requests

Please:

- Keep PRs small and focused on one concern
- Include or update tests when behavior changes
- Update documentation when interfaces, install steps, or operator workflows change
- Describe *why* the change is needed
- Note platform assumptions (distribution, web server, SELinux/AppArmor) when relevant

- Preserve backward compatibility unless an approved major-version change requires otherwise.
- Keep architectural changes separate from functional bug fixes whenever practical.

Security-sensitive fixes should follow [SECURITY.md](SECURITY.md) when disclosure timing matters.

---

## Commit Messages

Use clear, meaningful messages that explain the purpose of the change (for example “fix nginx CGI path after repair” rather than “update files”).

---

## Testing

Before submitting, run what you can on your platform:

```sh
# Syntax check (example)
find runtime installer shared tests tools -name '*.sh' -exec sh -n {} \;

# Regression suite
sh tests/run_tests.sh

# Release-oriented checks (from a development checkout)
make release
# or selected stages under tools/release/
```

At minimum, expect maintainers to require:

- Relevant runtime and/or installer tests
- ShellCheck / POSIX validation where the release pipeline covers your paths
- No new secrets, debug endpoints, or dependency creep

Contributors are encouraged to validate changes on more than one supported Linux family whenever the affected code interacts with platform abstractions, installers, web servers, init systems, or security frameworks.

---

## Architecture Expectations

When contributing to Glint Lite:

- Runtime must remain independent of installer implementation.
- Installer must remain capability-driven.
- Runtime collectors must never perform deployment or configuration tasks.
- Security frameworks (SELinux/AppArmor) are configured by the installer and reported by the runtime.
- Public runtime contracts should not change within the v1.x release series without strong justification.

---

## License

By contributing to Glint Lite, you agree that your contributions are licensed under the same terms as Glint Lite: the **GNU Affero General Public License v3**. See [LICENSE](LICENSE) and [NOTICE](NOTICE).

---

## Questions

Open a GitHub Issue or GitHub Discussion before starting significant architectural work or platform support changes. For security vulnerabilities, follow the coordinated disclosure process described in [SECURITY.md](SECURITY.md).
