# esp32s3-qemu — the ESP32-S3 simulator

`ghcr.io/heypcb/esp32s3-qemu` runs ESP32-S3 (Xtensa LX7: the ESP32-S3 in a
WROOM-1/1U or MINI module, an ESP32-S3-DevKitC-1) firmware on the
`esp32s3-picsimlab` machine: [lcgamboa/qemu](https://github.com/lcgamboa/qemu)'s
copy of Espressif's `esp32s3` model, with HeyPCB's
[`esp32s3-picsimlab.patch`](esp32s3-picsimlab.patch). The fork has PICSimLab
machines for the ESP32 and the ESP32-C3 but none for the S3
([lcgamboa/qemu#9](https://github.com/lcgamboa/qemu/issues/9)); the patch adds
one. It is built as `libqemu-xtensa.so`; `heypcb-esp32s3-sidecar`
(`sidecar.c`) loads it, runs a flash image, and speaks esp32c3-qemu's line
protocol on stdin/stdout, line for line, so one client drives all three.

| | |
|---|---|
| Simulates | ESP32-S3, a 4/8/16 MB flash image (bootloader at 0x0), DIO, or QIO with 8 MB of octal PSRAM on request (a 2 MB image gets a Winbond `w25x16`, whose dummy counts the S3's SPI1 does not send: not supported) |
| Upstream | lcgamboa/qemu, branch `picsimlab-esp32`, commit [`bdd57eb5ca77b5e63cbf1b260b42bd030d1934e2`](https://github.com/lcgamboa/qemu/tree/bdd57eb5ca77b5e63cbf1b260b42bd030d1934e2), codeload tarball sha256 `863ed0145f08504611fa24b3d8cc8a6ef901f1c7c0d7fda6fd3b2a20543b29a6`, plus `esp32s3-picsimlab.patch` |
| Base | `ubuntu:24.04@sha256:224a1869083a311ef3f13648a154ba79832fbef6364d31493642ca03082da254` |
| Tags | `1.0.1` (and `1.0.0`, without the flash fixes); `bdd57eb5ca77` names the newest build from that commit and moves with each version, so pin a version or a digest |
| Platforms | linux/amd64, linux/arm64 |
| Files | `/opt/heypcb-esp32s3/`: `heypcb-esp32s3-sidecar`, `libqemu-xtensa.so`, `esp32s3_rev0_rom.bin`, `COPYING`, `LICENSE`, `SOURCE.txt`, `sidecar.c`, `esp32s3-picsimlab.patch` |
| User | `10001:10001` (`sim`) |

## Run it

    docker run --rm -i --network none -v "$PWD:/work" ghcr.io/heypcb/esp32s3-qemu:1.0.1 \
      /opt/heypcb-esp32s3/libqemu-xtensa.so /opt/heypcb-esp32s3 /work/flash.bin

Add a fourth argument, `octal-psram-8m`, for a module with 8 MB of octal
PSRAM (an `…R8` part: N8R8, N16R8); any other fourth argument is refused.
The flash file must be writable by uid 10001 (QEMU writes flash).

The protocol is [esp32c3-qemu's](../esp32c3-qemu/README.md#the-protocol).

## What the patch adds

- **The S3's own GPIO block** (`hw/gpio/esp32s3_gpio.c`). In the fork the S3
  used the ESP32's block with the S3's strap; that block keeps its pin,
  input-select and output-select registers at the ESP32's offsets (0x88,
  0x130, 0x530), which are other registers on the S3, and covers 34 pins.
  The S3's block here follows the S3's register map: GPIO0..48 as outputs and
  inputs (`GPIO_OUT`/`OUT1`, `ENABLE`/`ENABLE1`, `IN`/`IN1`), the pins'
  interrupt types and the CPU interrupt (`PCPU_INT`; a pin enabled for the
  NMI alone does not raise it), and the matrix's input and output selections
  kept as written. A pin's interrupt sees the level the firmware drives on
  it, as the pad's input path does; a level-type interrupt enabled while its
  pin already holds that level fires at once; the strap register is
  read-only. A reset (`esp_restart`, a panic, a watchdog) releases every pin
  the firmware drove: its direction goes back to input (a `D <pin> in`
  line), a level it drove high is reported gone (`G <pin> 0`), and its pad
  reads its starting level.
- **The `esp32s3-picsimlab` machine** (`hw/xtensa/esp32s3.c`): Espressif's
  `esp32s3` machine, unchanged, registered a second time with
  - every GPIO's level and direction reported through the fork's PICSimLab
    callbacks, and each input driven through `qemu_picsimlab_set_pin`;
  - the GPIO interrupt routed to the interrupt matrix;
  - I2C0 and I2C1 (`0x60013000`, `0x60027000`): the fork's ESP32-C3 I2C
    model (the S3's I2C controller is the C3's), each bus answered by
    PICSimLab's `picsimlab_i2c`, bus ids 0 and 1.
- **Two fixes backported from [espressif/qemu](https://github.com/espressif/qemu)'s
  release esp-develop-9.2.2-20261109** (the fork's copies predate them;
  both files are byte-identical to that tag's):
  - `hw/block/m25p80.c`: the GigaDevice flash (`gd25q64`, the model the
    machine gives an 8 MB image) takes the quad-mode commands and their
    continuous-read byte;
  - `hw/ssi/esp32s3_spi.c`: the SPI1 controller counts a DIO or QIO read's
    dummy cycles as the flash sees them, and starts with CS1 disabled.

  Without them an 8 MB image built for QIO flash (an `…N8R8` module's
  octal-PSRAM build) failed `Failed to set QIE bit` and then asserted in
  ESP-IDF's `init_flash` (`esp_flash_init_default_chip`), rebooting in a
  loop; with them it boots, as it does on Espressif's own release.
- `hw/xtensa/esp32_picsimlab.c` shares its pin map and input table with the
  S3 machine, and ignores an ADC value when the ESP32 machine is not the one
  running.
- **The system timer keeps its sub-tick remainder** (`hw/timer/esp_systimer.c`).
  Each read of the 16 MHz counter moved its base to "now" and so threw away
  up to one tick (62.5 ns); a firmware that reads the clock in a loop
  (`millis()` in Arduino's `loop()`) saw it run slow. The S3's fw-probe
  toggled its 250 ms LED every 253 ms of the machine's time (1.2 %); with
  the fix, every 249.99–250.00 ms, and `millis()` keeps the same offset from
  the machine's clock over 10 s. The remainder is kept in 1/16 ns, the unit
  in which a 62.5 ns tick is whole, so no rounding is left to pile up. The
  ESP32-C3's machine shares this file.

The other route, the same hooks added to [espressif/qemu](https://github.com/espressif/qemu)'s
own esp32s3 machine, would also need this fork's GPIO model, its PICSimLab
I2C device, its UART transmit callback and its library build carried over;
the fork already has all four, so the patch is the smaller change.

## What the machine models, and what it does not

- GPIO0..48 as outputs and inputs, each write and each direction change a `G`
  / `D` line. GPIO22..25 do not exist on the chip and are not mapped.
- UART0..2 as `U` lines. The ROM's boot text and Arduino's `Serial0` are on
  UART0. **USB Serial/JTAG is not connected**: a firmware whose `Serial` is
  USB CDC (`ARDUINO_USB_CDC_ON_BOOT=1`) prints nowhere; build with it off, as
  HeyPCB's build service does.
- I2C0 and I2C1, answered synchronously by the driver.
- **Not modelled:** the ADC (a `V` line is ignored), LEDC/PWM output on a pin,
  SPI2/SPI3, RMT, USB, Wi-Fi and Bluetooth (`-nic none`, and no radio model is
  reached). Like the C3's and the ESP32's machines, no pull-ups: write a
  button's idle level first.
- **The clock rate.** The machine runs the S3's two Xtensa cores in TCG on one
  host thread, so the sidecar counts time at `-icount shift=4`: 62.5 M
  instructions per simulated second, where the chip runs 240 MHz. Timers and
  `millis()` follow the virtual clock; code timed by counting instructions
  runs slow. Measured on an unloaded arm64 host (2026-12-09, fw-probe, the
  library built in place): 0.64 s of host CPU per simulated second at
  shift=4. Before the timer fix above it was 1.0 s at shift=4 and 3.3 s at
  shift=3, with the boot line no earlier at shift=3 (631 ms against 617 ms of
  machine time: Arduino's start-up waits on timers, not on instructions).

## The ROM image

The machine boots from `esp32s3_rev0_rom.bin`, loaded from the `-L`
directory. It is in the fork's `pc-bios/`, checked by sha256 in the
`Dockerfile`, and byte-identical to the one Espressif's QEMU releases ship
(esp-develop-9.2.2-20261109): Espressif's ESP32-S3 mask ROM code, which
Espressif distributes with its QEMU for loading into the emulated chip, with
no separate licence stated for it there.

## Fixed arguments, and no sockets

The sidecar's QEMU arguments are fixed in `sidecar.c` and never taken from a
caller:

    -M esp32s3-picsimlab -nographic -nodefaults -L <rom dir> -drive file=<flash>,if=mtd,format=raw
    -global driver=timer.esp32s3.timg,property=wdt_disable,value=true -icount shift=4,sleep=off -nic none
    [-m 8M -global driver=ssi_psram,property=is_octal,value=true]   (octal-psram-8m only)

Measured with these arguments and no network (2026-12-09, the library built
in place on arm64): `strace -f -e trace=%network` over a 3 s run of fw-probe
recorded no network system call; the same trace of a Python program that
opens a TCP socket recorded it (the control).

## Measured

`tools/build.sh esp32s3-qemu` on an arm64 Mac (OrbStack; amd64 under
Rosetta), 2026-12-09, fw-probe: both platforms passed all three smoke checks.

| platform | wall | LED gaps | pressed / released after the applied edge |
|---|---|---|---|
| linux/amd64 | 4.2 s | 249.7, then 250.0 ms | 19.7 / 20.5 ms |
| linux/arm64 | 2.0 s | 249.7, then 250.0 ms | 20.7 / 21.6 ms |

The one-platform path the workflow takes (`ONLY_PLATFORM=linux/amd64
tools/build.sh esp32s3-qemu --save <file>`) passed the same smoke test, and
its saved image loaded back as `linux/amd64`; `--push` with `ONLY_PLATFORM`
is refused (exit 2).

`tools/scan.sh` passed on both platforms (gitleaks 8.30.1, trufflehog
3.100.1; no extra deny list on that host). Also measured on the library:
an R8 module's octal PSRAM (`octal-psram-8m`) reads back 8,388,608 bytes and
a PSRAM sample PASS, and without the word the same image finds no PSRAM; a
BME280's chip id (0x60) read over I2C0; GPIO47 (a `GPIO_OUT1` pin) driven; a
falling-edge interrupt counted once per press; two runs of one image with no
input gave the same pin edges and serial lines at the same machine times; a
low-level interrupt attached while its pin was held low fired at once; and an
`esp_restart()` with GPIO4 driven high released it (`G 4 0`, `D 4 in`) before
the second boot.

## Licence and source

QEMU and lcgamboa's fork are GPL-2.0; `esp32s3-picsimlab.patch`, `sidecar.c`
and `build_lib.sh` are GPL-2.0-or-later. The image carries QEMU's `COPYING`
and `LICENSE`, the patch, the sidecar's source, and `SOURCE.txt`, which names
the exact QEMU source above.
