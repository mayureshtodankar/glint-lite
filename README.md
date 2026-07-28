# Glint Lite

<p align="center">
  <img src="docs/assets/logo/logo.png" alt="Glint Lite" width="96" height="96">
</p>

Ultra-lightweight Linux monitoring dashboard for Raspberry Pi and low-resource servers.

Built with POSIX shell (`/bin/sh`), CGI, and vanilla HTML/CSS/JS. No databases, no Node.js, no Python, no background daemon.

**Version:** 1.0.0 · **License:** GNU AGPL v3

## Features

- System, CPU, memory, storage, network, and service status
- Health summary with configurable thresholds
- Server-side rendered HTML dashboard with configurable auto-refresh
- JSON API endpoints for system, health, storage, and services metrics
- Activity log (boot, install, reboot, and shutdown events from `glintctl`)
- Diagnostics page for troubleshooting
- Optional HTTP Basic Authentication and LAN-only access
- Light, dark, and auto theme with localStorage persistence

## Screenshots

### Dashboard

<p align="center">
  <img src="docs/screenshots/Glint%20Lite%20-%20Home.png" alt="Glint Lite dashboard — light mode" width="720">
</p>

<p align="center">
  <img src="docs/screenshots/Glint%20Lite%20-%20Home%20-%20Dark%20Mode.png" alt="Glint Lite dashboard — dark mode" width="720">
</p>

### Diagnostics

<p align="center">
  <img src="docs/screenshots/Glint%20Lite%20-%20Diagnostics.png" alt="Glint Lite diagnostics — light mode" width="720">
</p>

<p align="center">
  <img src="docs/screenshots/Glint%20Lite%20-%20Diagnostics%20-%20Dark%20Mode.png" alt="Glint Lite diagnostics — dark mode" width="720">
</p>

### About

<p align="center">
  <img src="docs/screenshots/Glint%20Lite%20-%20About.png" alt="Glint Lite about — light mode" width="720">
</p>

<p align="center">
  <img src="docs/screenshots/Glint%20Lite%20-%20About%20-%20Dark%20Mode.png" alt="Glint Lite about — dark mode" width="720">
</p>

## Requirements

- Linux with `/proc` filesystem
- A web server with CGI support (lighttpd, nginx + fcgiwrap, or Apache)
- Standard POSIX shell utilities (`awk`, `df`, `sed`)

## Supported Platforms

| Tier | Platforms | Notes |
|------|-----------|-------|
| **Official** | Debian, Ubuntu, Raspberry Pi OS, DietPi, Armbian | Full installer support via APT |
| **Community** | Alpine, Rocky Linux, AlmaLinux, RHEL, Fedora | APK or manual dependencies |
| **Experimental** | Arch Linux, Manjaro | Manual dependency installation |

See [docs/installation.md](docs/installation.md) for details.

## Install

```sh
sudo sh install.sh
```

The root `install.sh` is a thin compatibility wrapper. The installer lives under `installer/` (`installer/install.sh`, libraries, and web server templates).

Non-interactive and automated installs:

```sh
sudo sh install.sh --help
sudo sh install.sh --yes
sudo sh install.sh --dry-run
sudo sh install.sh --webserver lighttpd
sudo sh install.sh --auth
sudo sh install.sh --lan-only
sudo sh install.sh --repair
sudo sh install.sh --reconfigure
sudo sh install.sh --fresh
```

The installer detects your OS and web server, installs missing packages when possible, and renders an isolated web server configuration from templates under `installer/templates/`. Re-running the installer is safe: existing `config/glint-lite.conf` and activity logs are preserved. Rendered configurations are validated before they are activated; validation failures trigger automatic rollback.

Default install location: `/opt/glint-lite`

### Installer diagnostics

```sh
glintctl compatibility    # Read-only compatibility summary
glintctl report           # Generate local support bundle (no network)
```

Compatibility reports are generated locally only. See [docs/compatibility.md](docs/compatibility.md) and [docs/privacy.md](docs/privacy.md).

### Web server configuration templates

Web server integration is maintained as native configuration templates under `installer/templates/`. To change routing, aliases, or rewrites, edit the template for your web server and re-run the installer.

| Web server | Template | Installed to |
|------------|----------|--------------|
| Lighttpd (CGI) | `installer/templates/lighttpd/15-glint-cgi.conf.in` | `/etc/lighttpd/conf-available/15-glint-cgi.conf` *(only when needed)* |
| Lighttpd (routing) | `installer/templates/lighttpd/95-glint-lite.conf.in` | `/etc/lighttpd/conf-available/95-glint-lite.conf` |
| Nginx | `installer/templates/nginx/glint-lite.conf.in` | `/etc/nginx/snippets/glint-lite.conf` (included from the active server block) |
| Apache (Debian/Ubuntu) | `installer/templates/apache/glint-lite.conf.in` | `/etc/apache2/conf-available/glint-lite.conf` |
| Apache (RHEL/Fedora) | `installer/templates/apache/glint-lite.conf.in` | `/etc/httpd/conf.d/glint-lite.conf` |

#### Lighttpd: split configuration

Lighttpd integration separates **CGI infrastructure** from **application routing**:

```
Browser request
      │
      ▼
Clean URL (/glint/, /glint/about, …)
      │
      ▼
url.rewrite-once  (95-glint-lite.conf)
      │
      ▼
/cgi-bin/glint/*.sh
      │
      ▼
mod_cgi + cgi.assign  (15-glint-cgi.conf or distribution)
      │
      ▼
Dashboard / API response
```

```
Lighttpd
├── 10-cgi.conf              (distribution — may only load mod_cgi)
├── 15-glint-cgi.conf        (Glint — cgi.assign + /cgi-bin/ map, if needed)
└── 95-glint-lite.conf       (Glint — static alias + clean URL rewrites only)
```

| File | Purpose |
|------|---------|
| `15-glint-cgi.conf` | Global `cgi.assign` and `/cgi-bin/` → filesystem mapping when the distribution does not provide them |
| `95-glint-lite.conf` | Static alias for `/glint/static/` and rewrites to `/cgi-bin/glint/*.sh` only — **never** aliases `/glint/` to cgi-bin |

Glint scripts live at `/opt/glint-lite/cgi-bin/` and are exposed to Lighttpd via a symlink at `/usr/lib/cgi-bin/glint`. Aliasing `/glint/` directly to the CGI directory causes Lighttpd to serve shell source as static files; the rewrite-to-`/cgi-bin/` pattern avoids that.

At install time the installer searches for an existing `cgi.assign` and `/cgi-bin/` alias. Missing pieces are added via `15-glint-cgi.conf` without overwriting distribution defaults.

#### Cross-server routing model

All supported web servers implement the same logical path:

| Layer | Lighttpd | Nginx | Apache |
|-------|----------|-------|--------|
| Clean URL | `url.rewrite-once` | `location` + `fastcgi_param` | `RewriteRule` |
| CGI execution | `mod_cgi` + `/cgi-bin/glint/` | `fcgiwrap` | `ScriptAlias` + `ExecCGI` |
| Static files | `alias.url` `/glint/static/` | `alias` | `Alias` |

The Glint application code is unchanged; each web server translates clean URLs into CGI execution using native mechanisms.

**Placeholders** (replaced at install time):

| Placeholder | Description |
|-------------|-------------|
| `@@INSTALL_DIR@@` | Glint Lite install path (default `/opt/glint-lite`) |
| `@@WEB_USER@@` | Web server user (default `www-data`, override with `GLINT_WEB_USER`) |
| `@@HTTP_AUTH_BLOCK@@` | HTTP Basic Authentication directives when `--auth` / `HTTP_AUTH=1` (nginx/lighttpd) |
| `@@LAN_ONLY_BLOCK@@` | Private-network access restrictions when `--lan-only` / `LAN_ONLY=1` (nginx/lighttpd) |
| `@@APACHE_ACCESS_BLOCK@@` | Apache 2.4 access control (auth and/or LAN); replaces a bare `Require all granted` so auth is not OR'd open |

Optional blocks expand to empty text when the corresponding feature is disabled, so templates remain valid native configuration.

**Rendering process:**

1. The installer backend (`backend_configure`) selects the template for the detected or chosen web server.
2. `render_template()` substitutes placeholders using `awk` (no shell evaluation inside templates).
3. The rendered file is written to a temporary path, compared with the existing system config, and backed up when changed.
4. Server-specific activation runs (for example Lighttpd `conf-enabled` symlinks or Apache `a2enconf`).
5. The configuration is validated with the native tool for that server.
6. On validation failure, the previous configuration is restored automatically.

**Validation commands:**

| Web server | Command |
|------------|---------|
| Lighttpd | `lighttpd -tt -f /etc/lighttpd/lighttpd.conf` (exit code zero, no WARNING/ERROR/ignored in output) |
| Nginx | `nginx -t` |
| Apache | `apache2ctl configtest` or `apachectl configtest` |

Only configurations that pass validation with zero errors are kept. After validation succeeds, the installer reloads or restarts the web server and runs HTTP/CGI verification checks.


| URL | Purpose |
|-----|---------|
| `http://127.0.0.1/glint/` | Dashboard (local) |
| `http://<host>/glint/` | Dashboard (network) |
| `http://<host>/glint/diagnostics` | Diagnostics (troubleshooting) |
| `http://<host>/glint/about` | About and version info |

On headless servers, open the dashboard using either address:

```text
http://127.0.0.1/glint/
http://10.253.30.202/glint/
```

Edit `/opt/glint-lite/config/glint-lite.conf` to customize refresh interval, health thresholds, monitored services, and security.

### Configuration

| Variable | Default | Description |
|----------|---------|-------------|
| `REFRESH_INTERVAL` | `30` | Dashboard auto-refresh in seconds (`0` = disabled) |
| `CACHE_TTL` | `5` | Cache TTL for expensive metrics (seconds) |
| `STATIC_URL` | `/glint/static` | URL prefix for static assets |
| `POWER_ACTIONS` | `0` | Enable `glintctl reboot` / `glintctl shutdown` (`1` = enabled) |
| `HTTP_AUTH` | `0` | Enable HTTP Basic Authentication via web server (`1` = enabled) |
| `LAN_ONLY` | `0` | Restrict access to private/local networks (`1` = enabled) |
| `MONITOR_SERVICES` | *(empty)* | Comma-separated service names to monitor |
| `AUTO_DETECT_SERVICES` | `1` | Auto-detect enabled services when `MONITOR_SERVICES` is empty |
| `CPU_WARN` / `CPU_CRIT` | `80` / `95` | CPU usage thresholds (percent) |
| `MEM_WARN` / `MEM_CRIT` | `85` / `95` | Memory usage thresholds (percent) |
| `DISK_WARN` / `DISK_CRIT` | `85` / `95` | Storage usage thresholds (percent) |
| `TEMP_WARN` / `TEMP_CRIT` | `70` / `80` | CPU temperature thresholds (°C) |

When `MONITOR_SERVICES` is set, only those services are monitored. When it is empty and `AUTO_DETECT_SERVICES=1`, enabled systemd/OpenRC/SysV services are detected automatically. When it is empty and `AUTO_DETECT_SERVICES=0`, the dashboard shows “No services configured”.

### Security

- **HTTP Basic Authentication** — Set `HTTP_AUTH=1` or run `sudo sh install.sh --auth`. A generated password is shown once at the end of installation; store it immediately.
- **LAN-only mode** — Set `LAN_ONLY=1` or run `sudo sh install.sh --lan-only` to restrict access to private network addresses (enforced at web server and CGI level).
- **CLI power actions** — Reboot and shutdown are available only through `glintctl` when `POWER_ACTIONS=1`.

## JSON API

All endpoints return `application/json`. Base path matches the dashboard (`/glint/`).

| Endpoint | Description |
|----------|-------------|
| `/glint/api/system.sh` | Hostname, OS, kernel, uptime, architecture |
| `/glint/api/health.sh` | Overall health status and per-check levels |
| `/glint/api/storage.sh` | Filesystem usage |
| `/glint/api/services.sh` | Monitored service statuses |

## Known Limitations

- Server-side rendered HTML only; no live WebSocket or push updates beyond meta refresh
- No built-in authentication UI — HTTP Basic Auth is configured at the web server level
- Service monitoring depends on `systemctl` or compatible init tooling
- Network RSSI and link speed require sysfs or `/proc/net` support on the host
- API endpoints retain `.sh` suffix for backward compatibility; user-facing pages use clean URLs

## Uninstall

```sh
sudo sh uninstall.sh
```

Interactive removal options:

1. Application only (preserve configuration)
2. Application and configuration
3. Everything including cache and logs
4. Cancel

Non-interactive full removal: `sudo sh uninstall.sh --yes`

See [docs/uninstallation.md](docs/uninstallation.md). Web server packages installed by the installer are not removed.

## Development

Run syntax checks:

```sh
find . -name '*.sh' -exec sh -n {} \;
```

Run regression tests:

```sh
sh tests/run_tests.sh
```

Test dashboard locally (requires Linux `/proc`):

```sh
GLINT_ROOT=$PWD/runtime REQUEST_METHOD=GET SCRIPT_NAME=/glint/ sh runtime/cgi-bin/dashboard.sh
```

Test diagnostics:

```sh
GLINT_ROOT=$PWD/runtime REQUEST_METHOD=GET SCRIPT_NAME=/glint/diagnostics sh runtime/cgi-bin/diagnostics.sh
```

See [CONTRIBUTING.md](CONTRIBUTING.md) for coding standards, pull request expectations, and testing requirements.

## Community

- [CONTRIBUTING.md](CONTRIBUTING.md) — how to contribute
- [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md) — community standards
- [SECURITY.md](SECURITY.md) — vulnerability reporting
- [ROADMAP.md](ROADMAP.md) — direction after v1.0
- [docs/](docs/README.md) — architecture and operator documentation

## Changelog

See [CHANGELOG.md](CHANGELOG.md) for release history.

## License

GNU Affero General Public License v3 — see [LICENSE](LICENSE).

Copyright © 2026 Mayuresh Todankar
