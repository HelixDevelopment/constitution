#!/usr/bin/env bash
# test_gate_verdict_suite.sh — runs, one after the other (never in parallel), the tests that pin every verdict-bearing branch of the
# gates-main tools added or changed by review gm_s4/gm_s5, so each tool name is exercised by a test the §11.4.18 census can see
# (the census globs only scripts/gates/*_test.sh and tests/*.sh; the suites themselves live in tests/gates/ and scripts/fastcycle/tests/):
#   scripts/lib/gate_name_boundary.sh           <- tests/gates/test_gate_ledger_wrapped_name.sh, scripts/fastcycle/tests/test_gate_token_boundary.sh
#   scripts/workable-items/source_hash.sh       <- tests/gates/test_source_hash.sh
#   scripts/gates/gate_ledger.sh                <- tests/gates/test_gate_ledger_verdict_rc.sh
#   scripts/gates/cm_item_history_append_only.sh <- tests/gates/test_item_history_prefix_parity.sh (the slow mutation suite
#       scripts/gates/cm_item_history_append_only_mutation_test.sh is run on its own, never from here)
#   tests/gates/gate_verdict_mutants.sh is the mechanical mutant driver used with the suites above (documented in its header).
# Exit 0 only when every suite exits 0; 2 BLIND when a suite file is missing (a missing suite is never a pass).
set -u
cd "$(dirname "$0")/.." || exit 2
suites="tests/gates/test_gate_ledger_wrapped_name.sh scripts/fastcycle/tests/test_gate_token_boundary.sh tests/gates/test_source_hash.sh tests/gates/test_gate_ledger_verdict_rc.sh tests/gates/test_item_history_prefix_parity.sh"
fail=0
for s in $suites; do
    [ -r "$s" ] || { echo "BLIND: suite $s is missing"; exit 2; }
    if bash "$s" >/dev/null 2>&1; then echo "PASS $s"; else echo "FAIL $s"; fail=1; fi
done
exit "$fail"
