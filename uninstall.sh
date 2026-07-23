#!/bin/sh
# Compatibility wrapper — implementation lives under installer/.
exec /bin/sh "$(CDPATH= cd -- "$(dirname "$0")" && pwd)/installer/uninstall.sh" "$@"
