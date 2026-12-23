#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
source "${REPO_ROOT}/config.env"

if [ "$(uname -s)" != "Linux" ]; then
    echo "Error: build-iso.sh must run on Linux (x86_64). On macOS, use ./scripts/build-docker.sh" >&2
    exit 1
fi

ARCH="$(uname -m)"
if [ "$ARCH" != "x86_64" ]; then
    echo "Error: expected x86_64 Linux host or container, got '${ARCH}'." >&2
    exit 1
fi

if [ "$(id -u)" -ne 0 ]; then
    echo "Error: please run as root (e.g., sudo ./scripts/build-iso.sh)" >&2
    exit 1
fi

# Always use native Linux filesystem for debootstrap/chroot when NEON_BUILD_DIR is set (avoids virtiofs errors)
BUILD_DIR="${NEON_BUILD_DIR:-${REPO_ROOT}/build}"
DIST_DIR="${REPO_ROOT}/dist"
mkdir -p "$BUILD_DIR" "$DIST_DIR"

save_log() {
    if [ -f "${BUILD_DIR}/build.log" ]; then
        cp -f "${BUILD_DIR}/build.log" "${DIST_DIR}/build.log" 2>/dev/null || true
    fi
}
trap save_log EXIT

echo "[Daddu OS] Ensuring host build dependencies are installed..."
REQUIRED_DEPS=(
    live-build
    debootstrap
    squashfs-tools
    zstd
    xorriso
    isolinux
    syslinux
    syslinux-common
    grub-efi-amd64-bin
    grub-pc-bin
    mtools
    dosfstools
    ca-certificates
    curl
    gnupg
    python3
    rsync
)

MISSING_DEPS=()
for pkg in "${REQUIRED_DEPS[@]}"; do
    if ! dpkg -s "$pkg" >/dev/null 2>&1; then
        MISSING_DEPS+=("$pkg")
    fi
done

if [ "${#MISSING_DEPS[@]}" -gt 0 ]; then
    export DEBIAN_FRONTEND=noninteractive
    apt-get update
    apt-get install -y --no-install-recommends "${MISSING_DEPS[@]}"
fi

# Ensure debootstrap knows about kali-rolling on Ubuntu/Debian hosts
if [ ! -e /usr/share/debootstrap/scripts/kali-rolling ]; then
    if [ -e /usr/share/debootstrap/scripts/sid ]; then
        echo "[Daddu OS] Linking /usr/share/debootstrap/scripts/kali-rolling -> sid"
        ln -sf /usr/share/debootstrap/scripts/sid /usr/share/debootstrap/scripts/kali-rolling
    else
        echo "Error: /usr/share/debootstrap/scripts/sid not found; cannot bootstrap kali-rolling." >&2
        exit 1
    fi
fi

# Rosetta 2 compatibility: ensure /proc is mounted before debootstrap's `in_target /bin/true` check
if [ -f /usr/share/debootstrap/scripts/debian-common ] && grep -q '^[[:space:]]*in_target /bin/true' /usr/share/debootstrap/scripts/debian-common; then
    if ! grep -B2 'in_target /bin/true' /usr/share/debootstrap/scripts/debian-common | grep -q 'setup_proc'; then
        echo "[Daddu OS] Patching debootstrap debian-common for chroot /proc (Rosetta 2 compatibility)..."
        sed -i 's|^\([[:space:]]*\)in_target /bin/true|\1if ! doing_variant fakechroot; then setup_proc; fi\n\1in_target /bin/true|' /usr/share/debootstrap/scripts/debian-common
    fi
fi

# Rosetta 2 compatibility: ensure /proc is mounted before live-build's Chroot() helper calls chroot
if [ -f /usr/share/live/build/functions/chroot.sh ] && ! grep -q '_AUTO_PROC' /usr/share/live/build/functions/chroot.sh; then
    echo "[Daddu OS] Patching live-build Chroot() helper for chroot /proc (Rosetta 2 compatibility)..."
    python3 - <<'PY'
from pathlib import Path
p = Path("/usr/share/live/build/functions/chroot.sh")
text = p.read_text(encoding="utf-8")
old = '\t${_LINUX32} chroot "${CHROOT}"'
if old not in text:
    raise SystemExit("Expected chroot invocation not found in chroot.sh")
new = (
    '\tlocal _AUTO_PROC=0\n'
    '\tif [ ! -e "${CHROOT}/proc/self/exe" ]; then\n'
    '\t\tmkdir -p "${CHROOT}/proc"\n'
    '\t\tmount -t proc proc "${CHROOT}/proc" && _AUTO_PROC=1 || true\n'
    '\tfi\n'
    '\tlocal _RET=0\n'
    '\t${_LINUX32} chroot "${CHROOT}"'
)
text = text.replace(old, new, 1)
text = text.replace(
    "\n\treturn ${?}\n",
    '\n\t_RET=${?}\n'
    '\tif [ "${_AUTO_PROC}" -eq 1 ]; then\n'
    '\t\tumount "${CHROOT}/proc" 2>/dev/null || true\n'
    '\tfi\n'
    '\treturn ${_RET}\n',
    1,
)
p.write_text(text, encoding="utf-8")
PY
fi

# Ensure Kali archive keyring exists locally
KEYRING="/usr/share/keyrings/kali-archive-keyring.gpg"
if [ ! -f "$KEYRING" ]; then
    echo "[Daddu OS] Fetching Kali archive keyring..."
    mkdir -p /usr/share/keyrings
    curl -fsSL https://archive.kali.org/archive-keyring.gpg -o "$KEYRING"
fi

# Generate wallpapers if missing
WALL_DIR="${REPO_ROOT}/live-build/config/includes.chroot/usr/share/backgrounds/neon-os"
if [ ! -f "${WALL_DIR}/eclipse.png" ] || \
   [ ! -f "${WALL_DIR}/cyber-neon.png" ] || \
   [ ! -f "${WALL_DIR}/stealth-macos.png" ] || \
   [ ! -f "${WALL_DIR}/matrix-phosphor.png" ]; then
    echo "[Daddu OS] Generating wallpapers..."
    python3 "${REPO_ROOT}/scripts/generate-wallpapers.py" "$WALL_DIR"
fi

echo "[Daddu OS] Preparing clean live-build workspace at ${BUILD_DIR}..."
if [ -d "${BUILD_DIR}/.build" ] || [ -f "${BUILD_DIR}/config/binary" ]; then
    (cd "$BUILD_DIR" && lb clean) || true
fi
rm -rf "${BUILD_DIR}/config"
mkdir -p "${BUILD_DIR}/config"

rsync -a "${REPO_ROOT}/live-build/config/" "${BUILD_DIR}/config/"

# Ensure hooks and custom binaries stay executable after copy
chmod 0755 "${BUILD_DIR}"/config/hooks/live/*.hook.chroot 2>/dev/null || true
chmod 0755 "${BUILD_DIR}"/config/hooks/normal/*.hook.binary 2>/dev/null || true
chmod 0755 "${BUILD_DIR}"/config/includes.chroot/usr/local/bin/neon-* 2>/dev/null || true
chmod 0755 "${BUILD_DIR}"/config/includes.chroot/usr/local/bin/daddu-* 2>/dev/null || true
chmod 0755 "${BUILD_DIR}"/config/includes.chroot/etc/skel/Desktop/*.desktop 2>/dev/null || true

# Embed Kali archive keyring for chroot & binary stages
mkdir -p "${BUILD_DIR}/config/archives"
cp -f "$KEYRING" "${BUILD_DIR}/config/archives/kali.key.chroot"
cp -f "$KEYRING" "${BUILD_DIR}/config/archives/kali.key.binary"

cd "$BUILD_DIR"

echo "[Daddu OS] Running lb config for ${DISTRO_NAME} ${DISTRO_VERSION} (${ISO_ARCH})..."
lb config \
    --mode debian \
    --distribution "${ISO_DISTRIBUTION}" \
    --architectures "${ISO_ARCH}" \
    --archive-areas "${ARCHIVE_AREAS}" \
    --mirror-bootstrap "${KALI_MIRROR}" \
    --mirror-chroot "${KALI_MIRROR}" \
    --mirror-chroot-security "${KALI_MIRROR}" \
    --mirror-binary "${KALI_MIRROR}" \
    --mirror-binary-security "${KALI_MIRROR}" \
    --security false \
    --updates false \
    --binary-images iso-hybrid \
    --bootloaders "grub-pc,grub-efi" \
    --debian-installer none \
    --iso-application "${DISTRO_NAME} ${DISTRO_VERSION}" \
    --iso-publisher "${DISTRO_NAME}" \
    --iso-volume "${ISO_VOLUME:-DADDU_OS}" \
    --memtest none \
    --chroot-squashfs-compression-type "${SQUASHFS_COMP}" \
    --chroot-squashfs-compression-level 15 \
    --apt-indices false \
    --apt-recommends true \
    --debootstrap-options "--keyring=${KEYRING} --include=ca-certificates,gnupg" \
    --bootappend-live "boot=live components quiet splash hostname=${LIVE_HOSTNAME} username=${LIVE_USER}"

echo "[Daddu OS] Starting lb build (this can take 20-45 minutes depending on internet speed & CPU)..."
lb build 2>&1 | tee "${BUILD_DIR}/build.log"

BUILT_ISO="$(ls -1 "${BUILD_DIR}"/*.hybrid.iso "${BUILD_DIR}"/*.iso 2>/dev/null | head -n1 || true)"
if [ -z "$BUILT_ISO" ] || [ ! -f "$BUILT_ISO" ]; then
    echo "Error: lb build finished without producing an ISO file. Check ${DIST_DIR}/build.log" >&2
    exit 1
fi

OUT_ISO="${DIST_DIR}/${ISO_FILENAME}"
cp -f "$BUILT_ISO" "$OUT_ISO"
(cd "$DIST_DIR" && sha256sum "${ISO_FILENAME}" > "${ISO_FILENAME}.sha256")
save_log

echo ""
echo "================================================================"
echo " [Daddu OS] Build complete!"
echo " ISO:    ${OUT_ISO}"
echo " SHA256: ${OUT_ISO}.sha256"
echo " Size:   $(du -h "$OUT_ISO" | cut -f1)"
echo "================================================================"
