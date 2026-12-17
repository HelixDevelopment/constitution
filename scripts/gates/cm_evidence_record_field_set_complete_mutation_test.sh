#!/usr/bin/env bash
# cm_evidence_record_field_set_complete_mutation_test.sh — §1.1 paired mutation test
# for CM-EVIDENCE-RECORD-FIELD-SET-COMPLETE.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is load-bearing: a golden-GOOD store PASSes, a golden-BAD
# store (one planted C4 violation: a GREEN that ran once) FAILs citing C4, and
# a MUTANT copy of the gate whose C4 predicate is neutralised (`iterations<3`
# -> `iterations<0`) no longer reports that violation. If the mutant still
# caught it, the check would be decoration (§1.1). Everything runs in a
# disposable mktemp -d (§11.4.84 — never the real working tree).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_evidence_record_field_set_complete_mutation_test.sh
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 every sub-case behaved as required · 1 at least one did not.
#
# Classification: universal (§11.4.17).

set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_evidence_record_field_set_complete.sh"
D="$(mktemp -d)"; trap 'rm -rf "${D:?}"' EXIT
fail_count=0
note() { echo "MUTATION-TEST: $*"; }
run() { bash "$@" >"$D/out" 2>&1; }

# a root that holds the cited evidence artefact
mkdir -p "$D/root/docs"
printf 'evidence\n' > "$D/root/docs/ev.txt"

seed() {  # seed <db> <iterations-for-the-green-row>
    sqlite3 "$1" "
      CREATE TABLE verdicts (verdict_id INTEGER PRIMARY KEY, guard_id TEXT, item_id TEXT,
        polarity TEXT, exit_code INTEGER, artifact_fingerprint TEXT, evidence_class TEXT,
        evidence_path TEXT, iterations INTEGER, precondition_provenance TEXT);
      INSERT INTO verdicts VALUES (1,'g1','ITEM-1','RED',1,'fp-red','runtime','docs/ev.txt',1,'observed');
      INSERT INTO verdicts VALUES (2,'g1','ITEM-1','GREEN',0,'fp-green','runtime','docs/ev.txt',$2,'observed');"
}

seed "$D/good.db" 3
if run "$gate" --root "$D/root" --db "$D/good.db"; then note "golden-good PASSED as required"
else note "golden-good FAILED unexpectedly"; cat "$D/out"; fail_count=$((fail_count+1)); fi

seed "$D/bad.db" 1
if run "$gate" --root "$D/root" --db "$D/bad.db"; then
    note "golden-bad INCORRECTLY PASSED"; cat "$D/out"; fail_count=$((fail_count+1))
else
    if grep -qF "C4 a GREEN row ran iterations >= 3" "$D/out"; then
        note "golden-bad correctly FAILED citing C4"
    else
        note "golden-bad FAILED but did not cite C4"; cat "$D/out"; fail_count=$((fail_count+1))
    fi
fi

# ── the mutation: neutralise the C4 CONDITION, nothing else ────────────────
mut="$D/mutant.sh"
sed 's/AND iterations<3/AND iterations<0/' "$gate" > "$mut"
if cmp -s "$gate" "$mut"; then note "MUTATION DID NOT APPLY — gate text changed; fix the sed"; fail_count=$((fail_count+1)); fi
if run "$mut" --root "$D/root" --db "$D/bad.db"; then
    note "mutant no longer catches the C4 violation — check is load-bearing"
else
    if grep -qF "C4 a GREEN row ran iterations >= 3" "$D/out"; then
        note "MUTANT STILL CAUGHT C4 — the check is decoration (§1.1)"; fail_count=$((fail_count+1))
    else
        note "mutant fails elsewhere but no longer cites C4 — C4 predicate was load-bearing"
    fi
fi

# restore sanity: the unmutated gate still PASSes the good store
if run "$gate" --root "$D/root" --db "$D/good.db"; then note "restore PASSED as required"
else note "restore FAILED"; cat "$D/out"; fail_count=$((fail_count+1)); fi

if [ "$fail_count" -ne 0 ]; then
    echo "MUTATION-TEST: FAIL ($fail_count sub-case(s))"; exit 1
fi
echo "MUTATION-TEST: PASS"
exit 0
