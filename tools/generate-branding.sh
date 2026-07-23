#!/bin/sh
# Regenerate branding rasters from the official Glint Lite source artwork.
#
# Preferred source (in order):
#   1. runtime/static/assets/logo/logo-512.png  (official packaged master raster)
#   2. ../Logo.jpg                               (repo-adjacent design source)
#
# Requires: sips (macOS) or inkscape
# Does not hand-edit favicon artwork — only resizes from the master raster.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
LOGO_DIR="${ROOT}/runtime/static/assets/logo"
MASTER_PNG="${LOGO_DIR}/logo-512.png"
MASTER_JPG="${ROOT}/../Logo.jpg"

if [ ! -f "$MASTER_PNG" ] && [ -f "$MASTER_JPG" ]; then
    if command -v sips >/dev/null 2>&1; then
        sips -s format png -z 512 512 "$MASTER_JPG" --out "$MASTER_PNG" >/dev/null
    else
        echo "missing $MASTER_PNG and cannot convert Logo.jpg" >&2
        exit 1
    fi
fi

[ -f "$MASTER_PNG" ] || {
    echo "missing master raster: $MASTER_PNG" >&2
    exit 1
}

_resize() {
    _size=$1
    _out=$2
    if command -v sips >/dev/null 2>&1; then
        sips -s format png -z "$_size" "$_size" "$MASTER_PNG" --out "$_out" >/dev/null
        return
    fi
    if command -v inkscape >/dev/null 2>&1; then
        inkscape "$MASTER_PNG" --export-type=png --export-filename="$_out" \
            -w "$_size" -h "$_size" >/dev/null 2>&1 \
            || inkscape "$MASTER_PNG" -o "$_out" -w "$_size" -h "$_size"
        return
    fi
    echo "need sips or inkscape to resize" >&2
    exit 1
}

_resize 16 "${LOGO_DIR}/favicon-16.png"
_resize 32 "${LOGO_DIR}/favicon-32.png"
_resize 180 "${LOGO_DIR}/apple-touch-icon.png"
_resize 192 "${LOGO_DIR}/logo.png"
_resize 512 "${LOGO_DIR}/logo-512.png"

# Keep favicon.svg as the compact standalone SVG favicon (do not overwrite with logo.svg wrapper).
# Compatibility copies at static root
cp -f "${LOGO_DIR}/logo.svg" "${ROOT}/runtime/static/logo.svg"
cp -f "${LOGO_DIR}/logo.png" "${ROOT}/runtime/static/logo.png"

# Rebuild ICO from 16/32 (PNG-in-ICO)
python3 - "$LOGO_DIR" << 'PY'
import struct, pathlib, sys
logo_dir = pathlib.Path(sys.argv[1])
entries = [
    (16, (logo_dir / "favicon-16.png").read_bytes()),
    (32, (logo_dir / "favicon-32.png").read_bytes()),
]
count = len(entries)
offset = 6 + 16 * count
out = bytearray()
out += struct.pack("<HHH", 0, 1, count)
payloads = []
for size, data in entries:
    out += struct.pack("<BBBBHHII", size, size, 0, 0, 1, 32, len(data), offset)
    payloads.append(data)
    offset += len(data)
for data in payloads:
    out += data
(logo_dir / "favicon.ico").write_bytes(out)
print("Wrote", logo_dir / "favicon.ico")
PY

echo "Branding rasters regenerated from ${MASTER_PNG}"
