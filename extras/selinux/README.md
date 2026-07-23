# Glint Lite SELinux policy

See [docs/SELINUX.md](../../docs/SELINUX.md) for full documentation.

## Design

- **Policy module** (`glint_lite.pp`): type enforcement only — no `.fc` file contexts
- **File contexts**: configured by installer via `semanage fcontext` + `restorecon`

## Build

```sh
./build.sh
```

Creates `glint_lite.mod` and `glint_lite.pp` from `glint-lite.te`.

## Install

```sh
sudo GLINT_INSTALL_DIR=/opt/glint-lite ./install.sh
```

or:

```sh
sudo sh installer/install.sh --selinux-policy
```

## Verify

```sh
semodule -l | grep glint
semanage fcontext -l | grep /opt/glint-lite
ls -Zd /opt/glint-lite/data
glintctl doctor --security
```

## Removal

```sh
sudo semodule -r glint_lite
```
