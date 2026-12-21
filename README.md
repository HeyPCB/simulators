# HeyPCB simulators

HeyPCB's open simulator images: the microcontroller simulators
[HeyPCB](https://heypcb.ai)'s Code tab runs a board's firmware on, each
built from pinned upstream source, smoke-tested with a starter firmware, and
published as a public package. One folder per image.

| Image | Simulates | Upstream (pinned) | Licence | Tags | Platforms |
|---|---|---|---|---|---|
| [`ghcr.io/heypcb/esp32c3-qemu`](https://github.com/orgs/HeyPCB/packages/container/package/esp32c3-qemu) | ESP32-C3 (RISC-V): GPIO in/out, UART, I2C | [lcgamboa/qemu `64aed503e34a`](https://github.com/lcgamboa/qemu/tree/64aed503e34a7f52f648374d7d5706ca6d71b606) (`esp32c3-picsimlab`) | GPL-2.0 (QEMU), GPL-2.0-or-later (sidecar) | `1.0.0`, `64aed503e34a` | amd64, arm64 |
| [`ghcr.io/heypcb/esp32-qemu`](https://github.com/orgs/HeyPCB/packages/container/package/esp32-qemu) | ESP32 classic (Xtensa LX6): GPIO in/out, UART, I2C | [lcgamboa/qemu `64aed503e34a`](https://github.com/lcgamboa/qemu/tree/64aed503e34a7f52f648374d7d5706ca6d71b606) (`esp32-picsimlab`) | GPL-2.0 (QEMU), GPL-2.0-or-later (sidecar) | `1.0.0`, `64aed503e34a` | amd64, arm64 |
| [`ghcr.io/heypcb/esp32s3-qemu`](https://github.com/orgs/HeyPCB/packages/container/package/esp32s3-qemu) | ESP32-S3 (Xtensa LX7): GPIO0–48 in/out, UART, I2C; 8 MB octal PSRAM on request | [lcgamboa/qemu `bdd57eb5ca77`](https://github.com/lcgamboa/qemu/tree/bdd57eb5ca77b5e63cbf1b260b42bd030d1934e2) (`esp32s3`, + `esp32s3-picsimlab.patch`: the `esp32s3-picsimlab` machine) | GPL-2.0 (QEMU), GPL-2.0-or-later (patch, sidecar) | `1.0.1`, `bdd57eb5ca77` | amd64, arm64 |
| [`ghcr.io/heypcb/esp8266-emu`](https://github.com/orgs/HeyPCB/packages/container/package/esp8266-emu) | ESP8266 / ESP8285 (Xtensa LX106): GPIO0–16 in/out, UART | [digitake/esp8266-emulator `c4c840d59b60`](https://github.com/digitake/esp8266-emulator/tree/c4c840d59b6081c01cab56c6079fc089243c294d) (`esp8266emu`, + `uart-times.patch`) | MIT | `1.0.0`, `c4c840d59b60` | amd64, arm64 |
| [`ghcr.io/heypcb/nrf54l15-bsim`](https://github.com/orgs/HeyPCB/packages/container/package/nrf54l15-bsim) | nRF54L15 application core (Arm Cortex-M33): GPIO P0–P2 in/out, UARTE, GRTC, timers; builds and runs a Zephyr app's source | [zephyrproject-rtos/nrf_hw_models `158b9710d6e1`](https://github.com/zephyrproject-rtos/nrf_hw_models/tree/158b9710d6e10c57b2c623f8f4178f0bbc85c23f) with Zephyr [`v4.4.2`](https://github.com/zephyrproject-rtos/zephyr/tree/v4.4.2)'s `nrf54l15bsim` board and BabbleSim (`sources.txt`) | Apache-2.0 (Zephyr, the models, BabbleSim), BSD-3-Clause (nrfx), MIT (`heypcb-nrf54l15-sim`) | `1.0.0`, `158b9710d6e1` | amd64 |

Tags are never only `latest`: each image is tagged with its version and with
the upstream commit it was built from, and should be pulled by digest.

## Layout

    <image>/Dockerfile     the image: upstream source pinned by commit and sha256, base pinned by digest
    <image>/build_lib.sh   how the upstream library is built (GPL-2.0-or-later)
    <image>/sidecar.c      the program the image runs (GPL-2.0-or-later)
    <image>/*.patch        HeyPCB's changes to the upstream source, applied by the Dockerfile
    <image>/image.env      version, tags, platforms, and how the smoke test drives it
    <image>/sources.txt    every upstream archive an image builds from, by revision and sha256 (nrf54l15-bsim)
    <image>/heypcb-*-sim   the program an image runs when it builds the firmware itself (nrf54l15-bsim)
    <image>/scan-known.txt what tools/scan.sh finds in an image's upstream sources, each read (nrf54l15-bsim)
    <image>/README.md      what it simulates, its protocol, its licence and source
    firmware/              fw-probe, the starter firmware the smoke tests boot, and its build;
                           nrf54l15-fw-probe, the same program as a Zephyr app
    tools/build.sh         build every platform, smoke-test each, push (or one platform: ONLY_PLATFORM, --save)
    tools/publish.sh       push platforms built and tested apart, then the version's index
    tools/sidecar_smoke.py the smoke test (Python standard library + docker)
    tools/emu_smoke.py     the same smoke test for an image that runs its emulator directly (esp8266-emu),
                           or builds the firmware from source and runs it (nrf54l15-bsim, --app)
    tools/scan.sh          the security checks run before anything is published

## Rebuild

You need Docker with the containerd image store (for multi-platform images)
and, on an x86-64 host, arm64 emulation (nrf54l15-bsim is amd64 only: an
arm64 host builds and runs it under amd64 emulation instead):

    docker run --privileged --rm tonistiigi/binfmt:qemu-v10.2.3@sha256:400a4873b838d1b89194d982c45e5fb3cda4593fbfd7e08a02e76b03b21166f0 --install arm64

Then, from a checkout of this repository:

    REVISION=$(git rev-parse HEAD) tools/build.sh esp32-qemu            # build + smoke-test amd64 and arm64
    REVISION=$(git rev-parse HEAD) tools/build.sh esp32-qemu --push     # ...and push both tags
    firmware/build.sh                                                   # rebuild the smoke-test firmware
    (. esp32-qemu/image.env && tools/scan.sh ghcr.io/heypcb/esp32-qemu:1.0.0 "$PLATFORMS" \
       "${SCAN_ALLOW_TOOLS:-}" "${SCAN_KNOWN:-}")                       # the security checks, before a push

The build downloads the pinned upstream source and checks its sha256; the
images run with no network. `.github/workflows/build.yml` runs the same
script on GitHub's runners, by hand only (`workflow_dispatch`), never on a
push: each platform on a runner of its own architecture (`ONLY_PLATFORM`),
smoke-tested and handed on as an artifact; only when every platform passed
does `tools/publish.sh` push them (as `<version>-<arch>`) and join them under
the version and upstream tags. A platform the image's `image.env` does not
list (arm64, for nrf54l15-bsim) has nothing to build: its job says so and
passes.

## The smoke test

`tools/build.sh` boots `firmware/<chip>-fw-probe.flash.bin.gz` in every
platform of the image it just built, as the image's non-root user, with no
network, a read-only root filesystem and every capability dropped, and checks
what the machine saw, not what the firmware claims:

1. the UART prints `boot <chip>` and at least four `led=` lines;
2. the LED pin, as the machine's GPIO model drove it, toggles every 250 ms of
   the machine's own clock (±10 %);
3. a button press applied at 1.0 s and released at 1.5 s prints exactly one
   `pressed` and one `released`, each 0–60 ms after the edge.

An image that runs its emulator directly (`SMOKE_KIND=emu` in its `image.env`) is driven by a
timed input script instead of the sidecar protocol (`tools/emu_smoke.py`), and must also give
the same edges and serial lines in a second run.

An image is pushed only after every platform passes.

## Licences

- This repository's own build glue (Dockerfiles, `tools/`, `firmware/`,
  documentation) is MIT: [LICENSE](LICENSE).
- Each image's `sidecar.c` and `build_lib.sh` are GPL-2.0-or-later: the
  sidecar loads QEMU, and the build script follows the QEMU fork's own. So is
  `esp32s3-qemu/esp32s3-picsimlab.patch`, HeyPCB's change to the fork's QEMU
  source, which the image builds and carries.
- QEMU and lcgamboa's fork are GPL-2.0. **Source offer**: every image names
  its exact upstream source (repository, commit and tarball sha256) in its
  README, in its labels (`ai.heypcb.upstream.source`,
  `ai.heypcb.upstream.revision`, `ai.heypcb.upstream.license`) and in the
  `SOURCE.txt` it carries beside QEMU's `COPYING` and `LICENSE` and the
  sidecar's source; that source plus the image's folder here is the complete
  corresponding source, and [Rebuild](#rebuild) builds the image from it.
- The ESP32 and ESP32-C3 ROM images are Espressif's, as the QEMU fork ships
  them (each image's README).
- The prebuilt smoke-test firmware links Arduino-ESP32 (LGPL-2.1-or-later)
  and ESP-IDF (Apache-2.0): [firmware/README.md](firmware/README.md).
- nrf54l15-bsim carries Zephyr, Nordic's nrf_hw_models, BabbleSim and
  CMSIS_6 (Apache-2.0) and hal_nordic (nrfx: BSD-3-Clause), each archive with
  its own licence files, and `heypcb-nrf54l15-sim` (MIT); its
  `SOURCE.txt` names every archive by revision and sha256
  ([nrf54l15-bsim/README.md](nrf54l15-bsim/README.md)).

Every image carries `org.opencontainers.image.source`
(`https://github.com/HeyPCB/simulators`), `.description`, `.licenses`,
`.version` and `.revision` (the commit of this repository it was built from).

## Security

What is checked before anything here is published (`tools/scan.sh` for each
image and platform; gitleaks and trufflehog over this repository and its
full history):

- **No secrets** in the repository, its history or any image layer:
  gitleaks (`git` and `dir` modes) and trufflehog over the repository; for
  each image, `docker history --no-trunc`, its environment and labels, a
  scan of its whole filesystem for secret-bearing files (`.env`, keys,
  `.ssh`, git and Docker credentials, `.netrc`, `.npmrc`, `.pypirc`), and
  gitleaks, trufflehog and a deny-pattern scan (tokens, private keys,
  home directories, tailnet names, hosted-database and hosting URLs, plus a
  maintainer-held list of internal names that is never written here) over
  every file the image's own layers add.
- **Only the simulators**: the upstream simulator, its build glue, the
  sidecar, and the public starter firmware the smoke tests boot. No other
  HeyPCB code is here, and the repository started fresh, with none of
  another repository's history.
- **A small, non-root image**: Ubuntu 24.04 pinned by digest, only the
  run-time libraries, no compiler, build tool, git, curl, Python or package
  cache in the final stage, `USER 10001:10001`; the smoke test runs it with
  no network, a read-only root filesystem and every capability dropped.
  The one exception is nrf54l15-bsim, which compiles the app it simulates
  (Zephyr's simulated nRF boards are the app itself, built for the host), so
  it carries Ubuntu's `gcc-multilib`, `g++-multilib`, `make` and `python3`,
  and CMake and Ninja in its venv. It still has no git, curl, wget or package
  cache, runs as `10001:10001` with no network, and builds in `/tmp`.
  `tools/scan.sh` allows exactly the tools its `image.env` names
  (`SCAN_ALLOW_TOOLS`) and fails any other. Its upstream files (Zephyr, CMake,
  a Python package) hold things the scan flags that are not secrets: example
  paths in comments, the standard JWT header, key-slot names gitleaks reads as
  keys. [`nrf54l15-bsim/scan-known.txt`](nrf54l15-bsim/scan-known.txt)
  (`SCAN_KNOWN`) lists each by file, after a read; a finding in any other file
  still fails.

### The last run (2026-11-02, before each image was pushed)

| Check | esp32c3-qemu 1.0.0 | esp32-qemu 1.0.0 | esp8266-emu 1.0.0 |
|---|---|---|---|
| runs as | `10001:10001` (amd64, arm64) | `10001:10001` (amd64, arm64) | `10001:10001` (amd64, arm64) |
| `docker history --no-trunc`, env, labels: deny patterns | none (both platforms) | none (both platforms) | none (both platforms) |
| secret-bearing files anywhere in the filesystem | none | none | none |
| compiler, build tool, git, curl, wget, Python, pip | none | none | none |
| apt lists, cached packages | none | none | none |
| gitleaks over `/opt/heypcb-*` | no leaks | no leaks | no leaks |
| trufflehog over `/opt/heypcb-*` | 0 findings | 0 findings | 0 findings |
| deny patterns over every file in `/opt/heypcb-*` | none | none | none |
| socket calls the binary imports (`nm -D`) | (QEMU's, reached only by options the sidecar never passes) | (as esp32c3-qemu) | none (built without the network backend; the Dockerfile fails otherwise) |

`tools/scan.sh` was also run on a test image planted with a `.env` file,
an AWS-style key, a tailnet host name and `USER 0`: it failed it on the
user, the history, the file, gitleaks and the deny patterns (trufflehog alone
did not flag the made-up key: the other layers are why there are five).

The repository: gitleaks (`dir` over the files; `git` over every commit) no
leaks; trufflehog over the files and the full history 0 findings; the deny
patterns, internal names included, over every commit's patch matched
nothing but the account's display name in the commit authors. The smoke-test
firmware was rebuilt in a container for this repository because the images
built earlier on a workstation carried its home directory in their strings.

### nrf54l15-bsim 1.0.0 (2026-12-21)

`tools/scan.sh ghcr.io/heypcb/nrf54l15-bsim:1.0.0 linux/amd64 "$SCAN_ALLOW_TOOLS" "$SCAN_KNOWN"`,
on the image `tools/build.sh nrf54l15-bsim` built:

| Check | linux/amd64 |
|---|---|
| runs as | `10001:10001` |
| `docker history --no-trunc`, env, labels: deny patterns | none |
| secret-bearing files anywhere in the filesystem | none beyond the 1 listed (`Kconfig.env`, a Kconfig menu) |
| compiler, build tool, git, curl, wget, Python, pip | `gcc`, `g++`, `make`, `python3` (allowed); no other |
| apt lists, cached packages | none |
| gitleaks over `/opt/heypcb-*` | no leaks beyond the 4 listed |
| trufflehog over `/opt/heypcb-*` | 0 findings |
| deny patterns over every file in `/opt/heypcb-*` | none beyond the 10 listed files |

The published image (index `sha256:0ba12652…`, built by the publish run
below on GitHub) passed the same scan with the same counts.

After the list and the scanner check went into `tools/scan.sh` that day,
esp8266-emu 1.0.0 (arm64) still passed every check, and a test image planted
with a `.env` file, an AWS-style key pair and a home directory failed on the
history, the file, gitleaks, trufflehog and the deny patterns. A missing
gitleaks or trufflehog now stops the scan with exit 2; before, the scan
reported no findings.

The smoke test, from `tools/build.sh nrf54l15-bsim` (the second row is the
build job of the [publish run](https://github.com/HeyPCB/simulators/actions/runs/50887789832),
on GitHub's x86-64 `ubuntu-24.04` runner):

| image | platform | serial | LED gaps (simulated time) | press → `pressed`, release → `released` | wall, build included |
|---|---|---|---|---|---|
| nrf54l15-bsim 1.0.0 | amd64, emulated on an arm64 Mac | `boot nrf54l15` at 3.693 ms, 11 `led=` lines on UARTE20 | 249.120–250.310 ms (the probe polls every 1 ms) | 20.223 ms, 20.463 ms | 46.8 s, 41.4 s (run twice: the same 16 edges and 15 lines) |
| nrf54l15-bsim 1.0.0 | amd64 | `boot nrf54l15` at 3.693 ms, 11 `led=` lines on UARTE20 | 249.120–250.310 ms | 20.223 ms, 20.463 ms | 22.8 s, 20.3 s (the same 16 edges and 15 lines) |

### The smoke test, measured (2026-11-02)

| image | platform | serial | LED gaps (machine time) | press → `pressed`, release → `released` | wall |
|---|---|---|---|---|---|
| esp32c3-qemu 1.0.0 | amd64 | `boot esp32c3`, 11 `led=` lines | 254.6–256.0 ms | 20.4 ms, 19.7 ms | 3.7 s |
| esp32c3-qemu 1.0.0 | arm64 (emulated) | `boot esp32c3`, 11 `led=` lines | 254.6–256.0 ms | 19.7 ms, 20.3 ms | 79.3 s |
| esp32-qemu 1.0.0 | amd64 | `boot esp32`, 8 `led=` lines | 249.6, then 250.0 ms | 20.0 ms, 20.0 ms | 4.6 s |
| esp32-qemu 1.0.0 | arm64 (emulated) | `boot esp32`, 8 `led=` lines | 249.6, then 250.0 ms | 19.7 ms, 19.3 ms | 78.4 s |
| esp8266-emu 1.0.0 | amd64 | `boot esp8266` at 126.6 ms, 11 `led=` lines | 249.997–250.003 ms | 19.988 ms, 19.984 ms | 0.9 s, 0.8 s (run twice: identical) |
| esp8266-emu 1.0.0 | arm64 (emulated) | the same, to the microsecond | 249.997–250.003 ms | 19.988 ms, 19.984 ms | 15.4 s, 13.5 s (identical) |

Measured with the firmware in `firmware/` as of the commit that added
esp8266-emu (the ESP32 and C3 images changed then, with the shared source;
the same checks had passed on the earlier build). arm64 was built and run
under emulation on an x86-64 host; it has not been run on arm64 hardware.

### Published

| image | tags | index digest | platforms |
|---|---|---|---|
| `ghcr.io/heypcb/esp32c3-qemu` | `1.0.0`, `64aed503e34a` | `sha256:ae483f1d9f930980610c50969290271ac37ee3f753add12efb08c5da4c14ce16` | linux/amd64 `sha256:9f710de7…`, linux/arm64 `sha256:95b31201…` |
| `ghcr.io/heypcb/esp32-qemu` | `1.0.0`, `64aed503e34a` | `sha256:39d06deede35b7b38be693856f95c307325407d0b96f2db1e83325114331df25` | linux/amd64 `sha256:f999f1f1…`, linux/arm64 `sha256:ded82b3d…` |
| `ghcr.io/heypcb/esp32s3-qemu` | `1.0.1`, `bdd57eb5ca77` | `sha256:b25834d9570fcd2bc3e7394e6911bfc96f24659fa66a84489d8e4adb65dea22e` | linux/amd64 `sha256:836aff3a…`, linux/arm64 `sha256:64227882…` |
| `ghcr.io/heypcb/esp8266-emu` | `1.0.0`, `c4c840d59b60` | `sha256:41d5d85f2daab09422c11429016c050ab510b8b94746fb0c8d7e771bd6322ad1` | linux/amd64 `sha256:2a3dd2df…`, linux/arm64 `sha256:b858d648…` |
| `ghcr.io/heypcb/nrf54l15-bsim` | `1.0.0`, `158b9710d6e1` | `sha256:0ba12652dea3336dbec8811b9ada9b8a925fd8836610fd2da41134fc5e3a4a61` | linux/amd64 `sha256:239813cf…` (also tagged `1.0.0-amd64`) |

The two QEMU images 1.0.0 were built from the tree of this repository's
commit `6002402c5c745954c1c5bb286ecb044a223050e5`, esp32s3-qemu 1.0.1 from
`9e2583a6d10ead668892b47ed28a9f07f97a71df`'s, esp8266-emu from
`1c58d7eca3ed0ae3d7eebcd3c3f2631b6da56244`'s. Each image's
`org.opencontainers.image.revision` names the commit that carried the same
tree before this repository's history was rewritten; the trees are
identical, file for file. Older tags in the QEMU packages
(`64aed50`) predate this repository and are not built from it.
nrf54l15-bsim 1.0.0 was built by the publish run above from
`fc6aee38e36e52b3cd3c9e59070192b1c98a74cf`, the commit its revision label
names.
