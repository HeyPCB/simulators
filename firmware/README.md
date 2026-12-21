# fw-probe — the starter firmware the smoke tests boot

`fw-probe/src/main.cpp` (MIT) is a blink + button + UART program, one source
for every chip here:

- the UART prints `boot <mcu>` once at 115200 baud;
- the LED toggles every 250 ms (`millis()`), and each toggle prints
  `led=<0|1> btn=<0|1> t=<ms>`;
- the button (to ground, `INPUT_PULLUP`, debounced 20 ms) prints `pressed` /
  `released`.

| image | file | board | LED | button | UART |
|---|---|---|---|---|---|
| esp32c3-qemu | `esp32c3-fw-probe.flash.bin.gz` | `esp32-c3-devkitm-1`, 4 MB DIO | GPIO8 | GPIO9 | UART0 (TX GPIO21) |
| esp32-qemu | `esp32-fw-probe.flash.bin.gz` | `esp32dev`, 4 MB DIO | GPIO2 | GPIO0 | UART0 (TX GPIO1) |
| esp32s3-qemu | `esp32s3-fw-probe.flash.bin.gz` | `esp32-s3-devkitc-1`, 8 MB DIO, USB CDC off on boot | GPIO2 | GPIO0 | UART0 (TX GPIO43) |
| esp32s3-qemu (second smoke, with `octal-psram-8m`) | `esp32s3-n8r8-fw-probe.flash.bin.gz` | `esp32-s3-devkitc-1` built as an N8R8 module: 8 MB QIO flash, octal PSRAM (`qio_opi`), USB CDC off on boot | GPIO2 | GPIO0 | UART0 (TX GPIO43) |
| esp8266-emu | `esp8266-fw-probe.flash.bin.gz` | `d1_mini` (ESP-12), 4 MB DIO | GPIO2 | GPIO0 | UART0 (TX GPIO1) |
| nrf54l15-bsim | `nrf54l15-fw-probe/` (Zephyr source: the image builds it) | `nrf54l15bsim/nrf54l15/cpuapp` | P2.09 (73) | P1.13 (45) | UARTE20 (TX P1.04) |

`nrf54l15-fw-probe/` (MIT) is the same program as a Zephyr app,
`src/main.c`. It has no prebuilt image: nrf54l15-bsim builds it from source,
because the nRF54L15's simulated board compiles an app for the host (see
nrf54l15-bsim's README). Its loop sleeps 1 ms a pass, since on that board the
clock moves only while the CPU waits. Its
`boards/nrf54l15bsim_nrf54l15_cpuapp.overlay` gives led0 and sw0 the DK's
LED0 and BUTTON0 pins, and its `.conf` keeps printk on UARTE20.

Each `.flash.bin.gz` is the full flash image the simulator boots (bootloader,
partition table, `boot_app0.bin`, the app, 0xFF between, padded to 4 MB, or
the S3 DevKitC-1's 8 MB), as `esptool merge-bin --pad-to-size` lays it out,
gzipped with `-9 -n` — for the ESP32s.
The ESP8266's is Arduino-ESP8266's own `firmware.bin` (eboot, then the app, from
0x0), which the emulator boots as it is; the flash size comes from its header.
`SHA256SUMS` holds the sha256 of each unzipped image.

## Rebuild

    firmware/build.sh

builds them all in a container (`firmware/Dockerfile`: Ubuntu 24.04 by digest,
PlatformIO 6.1.18, `platformio/espressif32@8.0.0` with its Arduino core pinned
at 4.30312.261024 (Arduino-ESP32 3.3.12); `platformio/espressif8266@4.2.1`,
Arduino-ESP8266 3.1.2), at neutral paths, and rewrites the `.gz` files and
`SHA256SUMS`. The package versions PlatformIO resolved are in `PACKAGES.txt`.

**A rebuild on another day gives other bytes.** Each ESP32 image's app
descriptor carries the compile date and time (and a hash over the image), so
the same source and packages rebuilt on 2026-12-09 differed from the
2026-11-02 images in 74 bytes (the C3's). The ESP32-S3's image was added on
2026-12-09 from that build; the other three were left as they were published.
The S3's N8R8 image was added the same day from a second build, which also
built the others; only the new image was kept.
The Arduino core is pinned because espressif32 8.0.0 asks for `~4.30312.0`,
which had come to resolve 4.30312.261116 by then.

## Licences of what the prebuilt images contain

The images are compiled from `fw-probe` (MIT) and link
[Arduino-ESP32](https://github.com/espressif/arduino-esp32) (LGPL-2.1-or-later)
and the [ESP-IDF](https://github.com/espressif/esp-idf) libraries it ships
(Apache-2.0, plus the licences of their bundled third-party components, such
as newlib's). The ESP8266's links
[Arduino-ESP8266](https://github.com/esp8266/Arduino) (LGPL-2.1-or-later) and the
ESP8266 NONOS SDK libraries it ships (Espressif's, under their own licence
terms in that repository). Their sources are public at the versions in `PACKAGES.txt`;
the build above reproduces the images from them.
