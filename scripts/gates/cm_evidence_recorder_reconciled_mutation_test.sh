#!/usr/bin/env bash
# cm_evidence_recorder_reconciled_mutation_test.sh — §1.1 paired mutation test
# for CM-EVIDENCE-RECORDER-RECONCILED.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves C4 (a GREEN must pair a RED on a DIFFERENT artifact fingerprint) is
# load-bearing: a golden-GOOD stream (RED fp-A, GREEN fp-B) PASSes; a golden-BAD
# stream whose GREEN sits on the SAME fingerprint FAILs citing C4; a MUTANT copy
# of the gate whose C4 predicate is neutralised no longer reports it (§11.4.115(F)
# — identical fingerprints prove the fix was never deployed).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 every sub-case behaved as required · 1 at least one did not.
#
# Classification: universal (§11.4.17).

set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_evidence_recorder_reconciled.sh"
D="$(mktemp -d)"; trap 'rm -rf "${D:?}"' EXIT
fail_count=0
note() { echo "MUTATION-TEST: $*"; }
run() { bash "$@" >"$D/out" 2>&1; }

seed() {  # seed <db> <green-fingerprint>
    sqlite3 "$1" "
      CREATE TABLE guard_registry (guard_id TEXT, item_id TEXT);
      CREATE TABLE verdicts (verdict_id INTEGER PRIMARY KEY, guard_id TEXT, item_id TEXT,
                             polarity TEXT, artifact_fingerprint TEXT);
      INSERT INTO guard_registry VALUES ('g1','ITEM-1');
      INSERT INTO verdicts (guard_id,item_id,polarity,artifact_fingerprint) VALUES ('g1','ITEM-1','RED','fp-A');
      INSERT INTO verdicts (guard_id,item_id,polarity,artifact_fingerprint) VALUES ('g1','ITEM-1','GREEN','$2');"
}

seed "$D/good.db" fp-B
if run "$gate" --root "$D" --db "$D/good.db"; then note "golden-good PASSED as required"
else note "golden-good FAILED unexpectedly"; cat "$D/out"; fail_count=$((fail_count+1)); fi

seed "$D/bad.db" fp-A
if run "$gate" --root "$D" --db "$D/bad.db"; then
    note "golden-bad INCORRECTLY PASSED"; cat "$D/out"; fail_count=$((fail_count+1))
else
    if grep -qF "C4 every GREEN pairs a RED on a DIFFERENT fingerprint" "$D/out"; then
        note "golden-bad correctly FAILED citing C4"
    else note "golden-bad FAILED but did not cite C4"; cat "$D/out"; fail_count=$((fail_count+1)); fi
fi

# ── the mutation: neutralise the C4 CONDITION (the fingerprint inequality) ──
mut="$D/mutant.sh"
sed 's/AND r.artifact_fingerprint <> gr.artifact_fingerprint/AND 1=1/' "$gate" > "$mut"
if cmp -s "$gate" "$mut"; then note "MUTATION DID NOT APPLY — fix the sed"; fail_count=$((fail_count+1)); fi
if run "$mut" --root "$D" --db "$D/bad.db"; then
    note "mutant no longer catches the same-fingerprint pair — C4 is load-bearing"
else
    if grep -qF "C4 every GREEN pairs a RED on a DIFFERENT fingerprint" "$D/out"; then
        note "MUTANT STILL CAUGHT C4 — the check is decoration (§1.1)"; fail_count=$((fail_count+1))
    else note "mutant fails elsewhere but no longer cites C4 — C4 predicate was load-bearing"; fi
fi

if run "$gate" --root "$D" --db "$D/good.db"; then note "restore PASSED as required"
else note "restore FAILED"; cat "$D/out"; fail_count=$((fail_count+1)); fi

if [ "$fail_count" -ne 0 ]; then echo "MUTATION-TEST: FAIL ($fail_count sub-case(s))"; exit 1; fi
echo "MUTATION-TEST: PASS"; exit 0
