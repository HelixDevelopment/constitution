#!/usr/bin/env bash
# Purpose:  §1.1 PAIRED MUTATION TEST for scripts/gates/cm_escape_ratchet.sh
#           (§11.4.238 escape-ratchet / CM-ESCAPE-RATCHET). The gate existed with NO paired mutation
#           test, which canon calls a bluff gate — a gate nobody has watched fail is indistinguishable
#           from a gate that cannot fail. This test watches it fail, once per violation class, and
#           watches it pass on the golden-good and on the two legitimate non-failure shapes.
#
# Usage:    bash scripts/gates/cm_escape_ratchet_mutation_test.sh [--quiet]
# Inputs:   scripts/gates/cm_escape_ratchet.sh (the gate under test)
# Outputs:  one PASS/FAIL line per case; exit 0 iff every case behaved as required
# Side-effects: all fixtures live in a mktemp -d removed by a trap; the repository is not touched
# Dependencies: bash, awk, sed, mktemp
# Cross-references: docs/scripts/cm_escape_ratchet.md, §1.1, §11.4.238, §11.4.240, §11.4.201(1)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GATE="$HERE/cm_escape_ratchet.sh"
QUIET=0
[ "${1:-}" = "--quiet" ] && QUIET=1

[ -f "$GATE" ] || { printf 'FATAL: gate not found at %s\n' "$GATE"; exit 1; }
W="$(mktemp -d "${TMPDIR:-/tmp}/escape-ratchet-mut.XXXXXX")" || exit 1
trap 'rm -rf "${W:?}"' EXIT

PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); [ "$QUIET" -eq 1 ] || printf 'PASS %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf 'FAIL %s\n' "$1"; }

# expect <wanted-exit> <name> <ledger> <baseline> [gate]
expect() {
    local want="$1" name="$2" ledger="$3" baseline="$4" gate="${5:-$GATE}"
    local out rc
    out="$(bash "$gate" --ledger "$ledger" --baseline "$baseline" --quiet 2>&1)"; rc=$?
    if [ "$rc" = "$want" ]; then ok "$name (exit $rc)"; else
        bad "$name (expected exit $want, got $rc): $(printf '%s' "$out" | tail -1)"
    fi
}

# one well-formed defect row per class exercised below
row() { # cycle defect_id channel should_have authored produced [extra-json]
    printf '{"event":"defect","cycle":"%s","defect_id":"%s","channel":"%s","should_have_been_caught_by":"%s","authored_by":"%s","produced_by":"%s","ts":"2026-12-04T00:00:00Z"%s}\n' \
        "$1" "$2" "$3" "$4" "$5" "$6" "${7:-}"
}
cyc() { # cycle manual_qa_ran
    printf '{"event":"cycle","cycle":"%s","manual_qa_ran":%s,"artifact_fingerprint":"fp-x","authored_by":"verifier","ts":"2026-12-04T01:00:00Z"}\n' "$1" "$2"
}

# ---------------------------------------------------------------- fixtures --
L_GOOD="$W/good.jsonl"; { row c1 ATM-1 agent_inspection pre-build verifier producer; cyc c1 true; } >"$L_GOOD"
printf '1\n' >"$W/base1.txt"

L_MALFORMED="$W/malformed.jsonl"   # 'channel' removed
{ printf '{"event":"defect","cycle":"c1","defect_id":"ATM-1","should_have_been_caught_by":"pre-build","authored_by":"verifier","produced_by":"producer","ts":"2026-12-04T00:00:00Z"}\n'; cyc c1 true; } >"$L_MALFORMED"

L_SELFAUTH="$W/selfauth.jsonl"     # authored_by == produced_by (self-attestation)
{ row c1 ATM-1 agent_inspection pre-build same_person same_person; cyc c1 true; } >"$L_SELFAUTH"

L_NONE="$W/none.jsonl"             # should_have_been_caught_by: none with NO justification
{ row c1 ATM-1 operator none verifier producer; cyc c1 true; } >"$L_NONE"

L_NONE_OK="$W/none_ok.jsonl"       # none WITH a written justification (legitimate)
{ row c1 ATM-1 operator none verifier producer ',"justification":"upstream defect in a vendored third-party tool; no seam of this repository can prevent it"'; cyc c1 true; } >"$L_NONE_OK"

L_TWO="$W/two.jsonl"               # two escapes against a ceiling of 0
{ row c1 ATM-1 operator seam-a verifier producer; row c1 ATM-2 operator seam-b verifier producer; cyc c1 true; } >"$L_TWO"
printf '0\n' >"$W/base0.txt"

L_NOQA="$W/noqa.jsonl"             # manual QA never ran → NO data point, never a measurement
{ row c1 ATM-1 operator seam-a verifier producer; cyc c1 false; } >"$L_NOQA"

printf 'OPERATOR_DECISION_PENDING\n' >"$W/base_pending.txt"

# ---------------------------------------------------------------- cases ----
# golden-good: one escape against a ceiling of one → PASS (the invariant is <=, not <)
expect 0 "G1 golden-good: count == ceiling PASSes (invariant is <=, a gate refusing equality is a FAIL-bluff)" "$L_GOOD" "$W/base1.txt"
# golden-FALSE: a legitimate 'none' WITH a justification must not be refused
expect 0 "G2 golden-FALSE: 'none' WITH a written justification is accepted" "$L_NONE_OK" "$W/base1.txt"
# golden-FALSE: no data point → honest SKIP, never a PASS with a number invented
expect 0 "G3 golden-FALSE: a cycle where manual QA did not run yields no data point (honest, not a measurement)" "$L_NOQA" "$W/base0.txt"
# golden-FALSE: baseline unset → operator decision pending, exit 0
expect 0 "G4 golden-FALSE: OPERATOR_DECISION_PENDING baseline is an honest SKIP" "$L_GOOD" "$W/base_pending.txt"

# M1..M3: each violation class must FAIL
expect 1 "M1 mutation: a defect row without 'channel' is refused (malformed)" "$L_MALFORMED" "$W/base1.txt"
expect 1 "M2 mutation: a self-authored row (authored_by == produced_by) is refused (§11.4.240)" "$L_SELFAUTH" "$W/base1.txt"
expect 1 "M3 mutation: 'none' with no written justification is refused (§11.4.238)" "$L_NONE" "$W/base1.txt"
expect 1 "M4 mutation: more escapes than the ceiling is refused (ratchet increase)" "$L_TWO" "$W/base0.txt"
# M5: an unreadable ledger is a usage error, never a silent pass
expect 2 "M5 mutation: a missing ledger is a usage error, never a silent pass" "$W/does-not-exist.jsonl" "$W/base1.txt"

# ------------------------------------------------------- meta-mutations ------
# Prove the individual checks above are LOAD-BEARING: disable each check in a copy of the gate and
# require the case that depends on it to stop failing.
mutate_gate() { # outfile  python-old  python-new
    python3 -I - "$GATE" "$1" "$2" "$3" <<'PY'
import sys
src, out, old, new = sys.argv[1:5]
s = open(src).read()
if old not in s:
    sys.exit(9)
open(out, 'w').write(s.replace(old, new, 1))
PY
}

MG="$W/gate_no_selfauth.sh"
if mutate_gate "$MG" 'if (prod != "" && prod == auth) {' 'if (0) {' 2>/dev/null; then
    out="$(bash "$MG" --ledger "$L_SELFAUTH" --baseline "$W/base1.txt" --quiet 2>&1)"; rc=$?
    [ "$rc" = 0 ] && ok "meta: disabling the authored_by/produced_by comparison lets the self-author mutation pass (the check is load-bearing)" \
        || bad "meta: the mutant still refused the self-authored row (rc=$rc) — the check may live elsewhere, investigate: $(printf '%s' "$out" | tail -1)"
else
    bad "meta: could not build the self-author mutant (anchor moved) — the check's load-bearing status is UNCONFIRMED"
fi

printf '\ntotal: PASS=%d FAIL=%d\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] && { printf 'RESULT: PASS\n'; exit 0; } || { printf 'RESULT: FAIL\n'; exit 1; }
