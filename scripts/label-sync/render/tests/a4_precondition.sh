#!/usr/bin/env bash
# tests/label-sync/render/tests/a4_precondition.sh — shared helper, SOURCED by the tests.
#
# Purpose : The A4b host-saturation decision, as ONE testable seam.
#           `test_render.sh` case A4b measures the statusline's USER-FACING wall-clock latency and may
#           only judge it when per-process latency is not dominated by scheduling delay. This helper
#           answers exactly one question from two explicit numbers, so the decision can be proved on
#           golden values instead of only being observed on whatever host happens to run the suite
#           (CON-668 / CON-661 D16, §11.4.107(10) self-validated oracle, §11.4.201 no false refusal).
#
# Usage   : . a4_precondition.sh
#           a4_decision_load_ok <load-1min> <ceiling>
#             load-1min  the host's 1-minute load average (a decimal, e.g. 33.01)
#             ceiling    the declared ceiling in runnable threads (an integer, e.g. 16 = nproc)
#           Prints exactly one word on stdout: `assert` (the wall-clock claim can be judged here) or
#           `skip` (it cannot), and returns 0 for BOTH answers — the caller decides what a skip means.
#           A malformed argument prints nothing on stdout, a diagnostic on stderr, and returns 2, so a
#           programming error can never be read as one of the two verdicts.
#
# Inputs   : the two arguments only. No environment, no host state: the caller MEASURES the load and
#            passes it in, which is what makes this testable off-host.
# Outputs  : stdout `assert` | `skip` (nothing on error); stderr only on a malformed argument.
# Exit codes: 0 a verdict was printed | 2 malformed argument | 2 when executed directly (not sourced).
# Side-effects: none.
# Dependencies: bash, awk.
# Cross-references: test_render.sh (cases A4/A4b), prove_a4_precondition.sh (the golden-good /
#   golden-bad / negative-control proof), docs/scripts/a4_precondition.md, §11.4.3 + §11.4.69
#   (SKIP-with-reason, closed code `hardware_not_present`), §11.4.50 (a budget must not be judged
#   against a noise-dominated measurement).
#
# This file is a LIBRARY: it exports one function and refuses to run as a program, because a helper that
# silently did something when executed directly would be a second, untested entry point.

# Clear the caller's repository-locating git variables (CL_GIT_SCRUB_VARS), so sourcing this file can
# never make a nested checkout look like the project root. Checked by scripts/validation/git_env_class_census.py.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _a4_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_a4_v"; done; unset _a4_v

# a4_decision_load_ok <load-1min> <ceiling> -> `assert` | `skip`; 0 for a verdict, 2 for a bad argument.
a4_decision_load_ok() {
    if [ "$#" -ne 2 ]; then
        echo "a4_decision_load_ok: usage: a4_decision_load_ok <load-1min> <ceiling>" >&2
        return 2
    fi
    local load="$1" ceiling="$2" load_h
    case "$load" in ''|*[!0-9.]*|*.*.*) echo "a4_decision_load_ok: malformed load '$load'" >&2; return 2 ;; esac
    case "$ceiling" in ''|*[!0-9]*) echo "a4_decision_load_ok: malformed ceiling '$ceiling' (want a positive integer)" >&2; return 2 ;; esac
    [ "$ceiling" -gt 0 ] || { echo "a4_decision_load_ok: ceiling must be > 0" >&2; return 2; }
    # Compared in hundredths, so a decimal load needs no floating point: load <= ceiling means one runnable
    # thread per CPU or fewer, i.e. a newly spawned process is not queued behind others.
    load_h="$(awk -v l="$load" 'BEGIN { printf "%d", l * 100 }')" || return 2
    if [ "$load_h" -le $((ceiling * 100)) ]; then
        echo assert
    else
        echo skip
    fi
    return 0
}

# Refuse to run as a program: this is a library, sourced by test_render.sh and prove_a4_precondition.sh.
if [ "${BASH_SOURCE[0]}" = "${0:-}" ]; then
    echo "a4_precondition.sh is a library sourced by the tests; use a4_decision_load_ok <load> <ceiling>" >&2
    exit 2
fi
