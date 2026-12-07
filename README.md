# tspi-buildroot

Buildroot `BR2_EXTERNAL` tree for LCKFB Taishan Pi RK3566.

```text
../
├── buildroot/
└── tspi-buildroot/
    ├── external.desc           name: TSPI
    ├── external.mk
    ├── Config.in
    ├── configs/
    │   └── tspi_rk3566_defconfig
    ├── board/
    │   └── tspi-rk3566/         kernel config, scripts, patches, board notes
    ├── package/                optional custom packages
    ├── br                      optional build helper
    ├── flash-serial            write emmc.img or sdcard.img over the debug UART
    └── flash-wifi              write them over SSH (Wi-Fi), much faster
```

Build from the Buildroot source directory:

```sh
cd buildroot
make BR2_EXTERNAL=../tspi-buildroot tspi_rk3566_defconfig
make
```

Buildroot remembers `BR2_EXTERNAL` in the output directory. Images are
written to `buildroot/output/images/`.

Configuration changes, from `buildroot/`:

```sh
make menuconfig
make savedefconfig
make linux-menuconfig
make linux-update-defconfig
make
```

`savedefconfig` saves to `tspi-buildroot/configs/tspi_rk3566_defconfig`.
Kernel config overrides live in `tspi-buildroot/board/tspi-rk3566/linux-rockchip.fragment`
(applied on top of Rockchip's `rockchip_linux_defconfig`).
Board file paths use `$(BR2_EXTERNAL_TSPI_PATH)`. Upstream Linux device-tree
and U-Boot configuration names remain unchanged.

For a separate output directory:

```sh
make O=output/tspi-rk3566 BR2_EXTERNAL=../tspi-buildroot tspi_rk3566_defconfig
make O=output/tspi-rk3566
```

The optional `./br tspi-rk3566` helper uses a separate output directory.
If `buildroot/output/taishanpi-rk3566/.config` already exists, it reuses that
original directory because generated build files embed absolute paths.
To continue that existing build directly, from `buildroot/`:

```sh
make O=output/taishanpi-rk3566 BR2_EXTERNAL=../tspi-buildroot olddefconfig
make O=output/taishanpi-rk3566
```

See `board/tspi-rk3566/readme.txt` for board details and image layout.

For Taishan Pi **1M RK3566**, every build produces `output/images/sdcard.img`
for direct raw writing to a TF/microSD card and `output/images/emmc.img`
for raw writing to the eMMC user area. Both contain U-Boot, GPT and a 512 MiB
ext4 root partition (total raw image size ~529 MiB). Their root PARTUUIDs and
boot configurations differ.
Check `SHA256SUMS` with `sha256sum -c SHA256SUMS` in the images directory.

These files are raw whole-device images, not vendor `update.img` packages.
See the board readme for TF-card writing and eMMC RockUSB instructions.

## Flashing eMMC or TF over the serial console

`./flash-serial` writes `buildroot/output/images/emmc.img` to the eMMC using
only the debug UART (CH340 at `/dev/ttyUSB0`, 1500000 baud). It gets to the
U-Boot prompt (rebooting Linux if needed), sends the gzipped image with
YMODEM (`loady`), checks its CRC32 in RAM, writes it with `mmc write`, reads
it back, checks the CRC32 again and resets. It takes about two minutes and needs
no USB download mode, Maskrom or RKDevTool.

```sh
./flash-serial                     # default image and /dev/ttyUSB0
./flash-serial -d /dev/ttyUSB1 path/to/emmc.img
./flash-serial --tf                # write sdcard.img to the inserted TF card
```

With a prepared TF card inserted, U-Boot (loaded from eMMC) scans the TF card
first (`boot_targets` lists mmc1 before mmc0) and boots its kernel and root
filesystem (`root=PARTUUID=...0002`); without a card it boots the eMMC system.

On WSL, attach the CH340 first from an administrator PowerShell
(`usbipd attach --wsl --hardware-id 1a86:7523 --auto-attach`) and close any
other program holding the serial port. The eMMC must already boot this
mainline U-Boot; for a blank board use the TF card or RockUSB route.

## Flashing over Wi-Fi (SSH)

Once the board runs this system and has joined a network, `./flash-wifi`
streams the gzipped image to `gunzip | dd` on the board over SSH, reads it
back and compares SHA-256. A 272 MB image takes about 20 s plus 15 s for the
read-back.

```sh
./flash-wifi -H 192.168.0.85                 # emmc.img to the eMMC
./flash-wifi -H 192.168.0.85 --tf --reboot   # sdcard.img to the TF card
```

The medium holding the running root filesystem is refused. With a TF card
inserted the board boots from it, so the eMMC can be rewritten; to rewrite
the TF card, boot the eMMC system (remove the card at power-on and reinsert
it, or `setenv boot_targets mmc0; boot` at the U-Boot prompt).

The board's `/etc/wpa_supplicant.conf` is copied into the new image so the
rewritten system rejoins the network (`--no-wifi-config` keeps the image's).
SSH logs in as root with the keys in `board/tspi-rk3566/authorized_keys`
(this build host's `~/.ssh/id_ed25519.pub`); the default serial/console `root`
password is `root` (see `BR2_TARGET_GENERIC_ROOT_PASSWD`). dropbear creates new
host keys on each freshly written system, so the script does not check host keys;
for interactive use:

```sh
ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null root@192.168.0.85
```

## ADB over the Type-C cable

The Type-C port works as a USB ADB device once Linux is up (on either the
eMMC or the TF system). From Windows, with an `adb.exe` (for example
RKDevTool's `bin\adb.exe`):

```sh
adb devices
adb shell
adb push file /data/
```

## eMMC data partition

The eMMC system mounts the remaining eMMC space (about 13.2 GiB) on `/data`.
It is created on the first eMMC boot and survives rewriting `emmc.img` with
`flash-serial` or `flash-wifi`; keep your own files there rather than in the
512 MiB root filesystem, which every update replaces.

> **Note (`flash-serial` size limit):** Because `BR2_TARGET_ROOTFS_EXT2_SIZE` is
> currently `512M` (making `emmc.img` ~529 MiB), `flash-serial`'s default
> `MAX_IMAGE` (512 MiB between `IMAGE_ADDR=0x20000000` and `VERIFY_ADDR=0x40000000`)
> must be raised or the rootfs shrunk before flashing via UART; `flash-wifi` and
> RockUSB (`rkdeveloptool`) have no such limit.

---

## Buildroot 系统设计与裁剪参考（基于 Buildroot 2026.08）

### 1. 架构设计思路

- **`BR2_EXTERNAL` 上游解耦**：上游 `../buildroot` 源码树保持纯净，所有泰山派定制（配置、补丁、DTS、固件、覆盖层脚本、自定义闭源包）均收口在 `tspi-buildroot` 内，通过 `$(BR2_EXTERNAL_TSPI_PATH)` 引用。
- **主线引导 + 原厂 6.1 内核 + 主线无线栈**：
  - 引导层采用主线 **U-Boot 2026.01** + GPT + `extlinux`，搭配板级 `rk3566_ddr_1056MHz_v1.24.bin` 与 `rk3568_bl31_v1.44.elf`（提供 SCMI 时钟与 DMC），摆脱原厂专有 `update.img` 格式；
  - 内核选用 `rockchip-linux/kernel` `develop-6.1`（6.1.172），获得完整的 **RKNPU、Mali-G52 Bifrost GPU 与 MPP/RGA 硬件加速**；
  - 无线栈弃用原厂 `bcmdhd`/`rfkill`，通过 RK809 32 kHz 时钟补丁切回主线 `brcmfmac` + `hci_bcm` 驱动。
- **高效构建与单文件拉取**：使用 **Bootlin 预编译外部 glibc 工具链**跳过交叉编译器构建；开启 `BR2_DOWNLOAD_FORCE_CHECK_HASHES=y`；自定义包 `package/rknpu2` 与 `package/tspi-libmali` 通过 `EXTRA_DOWNLOADS` 按单文件拉取闭源库与头文件，避免克隆数 GB 仓库。
- **双介质打包与数据持久化**：`post-image.sh` 复用同一 `rootfs.ext4` 克隆修改 `extlinux-sdcard.conf` 与 UUID，同时产出 `emmc.img`（`PARTUUID=...0001`）、`sdcard.img`（`PARTUUID=...0002`）与 Maskrom 用的 `rk3566-download-loader.bin`；`rootfs-overlay/etc/init.d/S35data` 在 eMMC `1 GiB` 偏移后自动管理 `/data` 分区，重刷系统不丢用户数据。
- **终端与交互定制**：`rootfs-overlay/etc/profile.d/prompt.sh` 统一将交互式提示符设为 `root@tspi:~# `（不改动上游 `/etc/profile`，并保留末尾 `# ` 以兼容 `flash-serial`）。

### 2. 已添加组件与实测体积（`output/target` 约 280 MiB）

| 类别 | 核心组件（见 `configs/tspi_rk3566_defconfig`） | 主要体积大户 |
| :--- | :--- | :--- |
| **AI / 图形硬件加速** | `tspi-libmali`（Mali-G52 GBM/EGL/GLES 3.2 虚拟包）、`rknpu2`（`librknnrt.so`、`rknn_server`、`rknn_benchmark`、`mobilenet_v1.rknn`）、`glmark2`、`kmscube`、`libdrm` | `libmali` 54M、`glmark2` 9.4M、`librknnrt` 7.4M、`rknn` 模型 4.3M |
| **内核与无线固件** | Linux 6.1.172 `Image` + 模块、`linux-firmware`（仅 `BCM43XXX`）、`wireless-regdb`、AP6212 NVRAM 与 `BCM43430A1.hcd` | `Image` 38M、模块 8.0M、`brcm+cypress` 7.7M |
| **工控与外设开发库** | `python3`（3.14）、`python-periphery`、`python-gpiod`、`c-periphery`、`pymodbus`、`pyserial`、`mbpoll`、`mosquitto`（MQTT）、`can-utils`、`libcurl` | `python3` 约 23.6M |
| **网络与远程维护** | `wpa_supplicant`、`iw`、`iproute2`、`ethtool`、`bluez5`、`dropbear`（SSH）、`chrony`（NTP）、`android-tools`（`adbd`） | 轻量组合 |
| **总线与系统诊断** | `i2c-tools`、`spi-tools`、`libgpiod2`、`libv4l`、`alsa-utils`、`usbutils`、`evtest`、`mmc-utils`、`minicom`/`picocom`、`vim`/`nano`/`less`/`tmux`/`htop`/`nmap`/`tcpdump`/`iperf3`/`mtr`/`iftop`/`socat`/`rsync`/`strace`/`stress-ng`/`lsof`/`memtester`/`e2fsprogs`/`util-linux` | `vim` 18M、`file/misc` 11M、`nmap` 10M |

### 3. 已裁剪组件与量产瘦身空间

- **系统基础层裁剪**：裁掉 `systemd`（改用 BusyBox `sysvinit` + `eudev`）；裁掉 X11 / Wayland / Mesa / Qt / GTK 桌面栈（GPU 直走 GBM + DRM/KMS）；用轻量 `Dropbear` 替代 `OpenSSH`；关闭冗余 `rootfs.tar` 输出。
- **内核与固件裁剪**：`linux-rockchip.fragment` 关闭 `CONFIG_FIQ_DEBUGGER`、原厂 `CONFIG_WL_ROCKCHIP`/`CONFIG_AP6XXX` 与 `CONFIG_MALI_MIDGARD`；`linux-firmware` 仅勾选 `BCM43XXX`，避免打包数百 MB 无关固件。
- **设备树外设裁剪**：按需禁用无扩展板时易误触发的 `rk-headset`、`xpt2046` 触摸屏及原厂无线节点；CSI 摄像头默认关闭；U-Boot 侧禁用 `sdmmc1` 消除启动误报错。
- **未内置重型组件**：无板端编译链（`gcc`/`make`）、Docker、`FFmpeg`/`GStreamer`/`OpenCV`、`avahi`/NetworkManager。
- **量产进一步瘦身参考**：若需压回 `256 MiB` 根分区，移除 `vim`（18M）、`python3`（24M）、`nmap`（10M）、`glmark2`（9.4M）、`file`（11M）等调试大户即可立刻减少 **70+ MiB**。

---

## SCADA 边缘系统驱动层配置评估

面向工业 SCADA 采集网关 / 边缘监控节点，按“已就绪 / 需补齐 / 按需选配”评估本工程当前驱动层：

| 驱动 / 硬件能力 | 当前状态 | 评估与配置建议 |
| :--- | :--- | :--- |
| **板载串口 & 常用 USB 串口** | ⚠️ 部分就绪 | 内核已开 `8250_DW`（`ttyS3` 已开放）、`USB_ACM`、`CP210X`、`FTDI_SIO`、`PL2303`、`OPTION`（4G 模组）；**但 `CONFIG_USB_SERIAL_CH341` 未开启**。国内现场大量 USB 转 RS485/RS232 采用 CH340/CH341，强烈建议在 `linux-rockchip.fragment` 补充 `CONFIG_USB_SERIAL_CH341=y`。 |
| **RS485 半双工方向控制** | ⚠️ 视硬件定 | 若在 40-pin `uart3` 外接无自动流向控制的 RS485 芯片（如 MAX485/SP3485），需在 DTS `&uart3` 配置 `rts-gpios`、`linux,rs485-enabled-at-boot-time`；若用带硬件自动换向的 RS485 模块或 USB-RS485，则无需额外 DTS 配置。 |
| **SocketCAN 总线** | ❌ 驱动未开 | 用户态已装 `can-utils`，内核已开 `CONFIG_CAN`/`CAN_RAW`，但 **`CONFIG_CAN_ROCKCHIP`、`CAN_GS_USB`、`CAN_SLCAN`、`CAN_MCP251X`/`MCP251XFD` 均未开启**，且 DTS 中 `&can0~2` 均为 `disabled`。接 CAN 需同时补开对应内核驱动并在 DTS 启用引脚（注意与 40-pin 复用冲突）。 |
| **有线以太网 / 4G 上行** | ⚠️ 仅部分 | 泰山派 1M 无板载 RJ45；当前内核仅开了 `CONFIG_USB_RTL8152=y`（Realtek USB 网卡），未开 `AX88179`、`CDC_ETHER`、`RNDIS_HOST`、`QMI_WWAN`、`WIZNET(W5500)`。SCADA 现场强烈建议优先有线/4G 冗余，按选型补开 USB 网卡或 SPI 网卡驱动，并配合静态 IP 与断网自愈脚本。 |
| **GPIO / I2C / SPI / ADC / PWM** | ✅ 已就绪 | `libgpiod2`（5 组 160 路 GPIO）、`i2c-2/3`（`I2C_CHARDEV`）、`/dev/spidev3.0`、8 路 SARADC（IIO）、PWM8/9/14 均已打通；如需高频 DI 边沿计数/脉冲采样，建议在驱动层使用 `gpio-keys` 或 `libgpiod2` 中断事件（`gpiomon`），避免用户态轮询丢脉冲。 |
| **硬件看门狗（Watchdog）** | ⚠️ 缺喂狗守护 | 内核已编入 `CONFIG_DW_WATCHDOG=y`，但根文件系统尚未启用自动喂狗服务。SCADA 无人值守场景必须确认 DTS 启用 `&wdt` 并配置 BusyBox `watchdog`（或由采集主进程直接喂 `/dev/watchdog`）实现死机自复位。 |
| **RTC 掉电走时 & 时间同步** | ⚠️ 缺后备电池 | 系统已配 `chrony` 做 NTP 对时，板载 RK809 RTC（`/dev/rtc0`）可用，但泰山派 1M 无纽扣电池座，断电重启在无网时时间会归零（影响 SCADA 时序日志与告警时间戳）。离线场景建议在 `i2c2/3` 外接带电池 RTC（如 DS3231/PCF8563），并开启 `CONFIG_RTC_DRV_DS1307=y` 或 `CONFIG_RTC_DRV_PCF8563=y`。 |
| **调度实时性与系统可靠性** | ✅ 采集够用 | 当前内核为 `CONFIG_PREEMPT_VOLUNTARY=y`，满足 10 ms~1 s 级 Modbus/MQTT/OPC-UA 采集；若涉及 <1 ms 硬实时闭环控制需升级 `CONFIG_PREEMPT` 或 `PREEMPT_RT`。另建议将 SCADA 历史库/日志落在 `/data`，根分区可进一步考虑只读化或 `overlayfs` 防现场异常掉电损毁系统。 |


