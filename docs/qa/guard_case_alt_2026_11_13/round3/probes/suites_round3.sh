#!/usr/bin/env bash
# suites_round3.sh - round 3: run the existing suites and gates on one tree, one at a time, a log and an exit
# status each (round-3 host-load limit: CASEALT_JOBS=2; start it under nice and systemd-run TasksMax).
# Usage : suites_round3.sh TREE OUTDIR        Output: OUTDIR/<check>.log, OUTDIR/summary.txt, OUTDIR/load.txt
# Exit  : 0 after running every check (each check's own exit status is in summary.txt); 2 usage error.
# Safety: runs only the repository's own suites and gates; writes only into OUTDIR.
set -u
T="${1:?usage: suites_round3.sh TREE OUTDIR}"
O="${2:?usage: suites_round3.sh TREE OUTDIR}"
mkdir -p "$O" || exit 2
: > "$O/summary.txt"
export CASEALT_JOBS=2
r() {
  local name="$1"; shift
  local t0=$SECONDS
  ( cd "$T" && "$@" ) > "$O/$name.log" 2>&1
  echo "$name rc=$? seconds=$((SECONDS - t0))" >> "$O/summary.txt"
}
uptime > "$O/load.txt"
r case_alternation python3 -I scripts/hooks/test_guard_case_alternation.py
r bypasses python3 -I scripts/hooks/test_guard_bypasses.py
r destructive_paths bash scripts/hooks/test_guard_destructive_paths.sh
r nul_regression bash scripts/hooks/test_guard_nul_regression.sh
r class_p_gate bash scripts/gates/cm_guard_class_p_not_overridable.sh
r class_p_gate_mutation bash scripts/gates/cm_guard_class_p_not_overridable_mutation_test.sh
r spelling python3 -I scripts/hooks/spelling_battery_report.py
r propagation_114_287 bash scripts/gates/cm_covenant_114_287_propagation.sh
r ledger_ratchet bash scripts/gates/cm_gate_ledger_ratchet.sh
r generate_split_check python3 -I progressive/generate_split.py --check
r verify_manifest bash scripts/run_full_suite.sh --verify-manifest
uptime >> "$O/load.txt"
exit 0
