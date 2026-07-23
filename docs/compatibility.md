# Compatibility Reports

Glint Lite can generate local compatibility reports to help diagnose installation issues or improve support for your distribution.

## Privacy

- Reports are generated **locally only**
- Nothing is transmitted automatically
- Passwords, credentials, private keys, and IP addresses are **never** collected
- Hostname is excluded by default

## During installation

When an unsupported distribution is detected, the installer offers:

1. Continue installation (default)
2. Generate compatibility report
3. Generate report and show GitHub submission instructions
4. Exit

## glintctl commands

```sh
glintctl compatibility    # Read-only compatibility summary
glintctl report           # Generate support bundle (tar.gz)
```

### Compatibility summary

Shows a star rating and per-component status for:

- Operating system
- Package manager
- Web server
- Filesystem (`/proc`)
- CGI support

This command is read-only and never modifies the system.

### Support bundle

Creates `glint-support-YYYYMMDD-HHMMSS.tar.gz` containing:

| File | Contents |
|------|----------|
| `compatibility.txt` | Full compatibility report |
| `environment.txt` | OS, kernel, package manager (sanitized) |
| `filesystem.txt` | Paths and layout |
| `versions.txt` | Glint and web server versions |
| `installer.log` | Sanitized installer log tail |
| `github-issue-template.md` | Issue template for GitHub |

## Standalone report

Reports can also be generated during install via the unsupported-distribution menu, or by running:

```sh
glintctl report
```

## Submitting feedback

The installer prints a GitHub issue template. To submit:

1. Run `glintctl report`
2. Open [GitHub Issues](https://github.com/glint-lite/glint-lite/issues)
3. Attach the support bundle
4. Fill in the issue template

No network requests are made by Glint Lite itself.
