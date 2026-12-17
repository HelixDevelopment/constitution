#!/usr/bin/env bash
# cm_live_evidence_has_real_target_fields_mutation_test.sh — §1.1 paired
# mutation test for CM-LIVE-EVIDENCE-HAS-REAL-TARGET-FIELDS.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves C1 (a runtime verdict must carry a non-placeholder target identity) is
# load-bearing: a golden-GOOD store PASSes; a golden-BAD store whose live record
# carries target_identity='unknown' FAILs citing C1; a MUTANT copy of the gate
# whose placeholder set is emptied (the CONDITION widened to accept anything) no
# longer reports it. A label is not a class (§11.4.226(2)).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 every sub-case behaved as required · 1 at least one did not.
#
# Classification: universal (§11.4.17).

set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_live_evidence_has_real_target_fields.sh"
D="$(mktemp -d)"; trap 'rm -rf "${D:?}"' EXIT
fail_count=0
note() { echo "MUTATION-TEST: $*"; }
run() { bash "$@" >"$D/out" 2>&1; }

mkdir -p "$D/root/docs"; printf 'evidence\n' > "$D/root/docs/ev.txt"

seed() {  # seed <db> <target-identity>
    sqlite3 "$1" "
      CREATE TABLE verdicts (verdict_id INTEGER PRIMARY KEY, guard_id TEXT, item_id TEXT,
        polarity TEXT, exit_code INTEGER, artifact_fingerprint TEXT, evidence_class TEXT,
        evidence_path TEXT, target_identity TEXT);
      INSERT INTO verdicts VALUES (1,'g1','ITEM-1','RED',1,'fp-A','runtime','docs/ev.txt','$2');
      INSERT INTO verdicts VALUES (2,'g1','ITEM-1','GREEN',0,'fp-B','runtime','docs/ev.txt','$2');"
}

seed "$D/good.db" "board:serial-1"
if run "$gate" --root "$D/root" --db "$D/good.db"; then note "golden-good PASSED as required"
else note "golden-good FAILED unexpectedly"; cat "$D/out"; fail_count=$((fail_count+1)); fi

seed "$D/bad.db" "unknown"
if run "$gate" --root "$D/root" --db "$D/bad.db"; then
    note "golden-bad INCORRECTLY PASSED"; cat "$D/out"; fail_count=$((fail_count+1))
else
    if grep -qF "C1 every runtime verdict carries a non-placeholder target_identity" "$D/out"; then
        note "golden-bad correctly FAILED citing C1"
    else note "golden-bad FAILED but did not cite C1"; cat "$D/out"; fail_count=$((fail_count+1)); fi
fi

# ── the mutation: empty the placeholder CONDITION so anything is accepted ──
mut="$D/mutant.sh"
sed "s/^PLACEHOLDERS=.*/PLACEHOLDERS=\"'__no_placeholder__'\"/" "$gate" > "$mut"
if cmp -s "$gate" "$mut"; then note "MUTATION DID NOT APPLY — fix the sed"; fail_count=$((fail_count+1)); fi
if run "$mut" --root "$D/root" --db "$D/bad.db"; then
    note "mutant no longer catches the placeholder identity — C1 is load-bearing"
else
    if grep -qF "C1 every runtime verdict carries a non-placeholder target_identity" "$D/out"; then
        note "MUTANT STILL CAUGHT C1 — the check is decoration (§1.1)"; fail_count=$((fail_count+1))
    else note "mutant fails elsewhere but no longer cites C1 — placeholder set was load-bearing"; fi
fi

if run "$gate" --root "$D/root" --db "$D/good.db"; then note "restore PASSED as required"
else note "restore FAILED"; cat "$D/out"; fail_count=$((fail_count+1)); fi

if [ "$fail_count" -ne 0 ]; then echo "MUTATION-TEST: FAIL ($fail_count sub-case(s))"; exit 1; fi
echo "MUTATION-TEST: PASS"; exit 0
