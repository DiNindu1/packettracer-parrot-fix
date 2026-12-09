# packettracer-parrot-fix

[![CI](https://github.com/DiNindu1/packettracer-parrot-fix/actions/workflows/ci.yml/badge.svg)](https://github.com/DiNindu1/packettracer-parrot-fix/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

A small, community-maintained workaround for launching **Cisco Packet Tracer 9.0.1** on **Parrot OS** (and other Debian-based distros) when it fails with Qt platform plugin errors or crashes in QtWebEngine.

This repository contains only a script and documentation. **It does not contain Cisco Packet Tracer or any Cisco files.**

## Symptoms

```text
qt.qpa.plugin: Could not find the Qt platform plugin "wayland" in ""
qt.qpa.plugin: Could not find the Qt platform plugin "xcb" in ""
This application failed to start because no Qt platform plugin could be initialized.
Aborted (core dumped)
```

Qt searches `/usr/bin/platforms` instead of Packet Tracer's bundled plugin directory, and QtWebEngine aborts because Chromium's sandbox cannot initialize.

## Quick start

1. Install Packet Tracer from Cisco (**official** Cisco Networking Academy / Skills for All download only):

   ```bash
   sudo apt install ./CiscoPacketTracer_*.deb
   ls -l /opt/pt/packettracer.AppImage   # must exist
   ```

2. Get and run the fix:

   ```bash
   git clone https://github.com/DiNindu1/packettracer-parrot-fix.git
   cd packettracer-parrot-fix
   ./fix-packettracer.sh --check   # optional: diagnose first, changes nothing
   ./fix-packettracer.sh
   ```

3. Launch:

   ```bash
   packettracer
   ```

> If `/opt/pt/packettracer.AppImage` does not exist, Cisco's package layout differs from what this script expects. Run `--check`, inspect `/opt/pt`, and use `APPIMAGE=/verified/path ./fix-packettracer.sh`.

## What it does

- Extracts the AppImage to `/opt/pt/squashfs-root` (into a temp dir first, so a failure never breaks a working install).
- Installs `/usr/local/bin/packettracer`, a launcher that sets `QT_QPA_PLATFORM=xcb`, `QT_QPA_PLATFORM_PLUGIN_PATH` and `LD_LIBRARY_PATH`, then starts Packet Tracer with `--no-sandbox`.
- Backs up any foreign launcher and the previous extraction (only the newest backup is kept by default).
- Optionally installs `libfuse2` / `libfuse2t64` and optionally deletes the original AppImage. Both are always opt-in.

The launcher goes to `/usr/local/bin` on purpose: `/usr/bin` is managed by dpkg, and `/usr/local/bin` comes first in `PATH`.

## Options

| Option | Meaning |
| --- | --- |
| `--check` | Diagnose the setup (no root, no changes) |
| `--uninstall` | Remove the launcher this script installed |
| `--uninstall --purge` | Also delete the extracted app and its backups |
| `-y`, `--yes` | Auto-answer yes to package install prompts (never deletes the AppImage) |
| `--remove-appimage` / `--keep-appimage` | Decide about the original AppImage without a prompt |

Environment overrides: `PT_DIR`, `APPIMAGE`, `LAUNCHER`, `KEEP_BACKUPS`.

## Security note about `--no-sandbox`

`--no-sandbox` disables Chromium's sandbox for Packet Tracer's embedded web components, which is a real security trade-off. Avoid opening untrusted content inside Packet Tracer. If your system allows the sandbox to work (for example, the failure was caused by restricted unprivileged user namespaces on your distro), you can run with the sandbox enabled:

```bash
PT_KEEP_SANDBOX=1 packettracer
```

## Tested on

| OS | Packet Tracer | Session | Result |
| --- | --- | --- | --- |
| Parrot Security 7.5 (echo) | 9.0.1 | Wayland (XWayland / xcb) | Works |

Tested another setup? Open an issue using the template, and please include the `--check` output.

## Troubleshooting

**`sh: 1: last: not found` when starting Packet Tracer**
Packet Tracer calls the `last` command at startup. On Parrot Security 7.5 it was missing, and installing `wtmpdb` fixed it:

    sudo apt install wtmpdb

Run `./fix-packettracer.sh --check` to see whether `last` is available.

## Development

```bash
shellcheck fix-packettracer.sh tests/smoke-test.sh
./tests/smoke-test.sh      # uses a fake AppImage, no Cisco files needed
```

## Disclaimer

This is an independent community workaround, not affiliated with or endorsed by Cisco. Cisco Packet Tracer and its trademarks remain Cisco's property; obtain and use the software under Cisco's own terms. Do not commit Cisco `.deb`, `.AppImage` or extracted application files to this repository.

## License

MIT for the scripts and documentation in this repository (see [LICENSE](LICENSE)). It does not apply to Cisco software.
