LCKFB Taishan Pi 1M RK3566
=================================

This configuration builds a Buildroot system for the classic Taishan Pi / 1M
hardware with Rockchip's vendor kernel, so the NPU, Mali GPU and media blocks
work. It is not a configuration for the 1F carrier board.

Components
----------
* ARM64 Cortex-A55; Bootlin external glibc toolchain.
* Linux 6.1.172 from rockchip-linux/kernel develop-6.1 (commit 77168c8d),
  rockchip_linux_defconfig plus linux-rockchip.fragment.
* Device tree dts/rockchip/rk3566-lckfb-tspi.dts: LCKFB's core, HDMI and CSI
  dtsi from their 5.10 SDK, unchanged, with a top layer for the 8250 console,
  brcmfmac Wi-Fi and hci_bcm Bluetooth.
* U-Boot 2026.01 (mainline), lckfb-tspi-rk3566_defconfig.
* BL31 rk3568_bl31_v1.44.elf from rkbin: the vendor device tree clocks the
  CPU, GPU and NPU through its SCMI service and needs its DMC support.
* Rockchip DDR initialization rk3566_ddr_1056MHz_v1.24.bin, kept in this
  board directory (rkbin commit 91e09c67; identical to the blob inside
  LCKFB's updated MiniLoaderAll.bin for newer DDR batches).
* BusyBox init, serial login, ext4 root filesystem.

The first board-local U-Boot patch backports dtc's Python API compatibility fix for
SWIG 4.5. Without it, this Buildroot revision's host tools cannot import
U-Boot 2026.01's bundled pylibfdt during binman image packaging.

A second patch disables sdmmc1 (the SDIO Wi-Fi module) in the U-Boot-only
dtsi. Otherwise U-Boot probes it as a memory card and prints
"Card did not respond to voltage select! : -110" on every boot, which looks
like a TF card failure. Linux uses its own device tree and keeps Wi-Fi.

U-Boot patch 0003 starts vdd_npu (RK809 DCDC4) at 0.9 V. It powers up at
0.5 V; the vendor kernel attaches the NPU IOMMU to its power domain before
the PMIC driver probes and panics ("failed to get ack on domain 'npu'").

Kernel patch 0001 adds the "rkXXX-clkout" cell names of drivers/mfd/rk808.c
to clk-rk808's id_table. Without it the RK809 32 kHz output is never
registered and Wi-Fi (sdio-pwrseq) and Bluetooth stay in deferred probe.

Verified on the board: NPU (rknn_benchmark mobilenet_v1 about 9 ms),
Mali-G52 OpenGL ES 3.2 through libmali (tspi-libmali package), CPU DVFS
408 MHz-1.8 GHz, DMC devfreq, Wi-Fi, Bluetooth (BLE scan), both sound cards,
ADB, LEDs, keys, SARADC, I2C/SPI/UART device nodes. The Bluetooth driver logs
"failed to write update baudrate" once: hci_serdev tries the vendor command
before the patch RAM is loaded and the ROM ignores it; hci_bcm repeats it
after the patch and that succeeds. Not yet validated: HDMI output with a
monitor, camera (none enabled in LCKFB's dtsi), MPP video codecs. Verify the DDR binary and device tree against the actual PCB/DDR
revision before flashing.

Wi-Fi
-----
The AP6212 module (Broadcom BCM43430, SDIO vendor 0x02d0 device 0xa9a6) uses
the mainline brcmfmac and cfg80211 modules, linux-firmware's brcmfmac43430
images and wireless-regdb. wifi/nvram_ap6212*.txt are the module calibration
files from LCKFB's SDK (github.com/CmST0us/tspi-linux-sdk, firmware/),
converted to LF line endings; post-build.sh installs them under the names
brcmfmac looks up for compatible "lckfb,tspi-rk3566".

rootfs-overlay/etc/network/interfaces brings wlan0 up at boot: it loads
brcmfmac, starts wpa_supplicant with /etc/wpa_supplicant.conf and runs udhcpc
in the background. Add a network on the board with:
  wpa_passphrase "SSID" "password" >> /etc/wpa_supplicant.conf
  ifdown wlan0; ifup wlan0
or interactively with wpa_cli (add_network, set_network, enable_network,
save_config).

rootfs-overlay/etc/modprobe.d/brcmfmac.conf sets feature_disable=0x82000.
With the firmware-offloaded handshake (FWSUP) this BCM43430 firmware never
sends the "port authorized" event, so wpa_supplicant times out and
deauthenticates every 10 s. With offload disabled wpa_supplicant performs
the WPA2 handshake itself and reaches wpa_state=COMPLETED.

SSH: dropbear, root login with the public keys in authorized_keys (installed
by post-build.sh when the file exists). ../../flash-wifi uses it to rewrite
the eMMC or TF card over the network.

ADB
---
The Type-C port (usbdrd_dwc3) is in "otg" mode with the vendor USB2 PHY
detecting the role; connected to a PC it is a USB device. init.d/S60adbd builds a configfs gadget with a FunctionFS
function, starts adbd (android-tools 4.2.2) and binds the UDC. It reports
2207:0006, Rockchip's ADB ID, which the DriverAssitant driver covers. adbd
has no authentication: anyone with the cable gets a root shell. Verified:
adb push of 272 MB at 9.3 MB/s with a matching SHA-256 from Windows.

eMMC data partition
-------------------
init.d/S35data runs only when the root filesystem is on the eMMC. If
partition 2 is missing it moves the backup GPT to the end of the eMMC, adds
partition 2 from the fixed 1 GiB offset to the end (PARTUUID
7f6e3a20-3566-4c4b-9f01-000000000003, name "data"), formats it ext4 only if
it holds no ext4 filesystem, checks it and mounts it on /data. emmc.img ends
below 1 GiB, so rewriting it replaces the GPT but not the data; the next
eMMC boot re-adds the entry and keeps the existing filesystem. The first
boot after a blank eMMC formats about 13 GiB and takes longer.

Build (from the Buildroot source directory)
-------------------------------------------
  cd buildroot
  make BR2_EXTERNAL=../tspi-buildroot tspi_rk3566_defconfig
  make

Configuration changes:
  make menuconfig
  make savedefconfig
  make linux-menuconfig
  make linux-update-defconfig
  make

For a separate output directory or an existing build, see ../../README.md.

Outputs in output/images
------------------------
  sdcard.img                     Raw TF/microSD whole-device image
  emmc.img                       Raw eMMC user-area disk image
  u-boot-rockchip.bin             Combined Rockchip boot image
  Image                          ARM64 Linux kernel
  rockchip/rk3566-lckfb-tspi.dtb   Linux device tree
  rootfs.ext4                    Root filesystem, including /boot files
  bl31.elf                       Trusted firmware
  rk3566-download-loader.bin     RockUSB download Loader for Maskrom mode
  rootfs-sdcard.ext4              TF root filesystem with its own boot config
  SHA256SUMS                     Checksums of both images and boot/USB loaders

Disk layout (TF card or eMMC user area)
-----------------------------------------------------------
  LBA 0 / 1: MBR / primary GPT, 512-byte logical sectors
  Byte 32768 (LBA 64): u-boot-rockchip.bin, outside GPT partitions
  Byte 16777216 (LBA 32768): 256 MiB ext4 root partition

The root partition contains /boot/Image, /boot/rockchip/*.dtb and
/boot/extlinux/extlinux.conf. U-Boot loads these through extlinux.
The root PARTUUID is fixed for each medium and matches its extlinux config:
  eMMC: 7f6e3a20-3566-4c4b-9f01-000000000001 (extlinux.conf)
  TF:   7f6e3a20-3566-4c4b-9f01-000000000002 (extlinux-sdcard.conf)

The TF filesystem is cloned from rootfs.ext4, with its boot configuration
and filesystem UUID updated. These IDs distinguish the two root filesystems
when both media are attached; they do not change BootROM/U-Boot boot priority.

The image includes primary and backup GPTs. The backup is at the end of this
compact image. After installation onto a larger TF card or eMMC, disk utilities may offer
to relocate the backup GPT to the actual device end. The rootfs does not
automatically grow to fill the storage device.

Serial console
--------------
Use the board's debug UART with a suitable 3.3 V USB-UART adapter, 1500000 baud,
8N1, no hardware flow control. Login as root, with no password in this learning
configuration. The Linux console is ttyS2. Check board pin labels before wiring.

Flashing outline (not performed by the build)
-------------------------------------------
Back up any required existing data. Raw writes replace the partition table
and the corresponding eMMC contents. Confirm the board revision, the selected
eMMC device and a compatible USB download Loader before writing.

TF card: use a raw-image writer such as balenaEtcher, selecting sdcard.img
and the whole TF card. On Linux, after identifying and unmounting the card:
  sudo dd if=output/images/sdcard.img of=/dev/sdX bs=4M conv=fsync status=progress
Here /dev/sdX is a placeholder for the whole card, not a partition. Do not
add seek=64: this image already includes the bootloader at byte 32768.

The official SDDiskTool workflow processes the vendor's packaged update.img;
these raw disk images use a different format. Never assume the extensions
alone make the two formats interchangeable.

For eMMC, on Linux use rkdeveloptool; on Windows use RKDevTool with a
raw-image workflow.
Connect the board's USB OTG port and enter Loader or Maskrom mode according
to the LCKFB board instructions. In Maskrom mode a compatible download Loader
must first be sent to RAM. That USB Loader is distinct from u-boot-rockchip.bin.
post-image.sh packs it with rkbin's RK3566MINIALL.ini and boot_merger (an x86-64
Linux host tool), substituting the board's DDR v1.24 blob. USB plug v1.17 and
vendor SPL v1.14 come from the pinned rkbin revision; it remains subject to
validation on the actual board.

Example Linux sequence, after confirming the destination is eMMC:
  sudo rkdeveloptool ld
  sudo rkdeveloptool db output/images/rk3566-download-loader.bin
  sudo rkdeveloptool wl 0 output/images/emmc.img
  sudo rkdeveloptool rd

The db step applies to Maskrom mode. Do not treat the command sequence as a
substitute for checking the attached device and the Loader's storage target.
emmc.img must not be supplied to RKDevTool's update.img firmware-upgrade tab.

Once the eMMC boots this U-Boot, ../../flash-serial rewrites it over the debug
UART alone (loady + unzip + mmc write, CRC32-checked before and after writing).
With --tf it writes sdcard.img to the TF card (U-Boot mmc 1) the same way.
While eMMC holds a bootloader, BootROM and SPL still come from eMMC; U-Boot then
prefers the TF card (boot_targets "mmc1 mmc0 ...") for kernel and rootfs.
Mainline U-Boot's `rockusb` command answers rkdeveloptool's `wl`, but not
RKDevTool, which needs the unimplemented READ_FLASH_INFO request.
Do not reuse the vendor partition addresses for this custom disk layout.

References
----------
https://wiki.lckfb.com/zh-hans/tspi-rk3566/
https://opensource.rock-chips.com/wiki_Rkdeveloptool
https://docs.u-boot.org/en/latest/board/rockchip/rockchip.html

Verified configuration sources (checked 2026-10-06)
-------------------------------------------------
* Official 1M flashing guide documents eMMC and TF boot, including 1+0
  (TF) and 2+16 (eMMC) examples:
  https://wiki.lckfb.com/zh-hans/tspi-rk3566/img-download/img-download.html
* Official vendor SDK selects BoardConfig-rk3566-tspi-v10.mk. That vendor
  SDK/update.img workflow differs from this mainline Buildroot configuration:
  https://wiki.lckfb.com/zh-hans/tspi-rk3566/sdk-compilation/linux-compilation.html
* Upstream Linux 6.18.7 rk3566-lckfb-tspi.dts enables sdmmc0 (TF, mmc0),
  sdhci (eMMC, mmc1), and sdmmc1 (SDIO, mmc2). Mainline U-Boot 2026.01
  selects lckfb-tspi-rk3566_defconfig. Vendor MMC numbering may differ.
* Official newer-DDR notice requires an updated MiniLoaderAll.bin for
  affected batches. That file carries DDR v1.24 (build 22cad52210), the
  same blob used here for U-Boot TPL and the USB Loader. It must still be
  checked against the actual RAM chips/batch; image generation is not
  board boot validation:
  https://wiki.lckfb.com/zh-hans/tspi-rk3566/question/miniLoader.html
