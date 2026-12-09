#!/usr/bin/env bash
# Smoke test using a FAKE AppImage. No Cisco files are needed or used.
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="${ROOT}/fix-packettracer.sh"
WORK="$(mktemp -d)"
SUDO=""; [[ "${EUID}" -eq 0 ]] || SUDO="sudo"
trap '${SUDO} rm -rf -- "${WORK}"' EXIT

export PT_DIR="${WORK}/pt" LAUNCHER="${WORK}/bin/packettracer"
mkdir -p "${PT_DIR}" "${WORK}/bin"

cat > "${PT_DIR}/packettracer.AppImage" <<'FAKE'
#!/usr/bin/env bash
if [[ "$1" == "--appimage-extract" ]]; then
  mkdir -p squashfs-root/opt/pt/bin/platforms
  printf '#!/usr/bin/env bash\necho "ARGS=$* QPA=$QT_QPA_PLATFORM"\n' > squashfs-root/opt/pt/bin/PacketTracer
  chmod +x squashfs-root/opt/pt/bin/PacketTracer
fi
FAKE
chmod +x "${PT_DIR}/packettracer.AppImage"

pass() { printf 'PASS: %s\n' "$*"; }
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }

if "${SCRIPT}" --check >/dev/null 2>&1; then fail "--check should fail before install"; fi
pass "--check fails before install"

"${SCRIPT}" -y --keep-appimage >/dev/null 2>&1
[[ -x "${LAUNCHER}" ]] || fail "launcher not installed"
pass "launcher installed"

out="$("${LAUNCHER}" hello)"
[[ "${out}" == *"--no-sandbox hello"* && "${out}" == *"QPA=xcb"* ]] || fail "launcher output wrong: ${out}"
pass "launcher sets xcb and --no-sandbox"

out="$(PT_KEEP_SANDBOX=1 "${LAUNCHER}" hello)"
[[ "${out}" != *"--no-sandbox"* ]] || fail "PT_KEEP_SANDBOX=1 not honoured"
pass "PT_KEEP_SANDBOX=1 honoured"

"${SCRIPT}" --check >/dev/null 2>&1 || fail "--check should pass after install"
pass "--check passes after install"

for _ in 1 2 3; do sleep 1; "${SCRIPT}" -y --keep-appimage >/dev/null 2>&1; done
count=$(find "${PT_DIR}" -maxdepth 1 -name 'squashfs-root.bak.*' | wc -l)
[[ "${count}" -eq 1 ]] || fail "expected 1 backup, found ${count}"
pass "old backups pruned (KEEP_BACKUPS=1)"

"${SCRIPT}" --uninstall --purge >/dev/null 2>&1
[[ ! -e "${LAUNCHER}" && ! -e "${PT_DIR}/squashfs-root" ]] || fail "uninstall --purge left files"
[[ -f "${PT_DIR}/packettracer.AppImage" ]] || fail "uninstall must not delete the AppImage"
pass "uninstall --purge cleans up and keeps the AppImage"

echo "All smoke tests passed."
