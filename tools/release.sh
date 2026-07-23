#!/bin/sh
# Thin wrapper — Makefile and docs invoke tools/release.sh
exec /bin/sh "$(CDPATH= cd -- "$(dirname "$0")" && pwd)/release/release.sh" "$@"
