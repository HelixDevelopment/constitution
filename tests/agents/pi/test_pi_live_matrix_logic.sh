#!/usr/bin/env bash
# Hermetic logic suite of the pi live matrix (UNIT-CLASS; never evidence about pi). See the .py docstring.
# The harness refuses a temp root under the account's PASSWD home. When TMPDIR is there (or is /tmp), this wrapper runs
# the suite in a private directory chosen by scripts/lib/tmp_root_for_tests.sh (the operator's TMPDIR when it is fine, else the
# sanctioned work-data location, after a free-space floor and byte budget check); removed on exit, also on a signal.
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
own="$(bash "$here/../../../scripts/lib/tmp_root_for_tests.sh" pi_logic_tmp. 268435456)" || exit 2
cleanup() { [ -n "${own:-}" ] && [ -d "$own" ] && case "$own" in */pi_logic_tmp.*) rm -rf -- "${own:?}";; esac; }
trap cleanup EXIT
trap 'exit 143' INT TERM HUP
TMPDIR="$own" python3 -I "$here/test_pi_live_matrix_logic.py" "$@"
