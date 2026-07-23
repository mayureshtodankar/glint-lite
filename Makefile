# Glint Lite release automation

.PHONY: release release-quick help

help:
	@printf 'Targets:\n'
	@printf '  make release        Full release validation + package\n'
	@printf '  make release-quick  Validation only (skip package/fingerprint/sign)\n'

release:
	sh tools/release.sh

# Validation gates without packaging (faster local check)
release-quick:
	sh tools/release/audit.sh
	sh tools/release/static_audit.sh
	sh tools/release/posix_check.sh
	sh tools/release/shellcheck.sh
	sh tools/release/docs_check.sh
	sh tools/release/version_check.sh
	sh tools/release/license_check.sh
