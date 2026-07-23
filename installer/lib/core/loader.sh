# Glint Lite installer — central library loader.
# Expects INSTALLER_DIR and REPO_ROOT to be set by the orchestrator.
# All installer modules are loaded here exactly once.

# Shared platform library (runtime/lib/platform-facade.sh)
# shellcheck disable=SC1091
. "${REPO_ROOT}/runtime/lib/platform-facade.sh"

# Core
# shellcheck disable=SC1091
. "${INSTALLER_DIR}/lib/core/common.sh"
# shellcheck disable=SC1091
. "${INSTALLER_DIR}/lib/core/cli.sh"

# System
# shellcheck disable=SC1091
. "${INSTALLER_DIR}/lib/system/platform.sh"
# shellcheck disable=SC1091
. "${INSTALLER_DIR}/lib/system/services.sh"
# shellcheck disable=SC1091
. "${INSTALLER_DIR}/lib/system/packages.sh"
# shellcheck disable=SC1091
. "${INSTALLER_DIR}/lib/system/security.sh"
# shellcheck disable=SC1091
. "${INSTALLER_DIR}/lib/system/files.sh"

# Web
# shellcheck disable=SC1091
. "${INSTALLER_DIR}/lib/web/api_endpoints.sh"
# shellcheck disable=SC1091
. "${INSTALLER_DIR}/lib/web/webserver.sh"
# shellcheck disable=SC1091
. "${INSTALLER_DIR}/lib/web/backends/lighttpd.sh"
# shellcheck disable=SC1091
. "${INSTALLER_DIR}/lib/web/backends/nginx.sh"
# shellcheck disable=SC1091
. "${INSTALLER_DIR}/lib/web/backends/apache.sh"
# Path registry (after backends — uses layout detectors).
# shellcheck disable=SC1091
. "${INSTALLER_DIR}/lib/system/paths.sh"
path_registry_init
# shellcheck disable=SC1091
. "${INSTALLER_DIR}/lib/web/auth.sh"

# Workflow
# shellcheck disable=SC1091
. "${INSTALLER_DIR}/lib/workflow/reinstall.sh"
# shellcheck disable=SC1091
. "${INSTALLER_DIR}/lib/workflow/verify.sh"
# shellcheck disable=SC1091
. "${INSTALLER_DIR}/lib/workflow/summary.sh"
# shellcheck disable=SC1091
. "${INSTALLER_DIR}/lib/workflow/phases.sh"
