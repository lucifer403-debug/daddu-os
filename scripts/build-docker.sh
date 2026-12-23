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

Install Colima + Docker:
  brew install colima docker
  colima start --vm-type vz --vz-rosetta --cpu 4 --memory 6 --disk 45

Or OrbStack:
  brew install --cask orbstack

Tip: You can also build natively on your 2011 MacBook Pro (Ubuntu) with:
  sudo ./scripts/build-iso.sh
EOF
    exit 1
fi

if [ "$ENGINE" = "orb" ] && command -v docker >/dev/null 2>&1; then
    ENGINE="docker"
fi

IMAGE_TAG="daddu-os-builder:latest"

echo "[Daddu OS] Ensuring builder image (${IMAGE_TAG}) exists for linux/amd64..."
if ! "$ENGINE" image inspect "$IMAGE_TAG" >/dev/null 2>&1; then
    "$ENGINE" build --platform linux/amd64 -t "$IMAGE_TAG" "$REPO_ROOT"
fi

mkdir -p "${REPO_ROOT}/dist"

echo "[Daddu OS] Launching privileged ISO build container (native ext4 at /var/tmp/daddu-build)..."
exec "$ENGINE" run --rm --privileged \
    --platform linux/amd64 \
    -e NEON_BUILD_DIR=/var/tmp/daddu-build \
    -v daddu-lb-cache:/var/tmp/daddu-build/cache \
    -v "${REPO_ROOT}:/build" \
    "$IMAGE_TAG"
