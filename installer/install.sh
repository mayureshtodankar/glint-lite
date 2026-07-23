#!/bin/sh
# Glint Lite installer — orchestrator
#
# Implementation lives under installer/lib/. This script only wires phases.

set -e

GLINT_VERSION="1.0.0"
INSTALL_DIR="${GLINT_INSTALL_DIR:-/opt/glint-lite}"
LOG_FILE="/var/log/glint-lite-install.log"
INSTALLER_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
REPO_ROOT=$(CDPATH= cd -- "${INSTALLER_DIR}/.." && pwd)
GLINT_INSTALL_DIR_PLACEHOLDER='@@GLINT_INSTALL_DIR@@'

# Orchestration state
OS_NAME=""
OS_ID=""
INIT_SYSTEM=""
PKG_MANAGER=""
SERVER_ADDR=""
PKG_INSTALLED_LIST=""
INSTALL_START_TIME=$(date +%s 2>/dev/null || printf '0')
ASSUME_YES=0
DRY_RUN=0
INST_INSTALL_MODE=""
INST_SKIP_APP=0
INST_VERSION="1.0.0"
INSTALL_EXIT_SUCCESS=0
INSTALL_EXIT_WARN=1
INSTALL_EXIT_FAIL=2
GLINT_INSTALL_WARN=0
GLINT_INSTALL_FATAL=0
SELINUX_INSTALL_POLICY=0
SELINUX_POLICY_REQUESTED=0
SELINUX_PRESENT=0
SELINUX_MODE=""
SELINUX_POLICY_STATUS="Not Installed"

# shellcheck disable=SC1091
. "${INSTALLER_DIR}/lib/core/loader.sh"
inst_init_installer "$GLINT_VERSION" "$REPO_ROOT" "$LOG_FILE"

parse_args "$@"
print_banner
require_root

run_preflight
run_detection
run_security_detection
run_install_mode
run_webserver_select

if inst_is_dry_run; then
    run_dry_run
    exit "$INSTALL_EXIT_SUCCESS"
fi

run_dependencies
run_installation
run_security_policy
run_configuration
run_reload
run_verification
run_summary
