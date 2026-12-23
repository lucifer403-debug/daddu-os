#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

ENGINE=""
for candidate in docker orb podman; do
    if command -v "$candidate" >/dev/null 2>&1; then
        ENGINE="$candidate"
        break
    fi
done

if [ -z "$ENGINE" ]; then
    cat >&2 <<'EOF'
Error: No container engine found (docker, orb, or podman).

Install OrbStack (recommended on Apple Silicon Macs):
  brew install --cask orbstack

Or Docker Desktop:
  brew install --cask docker

Tip: You can also build natively on your 2011 MacBook Pro (Ubuntu) with:
  sudo ./scripts/build-iso.sh
EOF
    exit 1
fi

if [ "$ENGINE" = "orb" ]; then
    # OrbStack provides docker CLI once running
    if command -v docker >/dev/null 2>&1; then
        ENGINE="docker"
    fi
fi

IMAGE_TAG="neon-os-builder:latest"

echo "[NeonOS] Building builder image (${IMAGE_TAG}) with ${ENGINE} for linux/amd64..."
"$ENGINE" build --platform linux/amd64 -t "$IMAGE_TAG" "$REPO_ROOT"

mkdir -p "${REPO_ROOT}/dist"

echo "[NeonOS] Launching privileged ISO build container..."
exec "$ENGINE" run --rm --privileged \
    --platform linux/amd64 \
    -v "${REPO_ROOT}:/build" \
    "$IMAGE_TAG"
