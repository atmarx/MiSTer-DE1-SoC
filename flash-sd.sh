#!/bin/bash
# Flash MiSTer DE1-SoC SD card
# Usage: sudo ./flash-sd.sh /dev/mmcblk0
#
# Partition layout:
#   p1: FAT32 (DE1SOC) — MiSTer binary, menu.rbf, cores, linux image
#   p2: 0xa2 — Altera SoC bootloader (U-Boot SPL)
#
# DIP switches (SW10): ON OFF ON OFF ON OFF (zig-zag for MSEL FPPx32)

set -euo pipefail

DEVICE="${1:-}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

if [ -z "$DEVICE" ]; then
    echo "Usage: sudo $0 /dev/mmcblk0"
    exit 1
fi

if [ "$(id -u)" -ne 0 ]; then
    echo "Error: must run as root"
    exit 1
fi

if [ ! -b "$DEVICE" ]; then
    echo "Error: $DEVICE is not a block device"
    exit 1
fi

# Derive partition names (mmcblk0p1 vs sda1)
if [[ "$DEVICE" == *mmcblk* ]] || [[ "$DEVICE" == *nvme* ]]; then
    P1="${DEVICE}p1"
    P2="${DEVICE}p2"
else
    P1="${DEVICE}1"
    P2="${DEVICE}2"
fi

echo "=== MiSTer DE1-SoC SD Card Flasher ==="
echo "Device: $DEVICE"
echo "FAT32:  $P1"
echo "Boot:   $P2"
echo ""
read -p "This will ERASE $DEVICE. Continue? [y/N] " confirm
if [ "$confirm" != "y" ] && [ "$confirm" != "Y" ]; then
    echo "Aborted."
    exit 0
fi

# Unmount any mounted partitions
echo "--- Unmounting partitions..."
for part in "${DEVICE}"*; do
    umount "$part" 2>/dev/null || true
done

# Wipe existing signatures
echo "--- Wiping filesystem signatures..."
wipefs -a "$DEVICE"

# Partition layout (2 partitions, "natural order" per MiSTer README):
#   p1: FAT32 — starts at sector 4096, uses remaining space
#   p2: type 0xa2 — Altera SoC bootloader, 1MB at sector 2048
# BootROM scans all partitions for type 0xa2, so slot number doesn't matter.
# FAT32 must be p1 so U-Boot finds it (hardcoded partition 1 for file reads).
echo "--- Creating partition table..."
sfdisk "$DEVICE" <<'EOF'
label: dos
unit: sectors

/dev/null1 : start=4096, type=0c
/dev/null2 : start=2048, size=2048, type=a2
EOF

# Write U-Boot to the a2 partition
echo "--- Writing U-Boot bootloader..."
dd if="$SCRIPT_DIR/linux/uboot.img" of="$P2" bs=512 conv=notrunc status=progress

# Format FAT32
echo "--- Formatting FAT32 partition..."
mkfs.vfat -F 32 -n DE1SOC "$P1"

# Mount and copy files
MOUNT_DIR=$(mktemp -d)
echo "--- Mounting $P1 at $MOUNT_DIR..."
mount "$P1" "$MOUNT_DIR"

echo "--- Copying files..."
# Keep MiSTer.ini first — empirically it fixed an INI-ignored bug.  It was
# blamed on an 8.3 collision between MiSTer and MiSTer.ini — wrong, their
# short names (MISTER / MISTER.INI) are distinct.  If order matters it's a
# userspace readdir-order effect.  See CURRENT-STATUS.md.
cp "$SCRIPT_DIR/boot/MiSTer.ini" "$MOUNT_DIR/"
cp "$SCRIPT_DIR/boot/menu.rbf"   "$MOUNT_DIR/"
cp "$SCRIPT_DIR/boot/MiSTer"     "$MOUNT_DIR/"
cp "$SCRIPT_DIR/cores/"*.rbf     "$MOUNT_DIR/"

mkdir -p "$MOUNT_DIR/linux" "$MOUNT_DIR/config"
cp "$SCRIPT_DIR/linux/linux.img"   "$MOUNT_DIR/linux/"
cp "$SCRIPT_DIR/linux/zImage_dtb"  "$MOUNT_DIR/linux/"

# Copy optional extras if present
[ -f "$SCRIPT_DIR/extras/Empty.d64" ] && cp "$SCRIPT_DIR/extras/Empty.d64" "$MOUNT_DIR/"

# Copy game ROMs if present
if [ -d "$SCRIPT_DIR/roms" ]; then
    echo "--- Copying game ROMs..."
    mkdir -p "$MOUNT_DIR/games"
    for system in "$SCRIPT_DIR/roms"/*/; do
        sysname=$(basename "$system")
        mkdir -p "$MOUNT_DIR/games/$sysname"
        cp "$system"* "$MOUNT_DIR/games/$sysname/" 2>/dev/null || true
    done
fi

# Copy ao486 core and support files if present
if [ -d "$SCRIPT_DIR/cores/ao486" ]; then
    echo "--- Copying ao486 (DOS PC) core..."
    cp "$SCRIPT_DIR/cores/ao486/"*.rbf "$MOUNT_DIR/" 2>/dev/null || true
    mkdir -p "$MOUNT_DIR/games/ao486"
    [ -d "$SCRIPT_DIR/cores/ao486/bios" ] && cp "$SCRIPT_DIR/cores/ao486/bios/"* "$MOUNT_DIR/games/ao486/"
    [ -f "$SCRIPT_DIR/cores/ao486/DOS.vhd" ] && cp "$SCRIPT_DIR/cores/ao486/DOS.vhd" "$MOUNT_DIR/games/ao486/"
    [ -f "$SCRIPT_DIR/cores/ao486/floppy/FLOPPY.img" ] && cp "$SCRIPT_DIR/cores/ao486/floppy/FLOPPY.img" "$MOUNT_DIR/games/ao486/"
    # Copy game files to shared folder for transfer into VHD from DOS
    if [ -d "$SCRIPT_DIR/cores/ao486/games" ]; then
        mkdir -p "$MOUNT_DIR/games/ao486/shared"
        cp -r "$SCRIPT_DIR/cores/ao486/games/"* "$MOUNT_DIR/games/ao486/shared/"
    fi
fi

# Inject SSH authorized_keys into linux.img if available
if [ -f "$SCRIPT_DIR/extras/authorized_keys" ]; then
    echo "--- Injecting SSH authorized_keys into linux.img..."
    LINUX_IMG="$MOUNT_DIR/linux/linux.img"
    IMG_MOUNT=$(mktemp -d)
    mount -o loop "$LINUX_IMG" "$IMG_MOUNT"
    mkdir -p "$IMG_MOUNT/root/.ssh"
    chmod 700 "$IMG_MOUNT/root/.ssh"
    cp "$SCRIPT_DIR/extras/authorized_keys" "$IMG_MOUNT/root/.ssh/authorized_keys"
    chmod 600 "$IMG_MOUNT/root/.ssh/authorized_keys"
    umount "$IMG_MOUNT"
    rmdir "$IMG_MOUNT"
    echo "    SSH keys installed (permissions fixed)"
else
    echo "--- Skipping SSH key injection (no extras/authorized_keys found)"
    echo "    To enable: cp ~/.ssh/id_ed25519.pub extras/authorized_keys"
fi

echo "--- Syncing..."
sync

echo ""
echo "=== Card contents ==="
ls -lh "$MOUNT_DIR/"
ls -lh "$MOUNT_DIR/linux/"
[ -d "$MOUNT_DIR/games" ] && echo "" && find "$MOUNT_DIR/games" -type f | wc -l && echo "game files copied"

echo ""
echo "--- Unmounting..."
umount "$MOUNT_DIR"
rmdir "$MOUNT_DIR"

echo ""
echo "=== Done! ==="
echo "Insert card into DE1-SoC, set SW10 to: ON OFF ON OFF ON OFF"
echo "Connect VGA monitor and power on."
