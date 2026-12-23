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

echo "[NeonOS] Ensuring host build dependencies are installed..."
REQUIRED_DEPS=(
    live-build
    debootstrap
    squashfs-tools
    xorriso
    isolinux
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
        echo "[NeonOS] Linking /usr/share/debootstrap/scripts/kali-rolling -> sid"
        ln -sf /usr/share/debootstrap/scripts/sid /usr/share/debootstrap/scripts/kali-rolling
    else
        echo "Error: /usr/share/debootstrap/scripts/sid not found; cannot bootstrap kali-rolling." >&2
        exit 1
    fi
fi

# Ensure Kali archive keyring exists locally
KEYRING="/usr/share/keyrings/kali-archive-keyring.gpg"
if [ ! -f "$KEYRING" ]; then
    echo "[NeonOS] Fetching Kali archive keyring..."
    mkdir -p /usr/share/keyrings
    curl -fsSL https://archive.kali.org/archive-keyring.gpg -o "$KEYRING"
fi

# Generate wallpapers if missing
WALL_DIR="${REPO_ROOT}/live-build/config/includes.chroot/usr/share/backgrounds/neon-os"
if [ ! -f "${WALL_DIR}/cyber-neon.png" ] || \
   [ ! -f "${WALL_DIR}/stealth-macos.png" ] || \
   [ ! -f "${WALL_DIR}/matrix-phosphor.png" ]; then
    echo "[NeonOS] Generating wallpapers..."
    python3 "${REPO_ROOT}/scripts/generate-wallpapers.py" "$WALL_DIR"
fi

# Prepare clean live-build workspace
BUILD_DIR="${REPO_ROOT}/build"
DIST_DIR="${REPO_ROOT}/dist"
mkdir -p "$BUILD_DIR" "$DIST_DIR"

echo "[NeonOS] Preparing clean live-build workspace at ${BUILD_DIR}..."
if [ -d "${BUILD_DIR}/.build" ] || [ -f "${BUILD_DIR}/config/binary" ]; then
    (cd "$BUILD_DIR" && lb clean --purge) || true
fi
rm -rf "${BUILD_DIR}/config"
mkdir -p "${BUILD_DIR}/config"

rsync -a "${REPO_ROOT}/live-build/config/" "${BUILD_DIR}/config/"

# Ensure hooks and custom binaries stay executable after copy
chmod 0755 "${BUILD_DIR}"/config/hooks/live/*.hook.chroot 2>/dev/null || true
chmod 0755 "${BUILD_DIR}"/config/includes.chroot/usr/local/bin/neon-* 2>/dev/null || true

# Embed Kali archive keyring for chroot & binary stages
mkdir -p "${BUILD_DIR}/config/archives"
cp -f "$KEYRING" "${BUILD_DIR}/config/archives/kali.key.chroot"
cp -f "$KEYRING" "${BUILD_DIR}/config/archives/kali.key.binary"

cd "$BUILD_DIR"

echo "[NeonOS] Running lb config for ${DISTRO_NAME} ${DISTRO_VERSION} (${ISO_ARCH})..."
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
    --bootloaders "grub-efi syslinux" \
    --debian-installer false \
    --iso-application "${DISTRO_NAME} ${DISTRO_VERSION}" \
    --iso-publisher "${DISTRO_NAME}" \
    --iso-volume "${DISTRO_NAME}" \
    --memtest none \
    --compression "${SQUASHFS_COMP}" \
    --apt-indices false \
    --apt-recommends true \
    --debootstrap-options "--keyring=${KEYRING} --include=ca-certificates,gnupg" \
    --bootappend-live "boot=live components quiet splash hostname=${LIVE_HOSTNAME} username=${LIVE_USER}"

echo "[NeonOS] Starting lb build (this can take 20-45 minutes depending on internet speed & CPU)..."
lb build 2>&1 | tee "${BUILD_DIR}/build.log"

BUILT_ISO="$(ls -1 "${BUILD_DIR}"/*.hybrid.iso "${BUILD_DIR}"/*.iso 2>/dev/null | head -n1 || true)"
if [ -z "$BUILT_ISO" ] || [ ! -f "$BUILT_ISO" ]; then
    echo "Error: lb build finished without producing an ISO file. Check ${BUILD_DIR}/build.log" >&2
    exit 1
fi

OUT_ISO="${DIST_DIR}/${ISO_FILENAME}"
cp -f "$BUILT_ISO" "$OUT_ISO"
(cd "$DIST_DIR" && sha256sum "${ISO_FILENAME}" > "${ISO_FILENAME}.sha256")

echo ""
echo "================================================================"
echo " [NeonOS] Build complete!"
echo " ISO:    ${OUT_ISO}"
echo " SHA256: ${OUT_ISO}.sha256"
echo " Size:   $(du -h "$OUT_ISO" | cut -f1)"
echo "================================================================"
