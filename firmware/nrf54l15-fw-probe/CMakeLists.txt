# SPDX-License-Identifier: MIT
# fw-probe for the nRF54L15 (Zephyr): the starter firmware nrf54l15-bsim's
# smoke test builds and runs, for the simulated board
# (nrf54l15bsim/nrf54l15/cpuapp).
cmake_minimum_required(VERSION 3.20.0)
find_package(Zephyr REQUIRED HINTS $ENV{ZEPHYR_BASE})
project(fw_probe)
target_sources(app PRIVATE src/main.c)
