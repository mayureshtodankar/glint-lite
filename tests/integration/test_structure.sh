#!/bin/sh
# Integration smoke test — structure validation (no root required)

set -e

TEST_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
ROOT=$(CDPATH= cd -- "$TEST_DIR/../.." && pwd)

_fail=0

_check() {
    _label=$1
    _path=$2
    if [ -e "$_path" ]; then
        printf 'PASS %s\n' "$_label"
    else
        printf 'FAIL %s: %s\n' "$_label" "$_path" >&2
        _fail=$((_fail + 1))
    fi
}

printf '== integration structure ==\n'
_check "runtime product" "$ROOT/runtime/lib/common.sh"
_check "installer product" "$ROOT/installer/install.sh"
_check "shared layer" "$ROOT/shared/load.sh"
_check "collectors cpu" "$ROOT/runtime/lib/collectors/cpu/collect.sh"
_check "bootstrap" "$ROOT/runtime/lib/bootstrap/bootstrap.sh"
_check "context" "$ROOT/runtime/lib/context/context.sh"
_check "state engine" "$ROOT/runtime/lib/state/state.sh"
_check "logging" "$ROOT/runtime/lib/logging/log.sh"
_check "capability engine" "$ROOT/runtime/lib/capabilities/engine.sh"
_check "cache core" "$ROOT/runtime/lib/cache/core.sh"
_check "web detect" "$ROOT/runtime/lib/web/detect.sh"
_check "security selinux" "$ROOT/runtime/lib/security/selinux.sh"
_check "security status" "$ROOT/runtime/lib/security/status.sh"
[ ! -d "$ROOT/lib" ] && printf 'PASS no v0.9 lib\n' || { printf 'FAIL v0.9 lib still exists\n' >&2; _fail=$((_fail + 1)); }
[ ! -d "$ROOT/cgi-bin" ] && printf 'PASS no v0.9 cgi-bin\n' || { printf 'FAIL v0.9 cgi-bin still exists\n' >&2; _fail=$((_fail + 1)); }

printf '== runtime/installer separation ==\n'
if grep -rq 'installer/' "$ROOT/runtime/lib/collectors" 2>/dev/null; then
    printf 'FAIL runtime collectors reference installer\n' >&2
    _fail=$((_fail + 1))
else
    printf 'PASS runtime collectors isolated\n'
fi

if grep -rq 'collect_health_data\|collect_cpu\|get_services_json' "$ROOT/installer/lib" 2>/dev/null; then
    printf 'WARN installer may reference runtime collectors (review)\n'
else
    printf 'PASS installer no runtime collectors\n'
fi

exit "$_fail"
