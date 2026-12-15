#!/usr/bin/env bash
# test_jev_calibrate_adaptive_shard2.sh — shard 2 of 3 of test_jev_calibrate_adaptive.sh (round 6, runtime).
#
# The adaptive-calibration suite took 535 s as one file and was killed at run_all.sh's 600 s per-test cap when the host load
# rose to 36 (docs/jev/evidence/r6_2026-12-15/). It is therefore run as 3 shards, each its own test file with its own cap.
# This file only selects shard 2 and sources the main file, so the cases, the mutants and the shard map stay in ONE place
# (test_jev_calibrate_adaptive.sh, which is shard 1 itself). lib_assert's summary line names this file, because $0 is this file.
# EVIDENCE CLASS: UNIT / GATE-LOGIC (§11.4.289(C)(1)(2)), as stated in the main file.
# shellcheck disable=SC2034  # read by the sourced main file, before lib_assert scrubs JEV_*
JEV_ADAPTIVE_SHARD=2
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/test_jev_calibrate_adaptive.sh"
