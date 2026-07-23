# Glint Lite shared layer

Generic POSIX shell helpers used by both runtime and installer products.
This layer must not source runtime collectors or installer workflow modules.

## Layout

```
shared/
├── load.sh              # Entry point — source this once
├── logging/core.sh      # Timestamps, log write, log sanitization
├── shell/               # escape, format, string, command helpers
├── filesystem/paths.sh  # mkdir, atomic write, /proc /sys probes
└── platform/            # OS, arch, init, pkg-manager detection (read-only)
```

## Usage

```sh
. /path/to/glint-lite-v1/shared/load.sh
platform_detect_all
printf 'Arch: %s OS: %s\n' "$PLATFORM_ARCH" "$PLATFORM_OS_NAME"
```

Products may also load via the compatibility facade `lib/platform.sh`, which
sources this layer and adds installer UI plus glintctl report helpers.

## Rules

- No imports from `runtime/` or `installer/` (except `wizard/ui.sh` is loaded
  by `lib/platform.sh`, not by shared itself).
- Detection only — no package install, web server configure, or collector logic.
- Sets legacy `INST_*` / `OS_*` aliases alongside `PLATFORM_*` variables during
  the v0.9 → v1.0 transition.

See [docs/ARCHITECTURE.md](../docs/ARCHITECTURE.md) for the full boundary spec.
