#!/bin/sh
set -e
TEST_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
ROOT=$(CDPATH= cd -- "$TEST_DIR/../../.." && pwd)
[ -f "$ROOT/runtime/lib/common.sh" ]
[ -f "$ROOT/installer/install.sh" ]
printf 'PASS %s smoke\n' "$(basename "$TEST_DIR")"
