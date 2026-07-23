# Compatibility shim — use lib/security/selinux.sh
if [ -z "${GLINT_ROOT:-}" ]; then
    GLINT_ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
fi
# shellcheck disable=SC1091
. "${GLINT_ROOT}/lib/security/selinux.sh"
