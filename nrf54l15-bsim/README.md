# nrf54l15-bsim

The nRF54L15's application core (the Arm Cortex-M33; the chip in
[HeyPCB's Aura ring](https://heypcb.ai/ring)) for HeyPCB's Code tab, on
Zephyr's simulated board `nrf54l15bsim/nrf54l15/cpuapp` with Nordic's own
models of the chip's peripherals,
[nrf_hw_models](https://github.com/zephyrproject-rtos/nrf_hw_models). It is
how Zephyr and Nordic test their nRF54L15 code without the chip.

| | |
|---|---|
| Upstream | Zephyr [`v4.4.2`](https://github.com/zephyrproject-rtos/zephyr/tree/v4.4.2), the release HeyPCB's engine builds Zephyr apps with, and the modules its `west.yml` pins: nrf_hw_models [`158b9710d6e1`](https://github.com/zephyrproject-rtos/nrf_hw_models/tree/158b9710d6e10c57b2c623f8f4178f0bbc85c23f), hal_nordic, CMSIS_6, and BabbleSim's base and 2.4 GHz components. Each is GitHub's archive at that revision, checked by sha256: [`sources.txt`](sources.txt) |
| Built | BabbleSim's libraries (`make everything`); Zephyr's tree without its tests, samples, docs and other vendors' boards; a venv with the Python Zephyr's build runs, CMake and Ninja ([`requirements.txt`](requirements.txt)), without pip |
| Files | `/opt/heypcb-nrf54l15/`: `heypcb-nrf54l15-sim` (the program the image runs), `zephyr/`, `modules/`, `bsim/`, `venv/`, `sources.txt`, `SOURCE.txt` |
| User | `10001:10001`; no network needed or used |
| Platforms | `linux/amd64` only (below) |
| Licence | Apache-2.0 (Zephyr, nrf_hw_models, BabbleSim, CMSIS_6), BSD-3-Clause (nrfx, in hal_nordic), MIT (`heypcb-nrf54l15-sim`, the Dockerfile) |

## Running it

Zephyr compiles the app's own source for this host and links it with the
peripheral models; nothing interprets the chip's Arm code. So the image takes
a Zephyr app's source folder, builds it, and runs it:

    docker run --rm --network none --read-only --tmpfs /tmp:rw,exec,size=768m \
      -v "$PWD/app:/work/app:ro" -v "$PWD/inputs.txt:/work/inputs.txt:ro" \
      ghcr.io/heypcb/nrf54l15-bsim:1.0.0 --app /work/app --max-seconds 3 --script /work/inputs.txt

- An app written for the nRF54L15 DK builds as it is: when it has
  `boards/nrf54l15dk_nrf54l15_cpuapp.overlay` or `.conf` and no
  `nrf54l15bsim_nrf54l15_cpuapp` ones, the DK's are added. The simulated
  board takes the DK's pin control, its UARTE20 console at 115200 baud and
  GPIO ports P0, P1 and P2.
- `--max-seconds` counts simulated seconds; `--wall-timeout` (300) bounds the
  build and the run in host seconds. The board runs beside BabbleSim's
  2.4 GHz phy, which ends the run at `--max-seconds` (`-sim_length`). Between
  syncs the board runs ahead of the phy, so it stops late (in a 3 s run, its
  last edge came at 3.75 s); `heypcb-nrf54l15-sim` drops what came after
  `--max-seconds`.
- Inputs come from a timed script, one a line: `<ms> in <pin> <0|1|-1>`.
  `<pin>` is `<port>.<pin>` (`1.13`) or Nordic's absolute number,
  `port * 32 + pin` (`45`). The models have no pull resistors, so a pin the
  script names starts released at HIGH, the level a pull-up gives a button
  wired to ground, and `-1` releases it again. A pin the script never names
  reads 0.
- stdout is one JSON object a line:
  - `build`: the build finished, and how long it took;
  - `edges`: `[t_us, pin, level, mode]` for every pin change, `pin` as
    `port * 32 + pin`, `mode` `i` for a level the script applied and `o` for
    one the chip drove;
  - `uart`: `u` (20 for UARTE20), `vt_us`, `d` as hex, one serial line each;
    `vt_us` is the simulated time the line's first byte finished;
  - `console`: what Zephyr's host console printed (`vt_us`, `s`). The board
    sends printk there, not to the UART, unless the app turns
    `CONFIG_POSIX_ARCH_CONSOLE` off, as the smoke probe does;
  - `halt`: why the run did not finish, with the build's or the run's last lines;
  - `stat`: host times, the only line that varies from run to run.
- Exit 0 when the run reached `--max-seconds`; 2 for bad arguments, 3 when
  the build failed, 4 when the run stopped early.

`tools/emu_smoke.py --app` is its smoke test. It builds and runs
`firmware/nrf54l15-fw-probe` as uid 10001, with no network, a read-only root
and no capabilities, presses P1.13 from 1.0 to 1.5 s, and checks:
- `boot nrf54l15` and the `led=` lines on UARTE20;
- P2.09's edges, 250 ms apart;
- `pressed` and `released` 0–60 ms after the applied edges;
- the same edges and lines in a second run.

The [top README](../README.md#nrf54l15-bsim-100-2026-12-21) has the
measured run and `tools/scan.sh`'s result. [`scan-known.txt`](scan-known.txt)
lists what the scan finds in the image's upstream files (Zephyr, CMake,
a Python package), each read and none a secret.

## What it is, and is not

- **Time**: the app's code runs in no simulated time; the clock moves only
  while the CPU waits (`k_sleep`, `k_msleep`, `k_busy_wait`, a semaphore, an
  interrupt). Zephyr's kernel timing runs on the GRTC model at 1 MHz, so
  sleeps, timers and `k_uptime_get()` keep their times exactly, and a run is
  deterministic: the same app and script give the same edges and serial lines
  at the same microseconds. The CPU's own speed is not modelled: code that
  would take milliseconds on the chip takes none here, and a loop that never
  waits stops the clock for good, so the run halts at `--wall-timeout`.
- **Modelled** (nrf_hw_models' own table for the 54L15): GPIO and GPIOTE
  (inputs, outputs, edges and their interrupts), GRTC, TIMER, UARTE, DPPI,
  EGU, the radio, TEMP, RRAMC, the AES engines, the random number generator.
  The radio has no peer: the phy runs with this one board on it, so a BLE
  advertiser advertises into nothing.
- **Not modelled**: I2C (TWIM), SPI (SPIM), the ADC (SAADC), PWM, QDEC, the
  watchdog, I2S, PDM, the comparators. The simulated board deletes their
  devicetree nodes, so an app that uses one fails to build, with Zephyr's own
  error naming the node (`halt`, exit 3). So this image cannot simulate a
  sensor on I2C or SPI.
- **Not here**: the FLPR (RISC-V) core, Segger RTT, and MCUboot or any other
  bootloader. The app runs alone, from its `main()`.

## Why amd64 only

Zephyr links the nRF simulated boards with BabbleSim's 32-bit x86 libraries
(`-m32`, `libUtilv1.32.a` and the rest), so the board builds and runs only
on an x86-64 host. An arm64 host runs the amd64 image under emulation (Rosetta or
QEMU user mode).
