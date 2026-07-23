# Branding

Official Glint Lite visual identity assets live in a single canonical location:

```
runtime/static/assets/logo/
```

| File | Role |
|------|------|
| `logo-512.png` | Official master raster (source for resized icons) |
| `logo.svg` | Canonical SVG entry (references the master raster) |
| `logo.png` | 192×192 application icon |
| `favicon.svg` | Standalone SVG favicon |
| `favicon.ico` | Compatibility favicon |
| `favicon-16.png` / `favicon-32.png` | PNG favicons |
| `apple-touch-icon.png` | Apple touch icon |
| `site.webmanifest` | Web app manifest |

`docs/assets/logo` is a symlink to that directory (no duplicated binaries).

Regenerate resized rasters from the master with:

```sh
sh tools/generate-branding.sh
```

Do not hand-edit derived PNG/ICO files. Prefer one logo for light and dark themes.
