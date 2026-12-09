#!/usr/bin/env bash
#
# packettracer-parrot-fix
#
# Repairs the Cisco Packet Tracer 9.0.1 launcher on Parrot OS and other
# Debian-family systems (Qt platform plugin path + QtWebEngine sandbox crash).
#
# This script does NOT download or redistribute Packet Tracer. Install it from
# Cisco Networking Academy / Skills for All first.
#
# License: MIT (applies to this script only, not to Cisco software).
#
set -Eeuo pipefail

readonly PTFIX_VERSION="1.0.1"
readonly MARKER="# Managed by packettracer-parrot-fix"

# Everything below can be overridden from the environment, e.g.
#   PT_DIR=/opt/pt LAUNCHER=/usr/local/bin/packettracer ./fix-packettracer.sh
PT_DIR="${PT_DIR:-/opt/pt}"
APPIMAGE="${APPIMAGE:-${PT_DIR}/packettracer.AppImage}"
LAUNCHER="${LAUNCHER:-/usr/local/bin/packettracer}"
KEEP_BACKUPS="${KEEP_BACKUPS:-1}"
EXTRACTED_DIR="${PT_DIR}/squashfs-root"

MODE="install"
ASSUME_YES=0
REMOVE_APPIMAGE="ask"
PURGE=0
TMP_EXTRACT_DIR=""

log()  { printf '[INFO] %s\n' "$*"; }
warn() { printf '[WARN] %s\n' "$*" >&2; }
die()  { printf '[ERROR] %s\n' "$*" >&2; exit 1; }

usage() {
    cat <<USAGE
packettracer-parrot-fix ${PTFIX_VERSION}

Usage: $(basename "$0") [options]

Modes:
  (default)           Extract the AppImage and install the fixed launcher
  --check             Diagnose the current setup (no changes, no root needed)
  --uninstall         Remove the launcher installed by this script
    --purge           ...and also delete the extracted app and its backups

Options:
  -y, --yes           Answer yes to package-install prompts (never deletes the AppImage)
  --remove-appimage   Delete the original AppImage after a successful install
  --keep-appimage     Keep the original AppImage (no prompt)
  -h, --help          Show this help
  -V, --version       Show version

Environment overrides:
  PT_DIR (default /opt/pt)   APPIMAGE   LAUNCHER (default /usr/local/bin/packettracer)
  KEEP_BACKUPS (default 1)   number of old extractions to keep
  PT_KEEP_SANDBOX=1          (at runtime) start Packet Tracer WITHOUT --no-sandbox
USAGE
}

cleanup() {
    if [[ -n "${TMP_EXTRACT_DIR}" && -d "${TMP_EXTRACT_DIR}" ]]; then
        rm -rf -- "${TMP_EXTRACT_DIR}"
    fi
}
trap cleanup EXIT

SCRIPT_PATH="$(readlink -f -- "${BASH_SOURCE[0]}")"
ORIG_ARGS=("$@")

while (($#)); do
    case "$1" in
        --check)           MODE="check" ;;
        --uninstall)       MODE="uninstall" ;;
        --purge)           PURGE=1 ;;
        -y|--yes)          ASSUME_YES=1 ;;
        --remove-appimage) REMOVE_APPIMAGE="yes" ;;
        --keep-appimage)   REMOVE_APPIMAGE="no" ;;
        -h|--help)         usage; exit 0 ;;
        -V|--version)      echo "${PTFIX_VERSION}"; exit 0 ;;
        *)                 die "Unknown option: $1 (try --help)" ;;
    esac
    shift
done

[[ "${KEEP_BACKUPS}" =~ ^[0-9]+$ ]] || die "KEEP_BACKUPS must be a non-negative integer."
((PURGE == 0)) || [[ "${MODE}" == "uninstall" ]] || die "--purge only makes sense with --uninstall."

confirm() {
    local prompt="$1" answer
    if ((ASSUME_YES)); then return 0; fi
    [[ -t 0 ]] || return 1
    read -r -p "${prompt} [y/N] " answer
    [[ "${answer}" =~ ^[Yy]$ ]]
}

# Locate the PacketTracer executable inside an extracted tree.
find_binary() {
    local root="$1" candidate="$1/opt/pt/bin/PacketTracer"
    if [[ -x "${candidate}" ]]; then
        printf '%s' "${candidate}"
        return 0
    fi
    find "${root}" -maxdepth 5 -type f -name PacketTracer -perm -u+x -print -quit 2>/dev/null
}

# Read one field from /etc/os-release without polluting this script's variables.
# shellcheck disable=SC1091
os_field() { ( . /etc/os-release 2>/dev/null; eval "printf '%s' \"\${${1}:-}\"" ); }

has_fuse2() { ldconfig -p 2>/dev/null | grep -qE 'libfuse\.so\.2'; }

# ---------------------------------------------------------------- check ----
run_check() {
    local failures=0 bin="" bin_dir="" missing=""

    ok()   { printf '[ OK ] %s\n' "$*"; }
    fail() { printf '[FAIL] %s\n' "$*"; failures=$((failures + 1)); }
    info() { printf '[INFO] %s\n' "$*"; }

    if [[ -r /etc/os-release ]]; then
        info "OS: $(os_field PRETTY_NAME)"
    fi
    info "Session type: ${XDG_SESSION_TYPE:-unknown} (this fix forces the xcb/X11 Qt backend)"

    if [[ -d "${PT_DIR}" ]]; then ok "Install directory exists: ${PT_DIR}"
    else fail "Install directory missing: ${PT_DIR}"; fi

    if [[ -f "${APPIMAGE}" ]]; then ok "AppImage present: ${APPIMAGE}"
    else info "AppImage not present (fine if already extracted): ${APPIMAGE}"; fi

    if has_fuse2; then ok "libfuse.so.2 available"
    else info "libfuse.so.2 not found (only needed to run the AppImage itself)"; fi

    if [[ -d "${EXTRACTED_DIR}" ]]; then
        bin="$(find_binary "${EXTRACTED_DIR}")"
        if [[ -n "${bin}" ]]; then
            ok "Extracted binary: ${bin}"
            bin_dir="$(dirname -- "${bin}")"
            if [[ -d "${bin_dir}/platforms" ]]; then ok "Qt platforms directory found"
            else fail "Qt platforms directory missing: ${bin_dir}/platforms"; fi
            if command -v ldd >/dev/null 2>&1; then
                missing="$(LD_LIBRARY_PATH="${bin_dir}" ldd "${bin}" 2>/dev/null | grep 'not found' || true)"
                if [[ -z "${missing}" ]]; then ok "No missing shared libraries"
                else fail "Missing shared libraries:"; printf '%s\n' "${missing}"; fi
            fi
        else
            fail "PacketTracer binary not found under ${EXTRACTED_DIR}"
        fi
    else
        fail "Not extracted yet: ${EXTRACTED_DIR} (run the script without --check)"
    fi

    if [[ -f "${LAUNCHER}" ]] && grep -qF "${MARKER}" "${LAUNCHER}"; then
        ok "Launcher installed: ${LAUNCHER}"
    elif [[ -e "${LAUNCHER}" ]]; then
        fail "${LAUNCHER} exists but was not created by this script"
    else
        fail "Launcher not installed: ${LAUNCHER}"
    fi

    ((failures == 0)) && { log "All checks passed."; return 0; }
    warn "${failures} check(s) failed."
    return 1
}

if [[ "${MODE}" == "check" ]]; then
    run_check
    exit $?
fi

# ------------------------------------------------- privilege escalation ----
if [[ "${EUID}" -ne 0 ]]; then
    command -v sudo >/dev/null 2>&1 || die "sudo is required. Install sudo or run as root."
    log "Administrator privileges are required; requesting sudo."
    exec sudo --preserve-env=PT_DIR,APPIMAGE,LAUNCHER,KEEP_BACKUPS \
        bash "${SCRIPT_PATH}" "${ORIG_ARGS[@]}"
fi

# ------------------------------------------------------------ uninstall ----
if [[ "${MODE}" == "uninstall" ]]; then
    if [[ -f "${LAUNCHER}" ]] && grep -qF "${MARKER}" "${LAUNCHER}"; then
        rm -f -- "${LAUNCHER}"
        log "Removed launcher: ${LAUNCHER}"
        latest_backup=""
        shopt -s nullglob
        launcher_backups=("${LAUNCHER}".bak.*)
        shopt -u nullglob

        if ((${#launcher_backups[@]} > 0)); then
            latest_backup="${launcher_backups[-1]}"
            log "A previous launcher backup exists: ${latest_backup} (restore it manually if wanted)."
        fi
    elif [[ -e "${LAUNCHER}" ]]; then
        warn "${LAUNCHER} was not created by this script; leaving it untouched."
    else
        log "No launcher found at ${LAUNCHER}."
    fi

    if ((PURGE)); then
        for d in "${EXTRACTED_DIR}" "${EXTRACTED_DIR}".bak.*; do
            if [[ -e "${d}" ]]; then rm -rf -- "${d}"; log "Deleted ${d}"; fi
        done
    else
        log "Extracted files in ${EXTRACTED_DIR} were kept (use --purge to delete them)."
    fi
    exit 0
fi

# -------------------------------------------------------------- install ----
[[ -r /etc/os-release ]] || die "Cannot identify the operating system."
OS_ID="$(os_field ID)"
OS_ID_LIKE="$(os_field ID_LIKE)"
case "${OS_ID}" in
    debian|parrot|ubuntu|linuxmint|kali) ;;
    *)
        case " ${OS_ID_LIKE} " in
            *" debian "*) ;;
            *) warn "Not identified as Debian-based (ID=${OS_ID:-unknown}); this is unsupported." ;;
        esac
        ;;
esac

[[ -d "${PT_DIR}" ]] || die "${PT_DIR} does not exist. Install Packet Tracer from Cisco first."
[[ -f "${APPIMAGE}" ]] || die "Expected AppImage not found: ${APPIMAGE}
Install Packet Tracer from Cisco and check its layout (try --check). No Cisco binary is provided by this repository."
[[ -x "${APPIMAGE}" ]] || chmod 0755 "${APPIMAGE}"

if ! has_fuse2; then
    warn "FUSE 2 runtime library (libfuse.so.2) was not found."
    if command -v apt-get >/dev/null 2>&1; then
        if confirm "Attempt to install libfuse2 (or libfuse2t64)?"; then
            apt-get update || warn "apt-get update failed; continuing (FUSE is not required for extraction)."
            if apt-cache show libfuse2 >/dev/null 2>&1; then
                apt-get install -y libfuse2 || warn "Could not install libfuse2; continuing."
            elif apt-cache show libfuse2t64 >/dev/null 2>&1; then
                apt-get install -y libfuse2t64 || warn "Could not install libfuse2t64; continuing."
            else
                warn "Neither libfuse2 nor libfuse2t64 is available from your APT repositories."
            fi
        else
            warn "Skipping FUSE installation; extraction does not require it."
        fi
    fi
fi

# Extract to a temp dir first so a failed run never destroys a working install.
TMP_EXTRACT_DIR="$(mktemp -d "${PT_DIR}/.pt-extract.XXXXXX")"
log "Extracting the AppImage (this may take a while)..."
( cd "${TMP_EXTRACT_DIR}" && "${APPIMAGE}" --appimage-extract >/dev/null )

[[ -d "${TMP_EXTRACT_DIR}/squashfs-root" ]] || die "Extraction did not create squashfs-root."
NEW_BIN="$(find_binary "${TMP_EXTRACT_DIR}/squashfs-root")"
[[ -n "${NEW_BIN}" ]] || die "PacketTracer executable not found in the extracted image."
chmod -R a+rX "${TMP_EXTRACT_DIR}/squashfs-root"

if [[ -e "${EXTRACTED_DIR}" ]]; then
    backup_dir="${EXTRACTED_DIR}.bak.$(date +%Y%m%d-%H%M%S)"
    log "Moving existing extraction to ${backup_dir}"
    mv -- "${EXTRACTED_DIR}" "${backup_dir}"
fi
mv -- "${TMP_EXTRACT_DIR}/squashfs-root" "${EXTRACTED_DIR}"
rmdir -- "${TMP_EXTRACT_DIR}"
TMP_EXTRACT_DIR=""

# Prune old extractions (they are large). Timestamps sort lexicographically.
shopt -s nullglob
backups=("${EXTRACTED_DIR}".bak.*)
shopt -u nullglob
excess=$(( ${#backups[@]} - KEEP_BACKUPS ))
for ((i = 0; i < excess; i++)); do
    log "Deleting old backup ${backups[i]}"
    rm -rf -- "${backups[i]}"
done

BIN="$(find_binary "${EXTRACTED_DIR}")"
[[ -n "${BIN}" ]] || die "PacketTracer binary missing after install."
BIN_DIR="$(dirname -- "${BIN}")"
PLATFORMS_DIR="${BIN_DIR}/platforms"
[[ -d "${PLATFORMS_DIR}" ]] || warn "Qt platforms directory not found at ${PLATFORMS_DIR}; verify this build."

write_launcher() {
    local tmp
    mkdir -p -- "$(dirname -- "${LAUNCHER}")"

    if [[ -f "${LAUNCHER}" && ! -L "${LAUNCHER}" ]] && ! grep -qF "${MARKER}" "${LAUNCHER}"; then
        local backup
        backup="${LAUNCHER}.bak.$(date +%Y%m%d-%H%M%S)"
        log "Backing up existing launcher to ${backup}"
        cp -a -- "${LAUNCHER}" "${backup}"
    fi

    tmp="$(mktemp "${LAUNCHER}.tmp.XXXXXX")"
    cat >"${tmp}" <<LAUNCHER_EOF
#!/usr/bin/env bash
${MARKER}
export QT_QPA_PLATFORM="\${QT_QPA_PLATFORM:-xcb}"
export QT_QPA_PLATFORM_PLUGIN_PATH="${PLATFORMS_DIR}"
export LD_LIBRARY_PATH="${BIN_DIR}\${LD_LIBRARY_PATH:+:\${LD_LIBRARY_PATH}}"
extra_args=()
if [[ "\${PT_KEEP_SANDBOX:-0}" != "1" ]]; then
    extra_args+=(--no-sandbox)
fi
exec "${BIN}" "\${extra_args[@]}" "\$@"
LAUNCHER_EOF
    chmod 0755 "${tmp}"
    chown root:root "${tmp}"
    mv -f -- "${tmp}" "${LAUNCHER}"
    log "Installed launcher: ${LAUNCHER}"
}
write_launcher

if command -v ldd >/dev/null 2>&1; then
    missing="$(LD_LIBRARY_PATH="${BIN_DIR}" ldd "${BIN}" 2>/dev/null | grep 'not found' || true)"
    if [[ -n "${missing}" ]]; then
        warn "Some shared libraries are missing; Packet Tracer may still fail to start:"
        printf '%s\n' "${missing}" >&2
    fi
fi

log "Done. Launch with: $(basename -- "${LAUNCHER}")   (diagnose with: $(basename -- "$0") --check)"
if [[ "${LAUNCHER}" == /usr/local/bin/* ]]; then
    log "Note: /usr/local/bin takes precedence over /usr/bin in PATH, so any package-provided launcher is not modified."
fi

case "${REMOVE_APPIMAGE}" in
    yes)
        rm -f -- "${APPIMAGE}"
        log "Removed the original AppImage."
        ;;
    no)
        log "Kept the original AppImage."
        ;;
    ask)
        if ((ASSUME_YES == 0)) && [[ -t 0 ]]; then
            read -r -p "Remove the original AppImage at ${APPIMAGE} to save disk space? [y/N] " answer
            if [[ "${answer}" =~ ^[Yy]$ ]]; then
                rm -f -- "${APPIMAGE}"
                log "Removed the original AppImage."
            else
                log "Kept the original AppImage."
            fi
        else
            log "Kept the original AppImage."
        fi
        ;;
esac
