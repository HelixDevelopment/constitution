#!/usr/bin/env bash
# test_jev_calibrate_unreadable_matrix_status.sh — shard 2 of test_jev_calibrate_unreadable_matrix.sh: the same cross product with a
# calibration STATUS file PRESENT (and work still to do), plus the mutants only that file can reveal. It is a separate test file so
# that each half stays inside run_all.sh's 600 s per-test cap. Cells, checks and helpers live ONCE, in the main file.
# EVIDENCE CLASS: UNIT / GATE-LOGIC (§11.4.289(C)(2)), as stated in the main file.
# shellcheck disable=SC2034  # read by the sourced main file
MATRIX_SHARD=status
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/test_jev_calibrate_unreadable_matrix.sh"
