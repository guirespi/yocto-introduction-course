# Raspberry Pi 4 -- U-Boot build and bring-up notes

These notes cover the U-Boot-only stage performed in December 2026. The
later Linux kernel and BusyBox work is separate.

## 1. Target and host

-   Board: Raspberry Pi 4 Model B (BCM2711), 64-bit.
-   Successfully built and booted U-Boot version: **2024.10**.
-   Host: Ubuntu on Lenovo LOQ.
-   U-Boot source directory:
    `~/Documents/iomico-introduction-embedded-linux/introduction-uboot/u-boot`
-   Cross-compiler prefix: `aarch64-linux-`.
-   Toolchain directory used:
    `../../toolchains/aarch64--glibc--stable-2026.08-1/bin/`
-   Compiler executable: `aarch64-linux-gcc`.

The exact Git branch/tag and commit hash were not preserved in the
conversation history. The U-Boot banner said 2024.10, but that alone
does not identify the exact Git ref.

## 2. Host dependencies and errors

Install the host-side build dependencies:

``` bash
sudo apt update
sudo apt install -y build-essential gcc g++ make bison flex \
    libssl-dev libgnutls28-dev uuid-dev device-tree-compiler bc \
    python3 python3-dev python3-setuptools python3-pyelftools
```

Issues encountered:

-   **Missing `bison` / `flex`:** U-Boot needs host parser-generation
    tools. Fixed by installing `bison` and `flex`.
-   **Missing OpenSSL headers/libraries:** Fixed with `libssl-dev` (and
    `libgnutls28-dev` was included in the dependency set).
-   **`uuid/uuid.h: No such file or directory`:** Fixed with
    `sudo apt install uuid-dev`.
-   **Cross compiler reported as not found:** Verify the `CROSS_COMPILE`
    prefix and the actual executable path. The prefix must end in a
    dash; it is not the full compiler filename.

From the U-Boot source directory:

``` bash
export CROSS_COMPILE="$PWD/../../toolchains/aarch64--glibc--stable-2026.08-1/bin/aarch64-linux-"
"${CROSS_COMPILE}gcc" --version
```

If the compiler check fails, inspect the path rather than reinstalling
the toolchain:

``` bash
ls -l ../../toolchains/aarch64--glibc--stable-2026.08-1/bin/aarch64-linux-gcc
```

## 3. Configure and build

The resulting build was U-Boot **2024.10**. The exact defconfig command
from the original session was not retained. The standard upstream
Raspberry Pi 4 configuration is `rpi_4_defconfig`; verify it exists in
the checkout:

``` bash
ls configs/rpi_4_defconfig
```

For a fresh build using that standard configuration:

``` bash
make O=build CROSS_COMPILE="$CROSS_COMPILE" rpi_4_defconfig
make O=build CROSS_COMPILE="$CROSS_COMPILE" -j"$(nproc)"
```

The output binary is:

``` text
build/u-boot.bin
```

Because `O=build` is used, generated build files are kept under
`build/`, separate from the source tree.

Record the exact source revision for future reproducibility:

``` bash
git describe --tags --always --dirty
git branch --show-current
git rev-parse HEAD
```

## 4. SD card for the U-Boot-only stage

**The initial U-Boot exercise used one FAT boot partition.** A second
Linux root-filesystem partition was not needed just to boot into U-Boot.
The second ext4 partition was introduced later for Linux.

The FAT partition contained these files at its root:

``` text
start4.elf
fixup4.dat
bcm2711-rpi-4-b.dtb
u-boot.bin
config.txt
```

The overlay file was placed at:

``` text
overlays/disable-bt.dtbo
```

Identify the SD card first; device names can change:

``` bash
lsblk -f
```

In the original setup the card was `/dev/sdb`, and the FAT partition was
`/dev/sdb1`.

``` bash
sudo mkdir -p /mnt/boot
sudo mount /dev/sdb1 /mnt/boot
```

Copy the firmware files, DTB and U-Boot binary from their actual source
locations. Example:

``` bash
sudo cp <firmware-source>/start4.elf /mnt/boot/
sudo cp <firmware-source>/fixup4.dat /mnt/boot/
sudo cp <firmware-source>/bcm2711-rpi-4-b.dtb /mnt/boot/
sudo cp build/u-boot.bin /mnt/boot/
sudo mkdir -p /mnt/boot/overlays
sudo cp <firmware-source>/overlays/disable-bt.dtbo /mnt/boot/overlays/
```

`config.txt` on the FAT partition contained:

``` ini
arm_64bit=1
enable_uart=1
kernel=u-boot.bin
```

Here, `kernel=u-boot.bin` makes the Raspberry Pi firmware load U-Boot
instead of a Linux kernel.

Flush and unmount before removing the card:

``` bash
sync
sudo umount /mnt/boot
```

The exact firmware source directory used for the copies was not
retained; replace `<firmware-source>` with the actual directory on the
host.

## 5. Serial console wiring

Use a 3.3 V TTL USB-to-UART adapter:

  Adapter   Raspberry Pi 4
  --------- -------------------------------
  RX        GPIO14 / TXD, physical pin 8
  TX        GPIO15 / RXD, physical pin 10
  GND       GND, physical pin 6

TX and RX are crossed. Do not connect the adapter's VCC pin.

Terminal settings:

``` text
115200 baud, 8 data bits, no parity, 1 stop bit, no flow control
```

Open the serial terminal before powering the Pi.

## 6. Successful U-Boot boot and observations

The board successfully reached the U-Boot prompt. The banner identified
**U-Boot 2024.10** and Raspberry Pi 4 Model B. U-Boot initialized the
board sufficiently to provide its interactive prompt.

Useful commands at the prompt:

``` bash
version
bdinfo
printenv
printenv bootcmd
mmc list
mmc dev 0
ls mmc 0:1
fatls mmc 0:1
```

The environment showed:

``` text
bootcmd=bootflow scan
```

This is U-Boot's bootflow scanning command. It is not proof that Linux
is installed or configured.

The boot log also reported that `uboot.env` could not be read. This was
**not fatal**: U-Boot still started using its default environment.

An SD voltage-selection error (`-110`) was observed during probing, but
it did not prevent reaching the U-Boot prompt in the successful run.

## 7. Lessons learned

1.  **One FAT partition is enough for the U-Boot-only exercise.** A
    separate ext4 rootfs partition is needed later when Linux needs a
    root filesystem.
2.  **`bootcmd=bootflow scan` is a default boot command.** Seeing it
    does not mean the board has booted Linux.
3.  **A missing `uboot.env` is not necessarily fatal.** U-Boot can use
    its compiled/default environment.
4.  **Install host development packages when headers are missing.** In
    particular, Ubuntu's `uuid-dev` package supplies `uuid/uuid.h`.
5.  **`CROSS_COMPILE` is a prefix ending in `-`.** Verify
    `${CROSS_COMPILE}gcc` before rebuilding.
6.  **`O=build` keeps build output separate.** The generated binary is
    `build/u-boot.bin`.
7.  **Reaching U-Boot is only the first boot stage.** It does not prove
    that the Linux kernel, device tree, root filesystem, or userspace is
    working.
8.  **Firmware `config.txt` and the DTB loaded by U-Boot are distinct
    parts of the boot flow.** If U-Boot manually loads a raw DTB and
    passes it to Linux, do not assume firmware overlays have been
    applied to that DTB. Apply required overlays in U-Boot. The working
    `fdt` sequence is documented in the separate Linux/BusyBox notes.

## 8. Details to recover from the actual checkout

The following were not reliably preserved, so they are intentionally not
guessed:

-   Exact U-Boot Git branch/tag and commit.
-   Exact defconfig command used in the original build.
-   Exact host source directory for Raspberry Pi firmware files.
-   Exact SD partition table during the U-Boot-only stage.

To capture the source revision and configuration now:

``` bash
git describe --tags --always --dirty
git branch --show-current
git rev-parse HEAD
grep -E '^(CONFIG_DEFAULT_DEVICE_TREE|CONFIG_TARGET_RPI_4|CONFIG_ARM64)=' build/.config
```

Keep those outputs with the project so the build can be reproduced
exactly.
