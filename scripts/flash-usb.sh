#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
source "${REPO_ROOT}/config.env"

ISO_PATH="${1:-${REPO_ROOT}/dist/${ISO_FILENAME}}"

if [ ! -f "$ISO_PATH" ]; then
    echo "Error: ISO file not found at '$ISO_PATH'" >&2
    echo "Usage: $0 /path/to/neon-os.iso" >&2
    exit 1
fi

OS="$(uname -s)"
echo "=== NeonOS USB Flash Helper ==="
echo "ISO:  $ISO_PATH ($(du -h "$ISO_PATH" | cut -f1))"
echo ""

if [ "$OS" = "Darwin" ]; then
    echo "Available external disks:"
    diskutil list external
    echo ""
    read -r -p "Enter target disk identifier (e.g. disk4, NEVER disk0): " DISK_ID
    case "$DISK_ID" in
        disk0|disk1|"" )
            echo "Refusing to write to '$DISK_ID'." >&2
            exit 1
            ;;
    esac
    DEV="/dev/${DISK_ID}"
    RDEV="/dev/r${DISK_ID}"
    if ! diskutil info "$DEV" | grep -qi "External"; then
        echo "Safety block: $DEV does not report as External." >&2
        exit 1
    fi
    echo ""
    echo "WARNING: ALL DATA ON $DEV WILL BE ERASED!"
    read -r -p "Type EXACTLY 'YES $DISK_ID' to continue: " CONFIRM
    if [ "$CONFIRM" != "YES ${DISK_ID}" ]; then
        echo "Aborted."
        exit 1
    fi
    diskutil unmountDisk "$DEV"
    sudo dd if="$ISO_PATH" of="$RDEV" bs=4m status=progress
    sync
    diskutil eject "$DEV"
    echo "Done! Hold Option (Alt) on your 2011 MacBook Pro at startup and pick EFI Boot."

elif [ "$OS" = "Linux" ]; then
    echo "Available removable block devices:"
    lsblk -d -o NAME,SIZE,RM,MODEL,TRAN
    echo ""
    read -r -p "Enter target device name (e.g. sdb, NEVER sda/nvme0n1): " DEV_NAME
    if [ -z "$DEV_NAME" ]; then
        echo "Aborted." >&2
        exit 1
    fi
    DEV="/dev/${DEV_NAME}"
    if [ ! -b "$DEV" ]; then
        echo "Error: $DEV is not a block device." >&2
        exit 1
    fi
    RM_FLAG="$(lsblk -no RM "$DEV" | head -n1 | tr -d '[:space:]')"
    if [ "$RM_FLAG" != "1" ]; then
        echo "Safety block: $DEV is not flagged as removable (RM=$RM_FLAG)." >&2
        exit 1
    fi
    echo ""
    echo "WARNING: ALL DATA ON $DEV WILL BE ERASED!"
    read -r -p "Type EXACTLY 'YES $DEV_NAME' to continue: " CONFIRM
    if [ "$CONFIRM" != "YES ${DEV_NAME}" ]; then
        echo "Aborted."
        exit 1
    fi
    sudo umount "${DEV}"* 2>/dev/null || true
    sudo dd if="$ISO_PATH" of="$DEV" bs=4M status=progress conv=fsync
    sync
    echo "Done! Reboot, hold Option (Alt) on your 2011 MacBook Pro, and pick EFI Boot."
else
    echo "Unsupported OS: $OS" >&2
    exit 1
fi
