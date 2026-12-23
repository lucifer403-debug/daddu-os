#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

echo "[1/5] Checking bash syntax on scripts and live-build hooks..."
for f in \
    "${REPO_ROOT}"/scripts/*.sh \
    "${REPO_ROOT}"/live-build/config/hooks/live/*.hook.chroot \
    "${REPO_ROOT}"/live-build/config/hooks/normal/*.hook.binary \
    "${REPO_ROOT}"/live-build/config/includes.chroot/usr/local/bin/neon-tools \
    "${REPO_ROOT}"/live-build/config/includes.chroot/usr/local/bin/neon-picom-start \
    "${REPO_ROOT}"/live-build/config/includes.chroot/usr/local/bin/neon-panel-status \
    "${REPO_ROOT}"/live-build/config/includes.chroot/usr/local/bin/daddu-quickshare-toggle \
    "${REPO_ROOT}"/live-build/config/includes.chroot/usr/local/bin/daddu-apply-wallpaper \
    "${REPO_ROOT}"/live-build/config/includes.chroot/usr/share/calamares/helpers/calamares-bootloader-config \
    "${REPO_ROOT}"/live-build/config/includes.chroot/usr/share/calamares/helpers/calamares-sources-media \
    "${REPO_ROOT}"/live-build/config/includes.chroot/usr/share/calamares/helpers/calamares-sources-final
do
    bash -n "$f"
    echo "  OK: ${f#${REPO_ROOT}/}"
done

echo "[2/5] Checking Python syntax..."
python3 -m py_compile \
    "${REPO_ROOT}/scripts/generate-wallpapers.py" \
    "${REPO_ROOT}/live-build/config/includes.chroot/usr/local/bin/neon-studio" \
    "${REPO_ROOT}/live-build/config/includes.chroot/usr/local/bin/daddu-eclipse-greeter" \
    "${REPO_ROOT}/tests/test_neon_studio.py"
echo "  OK: Python files compile cleanly"

echo "[3/5] Checking executable permissions..."
for exe in \
    "${REPO_ROOT}/scripts/build-iso.sh" \
    "${REPO_ROOT}/scripts/build-docker.sh" \
    "${REPO_ROOT}/scripts/flash-usb.sh" \
    "${REPO_ROOT}/scripts/validate.sh" \
    "${REPO_ROOT}/scripts/generate-wallpapers.py" \
    "${REPO_ROOT}/live-build/config/includes.chroot/usr/local/bin/neon-studio" \
    "${REPO_ROOT}/live-build/config/includes.chroot/usr/local/bin/neon-tools" \
    "${REPO_ROOT}/live-build/config/includes.chroot/usr/local/bin/neon-picom-start" \
    "${REPO_ROOT}/live-build/config/includes.chroot/usr/local/bin/neon-panel-status" \
    "${REPO_ROOT}/live-build/config/includes.chroot/usr/local/bin/daddu-eclipse-greeter" \
    "${REPO_ROOT}/live-build/config/includes.chroot/usr/local/bin/daddu-quickshare-toggle" \
    "${REPO_ROOT}/live-build/config/includes.chroot/usr/local/bin/daddu-apply-wallpaper" \
    "${REPO_ROOT}/live-build/config/includes.chroot/usr/share/calamares/helpers/calamares-bootloader-config" \
    "${REPO_ROOT}/live-build/config/includes.chroot/usr/share/calamares/helpers/calamares-sources-media" \
    "${REPO_ROOT}/live-build/config/includes.chroot/usr/share/calamares/helpers/calamares-sources-final" \
    "${REPO_ROOT}"/live-build/config/hooks/live/*.hook.chroot \
    "${REPO_ROOT}"/live-build/config/hooks/normal/*.hook.binary
do
    if [ ! -x "$exe" ]; then
        echo "  FAIL: missing +x on ${exe#${REPO_ROOT}/}" >&2
        exit 1
    fi
done
echo "  OK: All executables have +x"

echo "[4/5] Verifying wallpapers & XFWM4 theme files..."
for wp in eclipse.png cyber-neon.png stealth-macos.png matrix-phosphor.png; do
    p="${REPO_ROOT}/live-build/config/includes.chroot/usr/share/backgrounds/neon-os/${wp}"
    if [ ! -s "$p" ]; then
        echo "  FAIL: missing or empty wallpaper ${p}" >&2
        exit 1
    fi
done
THEMERC="${REPO_ROOT}/live-build/config/includes.chroot/usr/share/themes/NeonMac/xfwm4/themerc"
XPM_COUNT="$(find "${REPO_ROOT}/live-build/config/includes.chroot/usr/share/themes/NeonMac/xfwm4" -name '*.xpm' | wc -l | tr -d ' ')"
if [ ! -s "$THEMERC" ] || [ "$XPM_COUNT" -lt 20 ]; then
    echo "  FAIL: NeonMac XFWM4 theme incomplete (xpm count=${XPM_COUNT})" >&2
    exit 1
fi
echo "  OK: Wallpapers (4) and NeonMac XFWM4 theme (${XPM_COUNT} XPMs) present"

echo "[5/5] Running unit tests..."
(cd "$REPO_ROOT" && python3 -m unittest discover -s tests -v)

echo ""
echo "[Daddu OS] All validation checks PASSED!"
