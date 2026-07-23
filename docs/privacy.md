# Privacy Statement

Glint Lite is designed for local, self-hosted monitoring. The installer and diagnostic tools follow these principles:

## No automatic telemetry

Glint Lite does **not**:

- Phone home
- Send analytics
- Upload reports automatically
- Make network requests during installation or diagnostics

## Compatibility and support reports

When you generate a compatibility report or support bundle:

- Files are written to the current directory or `/tmp`
- You inspect the contents before sharing
- Sensitive data is excluded or redacted:
  - Passwords and authentication credentials
  - Usernames in htpasswd files
  - IP addresses (redacted in log excerpts)
  - SSH private keys
  - Environment secrets and tokens
  - Cookies and session data

Hostname is **not** included unless you explicitly opt in.

## Logs

Installer logs record actions such as package installation and configuration steps. Log sanitization removes patterns that resemble passwords or IP addresses before inclusion in support bundles.

## Your data stays on your system

Monitoring data, activity logs, and configuration remain on your server under the Glint Lite install directory (default: `/opt/glint-lite`).
