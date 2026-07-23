# Installer/extras wrapper — runtime SELinux helpers
_SELINUX_LIB_ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
GLINT_ROOT="${GLINT_ROOT:-${_SELINUX_LIB_ROOT}/runtime}"
GLINT_INSTALL_DIR="${GLINT_INSTALL_DIR:-/opt/glint-lite}"
export GLINT_ROOT GLINT_INSTALL_DIR
# shellcheck disable=SC1091
. "${GLINT_ROOT}/lib/security/selinux.sh"
