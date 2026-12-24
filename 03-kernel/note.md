# Raspberry Pi 4 -- U-Boot, Linux kernel, and serial console notes

## Hardware and boot layout

-   Board: Raspberry Pi 4 Model B (BCM2711), 64-bit.
-   Bootloader: U-Boot 2024.10 (`u-boot.bin`).
-   Kernel: Raspberry Pi Linux, 6.12.y series; the branch used was
    `rpi-6.12.y`.
-   Kernel configuration: `bcm2711_defconfig`.
-   Architecture: `arm64`.
-   Cross compiler prefix: `aarch64-linux-`.
-   SD card:
    -   `mmc 0:1`: FAT boot partition.
    -   `mmcblk0p2`: ext4 root filesystem.
-   Kernel image on FAT partition: `Image`.
-   Base device tree: `bcm2711-rpi-4-b.dtb`.
-   Overlay: `overlays/disable-bt.dtbo`.
-   Serial adapter is connected to GPIO14/TXD (physical pin 8),
    GPIO15/RXD (physical pin 10), and GND (physical pin 6). Use 3.3 V
    TTL, 115200 baud, 8 data bits, no parity, 1 stop bit, no flow
    control.

## Kernel source and build

Repository:

``` bash
git clone --depth=1 --branch rpi-6.12.y https://github.com/raspberrypi/linux.git
```

Build environment and commands:

``` bash
export ARCH=arm64
export CROSS_COMPILE=aarch64-linux-

make bcm2711_defconfig
make -j"$(nproc)" Image modules dtbs
```

Relevant build outputs:

``` text
arch/arm64/boot/Image
arch/arm64/boot/dts/broadcom/bcm2711-rpi-4-b.dtb
```

The kernel version observed at boot was `6.12.122-v8-guido-ramirez+`.

## What failed and why

### 1. `booti` reported `Bad Linux ARM64 Image magic!`

Cause: U-Boot was asked to boot the kernel before the `Image` file had
been loaded into RAM.

Fix: load the kernel with `fatload` into `${kernel_addr_r}` before
calling `booti`.

### 2. The serial console was not consistently named `ttyAMA0`

The raw DTB loaded by U-Boot had these aliases before applying the
overlay:

``` text
serial0 = /soc/serial@7e215040   (Mini UART)
serial1 = /soc/serial@7e201000   (PL011)
```

The PL011 at MMIO `0xfe201000` was therefore exposed by Linux as
`ttyAMA1` in the original boot configuration.

`config.txt` contained:

``` ini
enable_uart=1
kernel=u-boot.bin
arm_64bit=1
dtoverlay=disable-bt
```

However, U-Boot manually loaded `bcm2711-rpi-4-b.dtb` and passed it
directly to Linux. The Raspberry Pi firmware's `dtoverlay=disable-bt`
setting did not automatically modify that raw DTB in this U-Boot boot
flow.

The important fix was to load `disable-bt.dtbo` separately and apply it
to the DTB in U-Boot before booting Linux.

### 3. The overlay initially failed to load

This command failed:

``` bash
fatload mmc 0:1 ${overlay_addr_r} disable-bt.dtbo
```

because the overlay file was not in the root of the FAT partition. It is
in the `overlays/` directory, so use:

``` bash
fatload mmc 0:1 ${overlay_addr_r} overlays/disable-bt.dtbo
```

### 4. BusyBox started a shell without a usable controlling terminal

The boot reached the root filesystem and launched `/sbin/init`, but
printed:

``` text
/bin/sh: can't access tty; job control turned off
```

This indicated that the shell did not have a controlling terminal.
Earlier attempts to switch between `ttyAMA1`, `console`, and manually
create a `/dev/ttyAMA1` node were not the right way to solve the
underlying UART device-tree mapping. In particular, the manually guessed
device number for `/dev/ttyAMA1` produced `No such device or address`.

Do not repeat those speculative device-node changes. The confirmed
device-tree correction was to apply the overlay to the exact DTB U-Boot
passes to Linux.

## U-Boot commands

The overlay load address used was `0x04000000`:

``` bash
setenv overlay_addr_r 0x04000000
```

Load the base DTB and the overlay:

``` bash
fatload mmc 0:1 ${fdt_addr_r} bcm2711-rpi-4-b.dtb
fatload mmc 0:1 ${overlay_addr_r} overlays/disable-bt.dtbo
```

Prepare the DTB buffer and apply the overlay:

``` bash
fdt addr ${fdt_addr_r}
fdt resize 8192
fdt apply ${overlay_addr_r}
```

`fdt resize 8192` expands the in-memory DTB buffer by 8192 bytes (8
KiB), providing room for the overlay's modifications. It does not change
physical RAM or the kernel image.

Load the kernel:

``` bash
fatload mmc 0:1 ${kernel_addr_r} Image
```

Set the kernel command line and boot:

``` bash
setenv bootargs 'console=ttyAMA0,115200 earlycon=pl011,mmio32,0xfe201000 root=/dev/mmcblk0p2 rootfstype=ext4 rootwait rw'
booti ${kernel_addr_r} - ${fdt_addr_r}
```

The final command line selects the PL011 as the Linux serial console and
uses the second SD-card partition as the ext4 root filesystem.

### Important address / build checks

-   `0x04000000` is the overlay load address used in this setup. Keep it
    clear of the kernel and base DTB load regions.
-   `${kernel_addr_r}` and `${fdt_addr_r}` are U-Boot environment
    variables; inspect them with `printenv` if rebuilding or changing
    the boot layout.
-   `fdt apply` requires U-Boot to have device-tree overlay support
    enabled (`CONFIG_OF_LIBFDT_OVERLAY`).
-   The overlay file must exist at `overlays/disable-bt.dtbo` on FAT
    partition `mmc 0:1`.

## Successful result to look for

After applying the overlay, the kernel log showed:

``` text
uart-pl011 fe201000.serial: cts_event_workaround enabled
fe201000.serial: ttyAMA0 at MMIO 0xfe201000 (irq = 40, base_baud = 0) is a PL011 rev3
printk: legacy console [ttyAMA0] enabled
```

This confirms that the PL011 at `0xfe201000` is now named `ttyAMA0` and
is the kernel console. It remains the UART routed to GPIO14/TXD and
GPIO15/RXD.

The root filesystem also mounted successfully:

``` text
VFS: Mounted root (ext4 filesystem) on device 179:2.
devtmpfs: mounted
Run /sbin/init as init process
```

## Notes for future changes

1.  When U-Boot loads a raw DTB itself, do not assume `dtoverlay=` in
    `config.txt` has been applied to that DTB.
2.  Load the overlay from the FAT partition and apply it with U-Boot's
    `fdt` commands before `booti`.
3.  Keep the working PL011 console setting: `console=ttyAMA0,115200`.
4.  Do not change the UART aliases or BusyBox terminal setup again
    unless a new boot log demonstrates that the current configuration is
    broken.
5.  The `ttyAMA0` name is a Linux device name; the physical connection
    remains GPIO14/15.
