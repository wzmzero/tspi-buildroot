#!/bin/sh
set -eu

BOARD_DIR=$(dirname "$0")
install -D -m 0644 "$BOARD_DIR/extlinux.conf" "$1/boot/extlinux/extlinux.conf"

# AP6212 calibration data from LCKFB's SDK, under the names brcmfmac tries
# first for this board's compatible. Modules with a 43430 A0 die read the
# AP6212 file; A1 dies (AP6212A) read the other.
NVRAM_DIR="$1/lib/firmware/brcm"
install -D -m 0644 "$BOARD_DIR/wifi/nvram_ap6212.txt" \
	"$NVRAM_DIR/brcmfmac43430a0-sdio.lckfb,tspi-rk3566.txt"
install -D -m 0644 "$BOARD_DIR/wifi/nvram_ap6212a.txt" \
	"$NVRAM_DIR/brcmfmac43430-sdio.lckfb,tspi-rk3566.txt"

# The overlay is copied with go=rX; Wi-Fi credentials stay root-only.
chmod 0600 "$1/etc/wpa_supplicant.conf"

# SSH public keys allowed to log in as root (dropbear; root has no password,
# so key login is the only way in). Leave the file out for no SSH access.
if [ -f "$BOARD_DIR/authorized_keys" ]; then
	install -D -m 0600 "$BOARD_DIR/authorized_keys" "$1/root/.ssh/authorized_keys"
	chmod 0700 "$1/root/.ssh"
fi

# AP6212A Bluetooth patch RAM from LCKFB's SDK; hci_bcm asks for this name.
install -D -m 0644 "$BOARD_DIR/wifi/BCM43430A1.hcd" "$1/lib/firmware/brcm/BCM43430A1.hcd"
