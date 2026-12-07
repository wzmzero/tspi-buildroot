#!/bin/sh
set -eu

BOARD_DIR=$(cd "$(dirname "$0")" && pwd)
RKBIN_DIR=$2
# Same DDR init blob as the U-Boot TPL (BR2_TARGET_UBOOT_CUSTOM_MAKEOPTS).
# v1.24 matches LCKFB's MiniLoaderAll.bin for newer DDR batches.
DDR_BIN="$BOARD_DIR/rk3566_ddr_1056MHz_v1.24.bin"
(cd "$BOARD_DIR" && sha256sum -c --quiet "$(basename "$DDR_BIN").sha256")

# This download Loader runs in RAM and provides RockUSB access to storage.
# rkbin's RK3566MINIALL.ini names its own DDR blob; substitute ours.
LOADER_CONFIG=$(mktemp "$BUILD_DIR/tspi-loader.XXXXXX.ini")
sed -e "s#^\(Path1\|FlashData\)=bin/rk35/rk3566_ddr_.*#\1=$DDR_BIN#" \
	-e "s#^PATH=.*#PATH=$1/rk3566-download-loader.bin#" \
	"$RKBIN_DIR/RKBOOT/RK3566MINIALL.ini" > "$LOADER_CONFIG"
test "$(grep -c "=$DDR_BIN" "$LOADER_CONFIG")" -eq 2
(cd "$RKBIN_DIR" && ./tools/boot_merger "$LOADER_CONFIG")
rm -f "$LOADER_CONFIG"

# Each medium has its own PARTUUID and extlinux root= argument, so Linux
# finds the root filesystem belonging to the selected boot configuration.
SD_ROOTFS="$1/rootfs-sdcard.ext4"
SD_BOOT_ACTUAL=$(mktemp "$BUILD_DIR/tspi-sdcard-boot.XXXXXX")
trap 'rm -f "$SD_BOOT_ACTUAL"' EXIT HUP INT TERM
cp --sparse=always "$1/rootfs.ext4" "$SD_ROOTFS"
"$HOST_DIR/sbin/debugfs" -w -R 'rm /boot/extlinux/extlinux.conf' "$SD_ROOTFS"
"$HOST_DIR/sbin/debugfs" -w \
	-R "write \"$BOARD_DIR/extlinux-sdcard.conf\" /boot/extlinux/extlinux.conf" "$SD_ROOTFS"
# debugfs can report command errors without a failing exit status.
"$HOST_DIR/sbin/debugfs" -R 'cat /boot/extlinux/extlinux.conf' \
	"$SD_ROOTFS" > "$SD_BOOT_ACTUAL"
cmp "$BOARD_DIR/extlinux-sdcard.conf" "$SD_BOOT_ACTUAL"
"$HOST_DIR/sbin/tune2fs" -U 7f6e3a20-3566-4c4b-9f01-000000000002 "$SD_ROOTFS"

support/scripts/genimage.sh -c "$BOARD_DIR/genimage.cfg"

(cd "$1" && sha256sum sdcard.img emmc.img u-boot-rockchip.bin rk3566-download-loader.bin > SHA256SUMS)
