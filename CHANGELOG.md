# Changelog


## [1.0.1] - 2026-12-09

### Fixed
- Improved launcher and backup handling.
- Fixed uninstall backup detection.
- Improved environment variable preservation during privilege escalation.
- Improved installation smoke-test coverage.

### Tests
- ShellCheck
- Bash syntax validation
- Smoke tests using a fake AppImage


## 1.0.0 - Initial release
- Fixes the Packet Tracer 9.0.1 launch failure on Parrot OS and other Debian-based systems (Qt platform plugin path and QtWebEngine sandbox crash).
- Extracts the AppImage safely (temp directory first, old extraction kept as a backup).
- Installs a launcher at `/usr/local/bin/packettracer`.
- `--check`, `--uninstall`, `--purge`, `--yes`, `--remove-appimage`, `--keep-appimage`, `--help`, `--version`.
- Environment overrides: `PT_DIR`, `APPIMAGE`, `LAUNCHER`, `KEEP_BACKUPS`; runtime opt-out of `--no-sandbox` with `PT_KEEP_SANDBOX=1`.
- ShellCheck and smoke-test CI.
