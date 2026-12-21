# SPDX-License-Identifier: MIT
# nrf54l15-bsim: the nRF54L15's application core, simulated with Nordic's own
# models of its peripherals (nrf_hw_models) through Zephyr's
# nrf54l15bsim/nrf54l15/cpuapp board. This is not an instruction-set
# simulator: the board compiles the app's own Zephyr source for this host and
# links it with the peripheral models, so the image takes an app's SOURCE, and
# carries the compiler that builds it (README.md, "What it is, and is not").
#
#   tools/build.sh nrf54l15-bsim              # amd64, smoke-tested
#
# amd64 only: Zephyr links the nRF boards with BabbleSim's 32-bit x86
# libraries (-m32), which an arm64 host cannot build or run natively.
#
# The build fetches the pinned sources (sources.txt), so it needs the network;
# the image runs with none. It keeps what a build for this board reads: other
# vendors' boards, Zephyr's tests and docs, pip and CMake's help pages go
# (scan-known.txt lists what the security scan still finds, each read). Apache-2.0 (Zephyr, nrf_hw_models, BabbleSim,
# CMSIS_6), BSD-3-Clause (nrfx, in hal_nordic), MIT (heypcb-nrf54l15-sim and
# this file). Each archive keeps its own licence files where it ships them.

# Ubuntu 24.04 by digest, the base of the other images here.
FROM ubuntu:24.04@sha256:224a1869083a311ef3f13648a154ba79832fbef6364d31493642ca03082da254 AS build
ARG JOBS=4
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
      ca-certificates curl make python3 python3-venv gcc-multilib g++-multilib \
    && rm -rf /var/lib/apt/lists/*
COPY requirements.txt sources.txt /opt/heypcb-nrf54l15/
RUN python3 -m venv /opt/heypcb-nrf54l15/venv \
    && /opt/heypcb-nrf54l15/venv/bin/pip install --no-cache-dir --prefer-binary --require-virtualenv \
         -r /opt/heypcb-nrf54l15/requirements.txt \
    && /opt/heypcb-nrf54l15/venv/bin/cmake --version && /opt/heypcb-nrf54l15/venv/bin/ninja --version \
    && find /opt/heypcb-nrf54l15/venv -name '__pycache__' -prune -exec rm -rf {} + \
    && /opt/heypcb-nrf54l15/venv/bin/python3 -m pip uninstall -y -q pip \
    && rm -rf /opt/heypcb-nrf54l15/venv/lib/python3*/site-packages/cmake/data/share/cmake-*/Help
RUN grep -v '^#' /opt/heypcb-nrf54l15/sources.txt | while read -r name repo rev where sha; do \
       [ -n "$name" ] || continue; \
       curl -fsSL --proto '=https' --proto-redir '=https' --retry 3 -o /tmp/src.tar.gz "https://codeload.github.com/$repo/tar.gz/$rev" \
       && echo "$sha  /tmp/src.tar.gz" | sha256sum -c - \
       && mkdir -p "/opt/heypcb-nrf54l15/$where" \
       && tar -xzf /tmp/src.tar.gz -C "/opt/heypcb-nrf54l15/$where" --strip-components=1 \
       && rm /tmp/src.tar.gz || exit 1; done \
    && grep -q '^PATCHLEVEL = 2' /opt/heypcb-nrf54l15/zephyr/VERSION \
    && test -f /opt/heypcb-nrf54l15/zephyr/boards/native/nrf_bsim/nrf54l15bsim_nrf54l15_cpuapp.dts \
    && test -f /opt/heypcb-nrf54l15/modules/bsim_hw_models/nrf_hw_models/54L15.mk \
    && cd /opt/heypcb-nrf54l15 \
    && rm -rf zephyr/tests zephyr/samples zephyr/doc zephyr/scripts/tests \
              modules/hal/cmsis_6/.devcontainer modules/hal/cmsis_6/.github \
    && find zephyr/boards -mindepth 1 -maxdepth 1 -type d \
         ! -name native ! -name nordic ! -name common ! -name shields -exec rm -rf {} + \
    && find zephyr/boards -mindepth 3 -maxdepth 3 -type d -name doc -exec rm -rf {} + \
    && find modules/bsim_hw_models/nrf_hw_models/docs -type f ! -name LICENSE -delete
# BabbleSim: the libraries the nRF boards link (libUtilv1, libPhyComv1,
# libRandv2, lib2G4PhyComv1, 32-bit), and the 2.4 GHz phy with its plain
# channel and modem, which Zephyr's build checks for (bs_2G4_phy_v1 >= 2.4).
# heypcb-nrf54l15-sim runs the phy beside the board: its -sim_length is what
# ends a run.
RUN cd /opt/heypcb-nrf54l15/bsim \
    && cp components/common/Makefile Makefile \
    && BSIM_BUILD_FAIL_ASAP=1 make -j"${JOBS}" everything \
    && for f in libUtilv1 libPhyComv1 libRandv2 lib2G4PhyComv1; do test -s "lib/$f.32.a" || exit 1; done \
    && grep -Eq '^([3-9]|2\.([4-9]|[1-9][0-9]))' lib/bs_2G4_phy_v1.version \
    && test -x bin/bs_2G4_phy_v1 \
    && find components -name '*.o' -o -name '*.d' | xargs rm -f \
    && rm -rf results components/ext_2G4_phy_v1/dump_post_process
COPY heypcb-nrf54l15-sim /opt/heypcb-nrf54l15/heypcb-nrf54l15-sim
RUN printf '%s\n' \
      "nrf54l15-bsim: the nRF54L15 application core on Zephyr's nrf54l15bsim/nrf54l15/cpuapp board." \
      "Built from (each GitHub's archive at that revision, checked by sha256; sources.txt beside this file):" \
      > /opt/heypcb-nrf54l15/SOURCE.txt \
    && grep -v '^#' /opt/heypcb-nrf54l15/sources.txt | while read -r name repo rev where sha; do \
         [ -n "$name" ] && printf '  %s: https://github.com/%s/tree/%s (sha256 %s), in %s/\n' "$name" "$repo" "$rev" "$sha" "$where"; \
       done >> /opt/heypcb-nrf54l15/SOURCE.txt \
    && printf '%s\n' \
      "Licences: Zephyr, nrf_hw_models, BabbleSim and CMSIS_6 Apache-2.0 (zephyr/LICENSE," \
      "  modules/bsim_hw_models/nrf_hw_models/docs/LICENSE, bsim/components/common/docs/LICENSE, modules/hal/cmsis_6/LICENSE);" \
      "  hal_nordic's nrfx BSD-3-Clause (in each file; modules/hal/nordic/zephyr/LICENSE.txt);" \
      "  heypcb-nrf54l15-sim MIT (HeyPCB). The compiler is Ubuntu's gcc-multilib (GPL-3.0 with the GCC runtime exception)." \
      "BabbleSim built with: make everything (the components above). Python for Zephyr's build: requirements.txt, in venv/." \
      "Rebuild: https://github.com/HeyPCB/simulators#rebuild" \
      >> /opt/heypcb-nrf54l15/SOURCE.txt \
    && chmod 0755 /opt/heypcb-nrf54l15/heypcb-nrf54l15-sim \
    && chmod -R a+rX,go-w /opt/heypcb-nrf54l15

# The image: the same base, the compiler the board's build needs (gcc and g++
# with their 32-bit libraries, and make, which Zephyr builds the simulated
# board's runner with) and Python for Zephyr's configure; a non-root user.
# No curl, git or package cache.
FROM ubuntu:24.04@sha256:224a1869083a311ef3f13648a154ba79832fbef6364d31493642ca03082da254
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends python3 make gcc-multilib g++-multilib \
    && rm -rf /var/lib/apt/lists/* /var/cache/apt/*.bin \
    && groupadd --system --gid 10001 sim \
    && useradd --system --uid 10001 --gid 10001 --no-create-home --home-dir /nonexistent --shell /usr/sbin/nologin sim
COPY --from=build /opt/heypcb-nrf54l15 /opt/heypcb-nrf54l15
ARG VERSION=1.0.0
ARG REVISION=unknown
ARG HW_MODELS_COMMIT=158b9710d6e10c57b2c623f8f4178f0bbc85c23f
LABEL org.opencontainers.image.title="nrf54l15-bsim" \
      org.opencontainers.image.description="nRF54L15 application core simulator: a Zephyr app built for Zephyr's nrf54l15bsim board with Nordic's nRF HW models; its pins and serial as timed JSON lines, inputs from a timed script. Files in /opt/heypcb-nrf54l15." \
      org.opencontainers.image.version="${VERSION}" \
      org.opencontainers.image.revision="${REVISION}" \
      org.opencontainers.image.source="https://github.com/HeyPCB/simulators" \
      org.opencontainers.image.url="https://github.com/HeyPCB/simulators/tree/main/nrf54l15-bsim" \
      org.opencontainers.image.licenses="Apache-2.0 AND BSD-3-Clause AND MIT" \
      org.opencontainers.image.vendor="HeyPCB" \
      org.opencontainers.image.base.name="docker.io/library/ubuntu:24.04@sha256:224a1869083a311ef3f13648a154ba79832fbef6364d31493642ca03082da254" \
      ai.heypcb.upstream.source="https://github.com/zephyrproject-rtos/nrf_hw_models/tree/${HW_MODELS_COMMIT}" \
      ai.heypcb.upstream.revision="${HW_MODELS_COMMIT}" \
      ai.heypcb.upstream.license="Apache-2.0"
ENV PYTHONDONTWRITEBYTECODE=1
USER 10001:10001
ENTRYPOINT ["/opt/heypcb-nrf54l15/heypcb-nrf54l15-sim"]
