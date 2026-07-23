# Repair dispatcher — safe, idempotent maintenance operations only.

glint_repair_all() {
    _rc=0

    printf 'Repairing all (safe operations only)...\n\n'

    glint_repair_permissions || _rc=1
    printf '\n'
    glint_repair_cache || _rc=1
    printf '\n'
    glint_repair_runtime || _rc=1
    printf '\n'
    glint_repair_security || _rc=1
    printf '\n'
    glint_repair_webserver || _rc=1

    printf '\nVerification\n'
    if type glint_doctor_run >/dev/null 2>&1; then
        if glint_doctor_run; then
            printf '\nRepair all: verification passed\n'
        else
            printf '\nRepair all: verification reported failures\n'
            _rc=1
        fi
    else
        printf '  · doctor unavailable for verification\n'
    fi

    return "$_rc"
}

glint_repair_dispatch() {
    _target=${1:-}

    glint_maint_reset_counters
    GLINT_REPAIR_BACKEND=$(glint_maint_backend)

    case "$_target" in
        permissions)
            glint_repair_permissions
            ;;
        cache)
            glint_repair_cache
            ;;
        runtime)
            glint_repair_runtime
            ;;
        webserver|web)
            glint_repair_webserver
            ;;
        security|selinux)
            glint_repair_security
            ;;
        all)
            glint_repair_all
            ;;
        *)
            printf 'glintctl: unknown repair target: %s\n' "$_target" >&2
            printf 'Try: permissions, cache, runtime, webserver, security, all\n' >&2
            return 1
            ;;
    esac
}

glint_repair_help() {
    cat <<EOF
glintctl repair — safe maintenance repairs

Usage: glintctl repair <target>

Targets:
  permissions   Fix ownership, modes, and executable bits
  cache         Recreate cache dir, clear stale cache, rebuild
  runtime       Recreate missing runtime directories
  webserver     Verify CGI symlink, configtest, reload
  security      Restore SELinux contexts (never disable security)
  all           Run all safe repairs, then verify with doctor

Rules:
  - Never overwrite configuration
  - Never delete user data or logs
  - Never disable SELinux or AppArmor
  - Never reinstall packages
  - Idempotent: safe to run repeatedly
EOF
}
