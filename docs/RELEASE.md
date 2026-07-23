# Glint Lite — Release Engineering

The release pipeline is the authoritative gate for public releases.

## One command

```bash
make release
# or
sh tools/release.sh
```

This runs every validation stage and, on success, produces:

```text
release/
  glint-lite-<version>.tar.gz
  manifest.txt
  SHA256SUMS
  SHA512SUMS
  glint-lite-<version>.tar.gz.asc   # optional (GPG)
  release.log
```

## Stage order

1. Architecture Audit  
2. Static Audit  
3. POSIX Validation  
4. ShellCheck  
5. Runtime Tests  
6. Installer Tests  
7. Integration Tests  
8. Documentation Audit  
9. Version Consistency  
10. License Verification  
11. Package Generation  
12. Fingerprint Generation  
13. Release Signing (optional)

Any mandatory failure yields **NOT READY FOR RELEASE**.

## Principles

- Deterministic and repeatable  
- Read-only against `runtime/`, `installer/`, and `shared/`  
- Writes artifacts only under `release/`  
- Idempotent packaging  

## Optional signing

```bash
export GLINT_RELEASE_GPG_KEY=<key-id>
make release
```

If GPG or a secret key is unavailable, signing is **SKIPPED** and does not fail the release.

## Layout

```text
tools/release.sh              # wrapper
tools/release/
  release.sh                  # orchestrator
  audit.sh
  static_audit.sh
  posix_check.sh
  shellcheck.sh
  docs_check.sh
  version_check.sh
  license_check.sh
  package_release.sh
  fingerprint.sh
  sign_release.sh
  lib/common.sh
```
