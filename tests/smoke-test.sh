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

# Run the script with stdin closed (so it never prompts and never installs
# packages) and show its full output if it fails.
run_script() {
     echo "DEBUG: Running fix-packettracer.sh $*"

    local out
    if ! out="$("${SCRIPT}" "$@" </dev/null 2>&1)"; then
        echo "DEBUG: Installation script failed:"
        printf '%s\n' "${out}" >&2
        fail "fix-packettracer.sh $* exited with an error"
    fi

    echo "DEBUG: Script completed successfully"
}

if "${SCRIPT}" --check >/dev/null 2>&1; then fail "--check should fail before install"; fi
pass "--check fails before install"

run_script --keep-appimage
[[ -x "${LAUNCHER}" ]] || fail "launcher not installed"
pass "launcher installed"

out="$("${LAUNCHER}" hello)"
[[ "${out}" == *"--no-sandbox hello"* && "${out}" == *"QPA=xcb"* ]] || fail "launcher output wrong: ${out}"
pass "launcher sets xcb and --no-sandbox"

out="$(PT_KEEP_SANDBOX=1 "${LAUNCHER}" hello)"
[[ "${out}" != *"--no-sandbox"* ]] || fail "PT_KEEP_SANDBOX=1 not honoured"
pass "PT_KEEP_SANDBOX=1 honoured"

run_script --check
pass "--check passes after install"

for _ in 1 2 3; do sleep 1; run_script --keep-appimage; done
count=$(find "${PT_DIR}" -maxdepth 1 -name 'squashfs-root.bak.*' | wc -l)
[[ "${count}" -eq 1 ]] || fail "expected 1 backup, found ${count}"
pass "old backups pruned (KEEP_BACKUPS=1)"

run_script --uninstall --purge
[[ ! -e "${LAUNCHER}" && ! -e "${PT_DIR}/squashfs-root" ]] || fail "uninstall --purge left files"
[[ -f "${PT_DIR}/packettracer.AppImage" ]] || fail "uninstall must not delete the AppImage"
pass "uninstall --purge cleans up and keeps the AppImage"

echo "All smoke tests passed."
