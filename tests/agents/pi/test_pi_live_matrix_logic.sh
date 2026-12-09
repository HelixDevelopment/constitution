#!/usr/bin/env bash
# Hermetic logic suite of the pi live matrix (UNIT-CLASS; never evidence about pi). See the .py docstring.
exec python3 -I "$(dirname "${BASH_SOURCE[0]}")/test_pi_live_matrix_logic.py" "$@"
