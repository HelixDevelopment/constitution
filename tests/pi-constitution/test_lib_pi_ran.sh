#!/usr/bin/env bash
# shellcheck disable=SC2034,SC1091  # T_NAME shared with lib.sh
# tests/pi-constitution/test_lib_pi_ran.sh — pins the pi_doctor/pi_ran timeout-vs-crash discrimination in lib.sh.
#
# Oracle strategy: SPECIFIED. rc 124/137 means "timed out" ONLY when the observed elapsed time reached the bound;
# the same rc after an instant kill (OOM killer, early SIGKILL) is a CRASH and must be a FAIL, never a SKIP
# (canon §11.4.201(1): a false-reason SKIP is a false-green). Real processes, real signals, no mocks of lib.sh.
#
# Run: bash tests/pi-constitution/test_lib_pi_ran.sh
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v
. "$(dirname "$0")/lib.sh"
new_sandbox
T_NAME=lib_pi_ran

mkwrap() { # NAME BODY — executable fake "pi" under the sandbox
  local f="${SB:?}/$1"
  printf '#!/usr/bin/env bash\n%s\n' "$2" >"$f"; chmod +x "$f"; printf '%s' "$f"
}
# run_case WRAPPER BOUND — runs pi_doctor with that wrapper/bound, then pi_ran in a subshell (counters isolated).
run_case() {
  PI="$1" PI_BOUND="$2" pi_doctor "$SB"
  CASE_OUT="$(pi_ran "case")"; CASE_RC=$?
}

# --- P1: immediate SIGKILL of the tool (crash) must FAIL, not SKIP ---------------------
w="$(mkwrap kill9 'kill -9 $$')"
run_case "$w" 3
eq "P1 instant SIGKILL: pi_ran returns 1" 1 "$CASE_RC"
has "P1 instant SIGKILL: reported FAIL" "FAIL" "$CASE_OUT"
hasnt "P1 instant SIGKILL: not a SKIP" "skip " "$CASE_OUT"
has "P1 crash reason names the signal/kill" "killed" "$CASE_OUT"
# PI_RC for a self-SIGKILL is 137 via the shell: prove the ambiguous rc really occurred (else the test is vacuous)
eq "P1 precondition: rc is the ambiguous 137" 137 "$PI_RC"

# --- P2: genuine timeout (sleeps past the bound) must SKIP with the timeout reason ------
w="$(mkwrap sleeper 'sleep 30')"
run_case "$w" 2
eq "P2 genuine timeout: pi_ran returns 1" 1 "$CASE_RC"
has "P2 genuine timeout: reported skip" "skip " "$CASE_OUT"
has "P2 genuine timeout: reason" "did not answer within 2s" "$CASE_OUT"
hasnt "P2 genuine timeout: not a FAIL" "FAIL" "$CASE_OUT"
case "$PI_RC" in 124|137) ok "P2 precondition: rc is 124/137 ($PI_RC)";; *) nok "P2 precondition: rc [$PI_RC]";; esac

# --- P3: other non-zero rc stays FAIL; rc 0 stays ok -----------------------------------
w="$(mkwrap fail3 'exit 3')"
run_case "$w" 3
eq "P3 rc 3: pi_ran returns 1" 1 "$CASE_RC"
has "P3 rc 3: FAIL" "FAIL" "$CASE_OUT"
w="$(mkwrap ok0 'echo hi')"
run_case "$w" 3
eq "P3 rc 0: pi_ran returns 0" 0 "$CASE_RC"
has "P3 rc 0: ok" "ok " "$CASE_OUT"

# --- P4: a non-timeout FAIL carries WHAT pi said (CON-667/D13) ---------------------------
# A FAIL that reports only `expected [0] got [1]` cannot be diagnosed after the fact: that is exactly how the cli
# member's failure became an UNCONFIRMED cause (§11.4.6 — no cause may be promoted without evidence). The verdict
# is unchanged; the real pi output must travel with it.
w="$(mkwrap fail1 'echo "Error: Model absent-from-catalog not found."; exit 1')"
run_case "$w" 3
eq "P4 rc 1: pi_ran returns 1 (verdict unchanged)" 1 "$CASE_RC"
has "P4 rc 1: FAIL" "FAIL" "$CASE_OUT"
has "P4 rc 1: FAIL carries the real pi output" "absent-from-catalog" "$CASE_OUT"
hasnt "P4 rc 1: not a SKIP" "skip " "$CASE_OUT"

finish
