#!/usr/bin/env bash
# cm_guard_verdict_machine_written_mutation_test.sh — §1.1 paired mutation test
# for CM-GUARD-VERDICT-MACHINE-WRITTEN.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves C3 (the store REFUSES a hand-written verdict) is load-bearing: a
# golden-GOOD store whose DDL carries the CHECK constraint PASSes; a golden-BAD
# store built WITHOUT that CHECK FAILs and explicitly reports that the hand
# INSERT was accepted; a MUTANT copy of the gate whose refusal branch is
# inverted no longer reports it. The mutation flips the CONDITION the check
# asserts (§1.1), it does not merely reformat output.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 every sub-case behaved as required · 1 at least one did not.
#
# Classification: universal (§11.4.17).

set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_guard_verdict_machine_written.sh"
D="$(mktemp -d)"; trap 'rm -rf "${D:?}"' EXIT
fail_count=0
note() { echo "MUTATION-TEST: $*"; }
run() { bash "$@" >"$D/out" 2>&1; }

seed() {  # seed <db> guarded|unguarded
    local check=""
    [ "$1" = "" ] && :
    if [ "$2" = "guarded" ]; then
        check=", CHECK (written_by = 'harness')"
    fi
    sqlite3 "$1" "
      CREATE TABLE guard_registry (guard_id TEXT PRIMARY KEY, item_id TEXT);
      CREATE TABLE verdicts (verdict_id INTEGER PRIMARY KEY, guard_id TEXT, item_id TEXT,
        polarity TEXT, exit_code INTEGER, artifact_fingerprint TEXT, evidence_class TEXT,
        evidence_path TEXT, iterations INTEGER DEFAULT 1, written_by TEXT NOT NULL DEFAULT 'harness'$check);
      INSERT INTO guard_registry VALUES ('g1','ITEM-1');
      INSERT INTO verdicts (guard_id,item_id,polarity,exit_code,artifact_fingerprint,evidence_class,evidence_path)
        VALUES ('g1','ITEM-1','RED',1,'fp','source','docs/ev.txt');"
}

seed "$D/good.db" guarded
if run "$gate" --root "$D" --db "$D/good.db"; then note "golden-good PASSED as required"
else note "golden-good FAILED unexpectedly"; cat "$D/out"; fail_count=$((fail_count+1)); fi

seed "$D/bad.db" unguarded
if run "$gate" --root "$D" --db "$D/bad.db"; then
    note "golden-bad INCORRECTLY PASSED"; cat "$D/out"; fail_count=$((fail_count+1))
else
    if grep -qF "ACCEPTED a written_by='hand' verdict" "$D/out"; then
        note "golden-bad correctly FAILED: the store accepted a hand-written verdict"
    else
        note "golden-bad FAILED but did not report the accepted hand write"; cat "$D/out"; fail_count=$((fail_count+1))
    fi
fi

# ── the mutation: invert the refusal CONDITION ─────────────────────────────
mut="$D/mutant.sh"
sed 's/^if ins hand needle-fp; then$/if ! ins hand needle-fp; then/' "$gate" > "$mut"
if cmp -s "$gate" "$mut"; then note "MUTATION DID NOT APPLY — fix the sed"; fail_count=$((fail_count+1)); fi
run "$mut" --root "$D" --db "$D/bad.db"
if grep -qF "ACCEPTED a written_by='hand' verdict" "$D/out"; then
    note "MUTANT STILL REPORTED the accepted hand write — the check is decoration (§1.1)"
    fail_count=$((fail_count+1))
else
    note "mutant no longer reports the accepted hand write — the refusal branch was load-bearing"
fi

if run "$gate" --root "$D" --db "$D/good.db"; then note "restore PASSED as required"
else note "restore FAILED"; cat "$D/out"; fail_count=$((fail_count+1)); fi

if [ "$fail_count" -ne 0 ]; then echo "MUTATION-TEST: FAIL ($fail_count sub-case(s))"; exit 1; fi
echo "MUTATION-TEST: PASS"; exit 0
