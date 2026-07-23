#!/bin/sh
# Runtime module load — each lib module loads after common.sh without missing symbols.

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
GLINT_ROOT="$ROOT/runtime"
GLINT_CACHE=$(mktemp -d "${TMPDIR:-/tmp}/glint-modules-test.XXXXXX")
export GLINT_ROOT GLINT_CACHE
mkdir -p "$GLINT_CACHE"

# shellcheck disable=SC1091
. "$ROOT/runtime/lib/common.sh"
glint_init

_load_module() {
    _mod=$1
    # shellcheck disable=SC1090
    . "$ROOT/runtime/lib/${_mod}.sh"
    printf 'PASS load %s\n' "$_mod"
}

_load_module logs
_load_module system
_load_module cpu
_load_module memory
_load_module network
_load_module storage
_load_module services
_load_module health

# Representative calls that previously failed without platform bootstrap.
cache_key_path svc_detected >/dev/null
init_detect >/dev/null

printf 'OK test_modules.sh\n'
