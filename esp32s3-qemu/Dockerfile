# SPDX-License-Identifier: MIT
# esp32s3-qemu: the ESP32-S3 (Xtensa LX7) on lcgamboa/qemu's esp32s3 model,
# with HeyPCB's esp32s3-picsimlab.patch (the S3's own GPIO block and an
# esp32s3-picsimlab machine that reports pins, I2C and UART through the
# fork's PICSimLab callbacks), built as libqemu-xtensa.so; and
# heypcb-esp32s3-sidecar, which runs an ESP32-S3 firmware image on it and
# speaks the esp32c3-qemu sidecar's line protocol on stdin/stdout (README.md).
#
#   tools/build.sh esp32s3-qemu              # both architectures, smoke-tested
#
# The build fetches the pinned source (and meson's wraps), so it needs the
# network; the image runs with none. GPLv2 (QEMU) and GPL-2.0-or-later (the
# patch and the sidecar): /opt/heypcb-esp32s3 carries COPYING, LICENSE,
# SOURCE.txt, the patch and the sidecar's source.

# Ubuntu 24.04 by digest (an index: amd64 and arm64). The library links the
# distribution's glib, pixman, gcrypt, slirp and fdt, so whoever copies
# /opt/heypcb-esp32s3 out runs it on this same base.
FROM ubuntu:24.04@sha256:224a1869083a311ef3f13648a154ba79832fbef6364d31493642ca03082da254 AS build
# The fork's head on 2026-12-09 (newer than esp32-qemu's 64aed503: it carries
# the fork's 2026-12-07/08 fixes, the picsimlab pin lock among them).
ARG QEMU_FORK_COMMIT=bdd57eb5ca77b5e63cbf1b260b42bd030d1934e2
ARG QEMU_FORK_SHA256=863ed0145f08504611fa24b3d8cc8a6ef901f1c7c0d7fda6fd3b2a20543b29a6
# The ROM image the machine loads from -L, checked by content (byte-identical
# to the esp32s3_rev0_rom.bin espressif/qemu's releases ship, e.g. esp-develop-9.2.2-20261109).
ARG ROM_SHA256=b5c7090cc22efce51c1323cef31ca96fcd673a5b1d1b1017e219d393f2659913
ARG JOBS=4
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
      build-essential ca-certificates curl python3 python3-venv ninja-build pkg-config \
      libglib2.0-dev libpixman-1-dev libgcrypt20-dev libslirp-dev zlib1g-dev libfdt-dev \
      flex bison perl xz-utils bc git patch \
    && rm -rf /var/lib/apt/lists/*
RUN curl -fsSL -o /tmp/qemu.tar.gz "https://codeload.github.com/lcgamboa/qemu/tar.gz/${QEMU_FORK_COMMIT}" \
    && echo "${QEMU_FORK_SHA256}  /tmp/qemu.tar.gz" | sha256sum -c - \
    && mkdir /src && tar -xzf /tmp/qemu.tar.gz -C /src --strip-components=1 && rm /tmp/qemu.tar.gz \
    && printf '%s  %s\n' "${ROM_SHA256}" /src/pc-bios/esp32s3_rev0_rom.bin | sha256sum -c -
COPY esp32s3-picsimlab.patch /esp32s3-picsimlab.patch
RUN cd /src && patch -p1 --forward --batch < /esp32s3-picsimlab.patch
COPY build_lib.sh /build_lib.sh
RUN JOBS="${JOBS}" sh /build_lib.sh
COPY sidecar.c /sidecar.c
RUN cc -O2 -Wall -Wextra -o /heypcb-esp32s3-sidecar /sidecar.c -ldl -lpthread
RUN mkdir -p /opt/heypcb-esp32s3 \
    && cp /src/build/libqemu-xtensa.so /heypcb-esp32s3-sidecar /opt/heypcb-esp32s3/ \
    && cp /src/pc-bios/esp32s3_rev0_rom.bin /opt/heypcb-esp32s3/ \
    && cp /src/COPYING /src/LICENSE /opt/heypcb-esp32s3/ \
    && cp /sidecar.c /esp32s3-picsimlab.patch /opt/heypcb-esp32s3/ \
    && strip --strip-unneeded /opt/heypcb-esp32s3/libqemu-xtensa.so /opt/heypcb-esp32s3/heypcb-esp32s3-sidecar \
    && printf '%s\n' \
      "QEMU: https://github.com/lcgamboa/qemu commit ${QEMU_FORK_COMMIT} (sha256 of the codeload tarball ${QEMU_FORK_SHA256}), GPL-2.0," \
      "  with esp32s3-picsimlab.patch beside this file applied (GPL-2.0-or-later, from https://github.com/HeyPCB/simulators esp32s3-qemu/)." \
      "Sidecar: sidecar.c beside this file, from https://github.com/HeyPCB/simulators (esp32s3-qemu/), GPL-2.0-or-later." \
      "ROM: esp32s3_rev0_rom.bin (sha256 ${ROM_SHA256}), pc-bios/ of the QEMU source above; byte-identical to the one" \
      "  https://github.com/espressif/qemu releases ship (esp-develop-9.2.2-20261109). Espressif's ESP32-S3 mask ROM code," \
      "  as Espressif ships it with its QEMU; no separate licence is stated for it there." \
      "Rebuild: https://github.com/HeyPCB/simulators#rebuild" \
      > /opt/heypcb-esp32s3/SOURCE.txt \
    && chmod -R a+rX,go-w /opt/heypcb-esp32s3

# The image: the same base, only the run-time libraries, a non-root user.
FROM ubuntu:24.04@sha256:224a1869083a311ef3f13648a154ba79832fbef6364d31493642ca03082da254
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
      libglib2.0-0t64 libpixman-1-0 libgcrypt20 libslirp0 libfdt1 zlib1g \
    && apt-get clean && rm -rf /var/lib/apt/lists/* /var/cache/apt/*.bin /var/log/apt /var/log/dpkg.log \
    && groupadd --system --gid 10001 sim \
    && useradd --system --uid 10001 --gid 10001 --no-create-home --home-dir /nonexistent --shell /usr/sbin/nologin sim
COPY --from=build /opt/heypcb-esp32s3 /opt/heypcb-esp32s3
ARG VERSION=1.0.1
ARG REVISION=unknown
ARG QEMU_FORK_COMMIT=bdd57eb5ca77b5e63cbf1b260b42bd030d1934e2
LABEL org.opencontainers.image.title="esp32s3-qemu" \
      org.opencontainers.image.description="ESP32-S3 simulator: lcgamboa/qemu's esp32s3 model with HeyPCB's esp32s3-picsimlab machine (libqemu-xtensa.so) behind heypcb-esp32s3-sidecar, a GPIO/UART/I2C line protocol on stdin/stdout. Files in /opt/heypcb-esp32s3." \
      org.opencontainers.image.version="${VERSION}" \
      org.opencontainers.image.revision="${REVISION}" \
      org.opencontainers.image.source="https://github.com/HeyPCB/simulators" \
      org.opencontainers.image.url="https://github.com/HeyPCB/simulators/tree/main/esp32s3-qemu" \
      org.opencontainers.image.licenses="GPL-2.0-only AND GPL-2.0-or-later" \
      org.opencontainers.image.vendor="HeyPCB" \
      org.opencontainers.image.base.name="docker.io/library/ubuntu:24.04@sha256:224a1869083a311ef3f13648a154ba79832fbef6364d31493642ca03082da254" \
      ai.heypcb.upstream.source="https://github.com/lcgamboa/qemu/tree/${QEMU_FORK_COMMIT}" \
      ai.heypcb.upstream.revision="${QEMU_FORK_COMMIT}" \
      ai.heypcb.upstream.license="GPL-2.0-only"
USER 10001:10001
ENTRYPOINT ["/opt/heypcb-esp32s3/heypcb-esp32s3-sidecar"]
