#!/usr/bin/env bash
# Hermetic logic suite of the pi live matrix (UNIT-CLASS; never evidence about pi). See the .py docstring.
# The harness refuses a temp root under the account's PASSWD home. When TMPDIR is there (or is /tmp), this wrapper runs
# the suite in a private directory chosen by scripts/lib/scratch_root.sh (the operator's TMPDIR when it is fine, else the
# sanctioned work-data location, after a free-space floor and byte budget check); removed on exit, also on a signal.
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# exit codes of the library pass through unchanged: 1 refused (floor, budget), 2 BLIND, 77 = nothing declared (reported as a SKIP with its reason; R4-5)
own="$(bash "$here/../../../scripts/lib/scratch_root.sh" --skip-undeclared pi_logic_tmp. 268435456)"; rc=$?
[ "$rc" = 77 ] && { echo "SKIP reason=work_dir_undeclared (declare HELIX_WORK_DIR; see docs/scripts/scratch_root.md)"; exit 77; }
[ "$rc" = 0 ] || exit "$rc"
# a library that exits 0 with no usable directory (R5-7; an empty string is not a directory either) must never let the suite run with TMPDIR="" (Python would fall back to /tmp)
[ -d "$own" ] || { echo "pi_logic: scratch_root.sh gave no usable directory (rc 0, output '$own'); refusing" >&2; exit 2; }
cleanup() { [ -n "${own:-}" ] && [ -d "$own" ] && case "$own" in */pi_logic_tmp.*) rm -rf -- "${own:?}";; esac; }
trap cleanup EXIT
trap 'exit 143' INT TERM HUP
TMPDIR="$own" python3 -I "$here/test_pi_live_matrix_logic.py" "$@"
