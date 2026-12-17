#!/usr/bin/env bash
# cm_regression_guard_registered_mutation_test.sh — §1.1 paired mutation test
# for CM-REGRESSION-GUARD-REGISTERED.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves C3 (executability) is load-bearing: a golden-GOOD registry whose guard
# is executable PASSes, a golden-BAD registry whose guard_path exists but is NOT
# executable FAILs citing C3, and a MUTANT copy of the gate whose executability
# test is removed no longer reports C3. A non-executable guard is the
# §11.4.115(F) "structurally unable to run" defect, so a gate that cannot see it
# would be decoration (§1.1).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 every sub-case behaved as required · 1 at least one did not.
#
# Classification: universal (§11.4.17).

set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_regression_guard_registered.sh"
D="$(mktemp -d)"; trap 'rm -rf "${D:?}"' EXIT
fail_count=0
note() { echo "MUTATION-TEST: $*"; }
run() { bash "$@" >"$D/out" 2>&1; }

mkdir -p "$D/root/scripts"
printf '#!/bin/sh\nexit 1\n' > "$D/root/scripts/rec.sh"; chmod +x "$D/root/scripts/rec.sh"
printf '#!/bin/sh\nexit 1\n' > "$D/root/scripts/guard.sh"
seed() {  # seed <db> <guard-mode-executable|non-executable>
    chmod +x "$D/root/scripts/guard.sh"
    [ "$2" = "executable" ] || chmod -x "$D/root/scripts/guard.sh"
    sqlite3 "$1" "
      CREATE TABLE verdicts (verdict_id INTEGER PRIMARY KEY, guard_id TEXT, item_id TEXT,
                             polarity TEXT, artifact_fingerprint TEXT);
      CREATE TABLE guard_registry (guard_id TEXT, item_id TEXT, guard_path TEXT,
                                   feature_class TEXT, registered_by TEXT);
      INSERT INTO guard_registry VALUES ('g1','ITEM-1','scripts/guard.sh','runtime','scripts/rec.sh');
      INSERT INTO verdicts (guard_id,item_id,polarity,artifact_fingerprint)
        VALUES ('g1','ITEM-1','RED','fp-red');"
}

seed "$D/good.db" executable
if run "$gate" --root "$D/root" --db "$D/good.db"; then note "golden-good PASSED as required"
else note "golden-good FAILED unexpectedly"; cat "$D/out"; fail_count=$((fail_count+1)); fi

seed "$D/bad.db" non-executable
if run "$gate" --root "$D/root" --db "$D/bad.db"; then
    note "golden-bad INCORRECTLY PASSED"; cat "$D/out"; fail_count=$((fail_count+1))
else
    if grep -qF "C3 " "$D/out"; then note "golden-bad correctly FAILED citing C3"
    else note "golden-bad FAILED but did not cite C3"; cat "$D/out"; fail_count=$((fail_count+1)); fi
fi

# ── the mutation: drop the executability half of the C3 CONDITION ─────────
mut="$D/mutant.sh"
sed 's/if \[ ! -e "\$f" \] || \[ ! -x "\$f" \]; then n=\$((n + 1)); fi/if [ ! -e "$f" ]; then n=$((n + 1)); fi/' \
    "$gate" > "$mut"
if cmp -s "$gate" "$mut"; then note "MUTATION DID NOT APPLY — fix the sed"; fail_count=$((fail_count+1)); fi
if run "$mut" --root "$D/root" --db "$D/bad.db"; then
    note "mutant no longer catches a non-executable guard — C3 is load-bearing"
else
    if grep -qF "C3 " "$D/out"; then
        note "MUTANT STILL CAUGHT C3 — the check is decoration (§1.1)"; fail_count=$((fail_count+1))
    else
        note "mutant fails elsewhere but no longer cites C3 — executability predicate was load-bearing"
    fi
fi

chmod +x "$D/root/scripts/guard.sh"   # restore the fixture bit the bad seed cleared
if run "$gate" --root "$D/root" --db "$D/good.db"; then note "restore PASSED as required"
else note "restore FAILED"; cat "$D/out"; fail_count=$((fail_count+1)); fi

if [ "$fail_count" -ne 0 ]; then echo "MUTATION-TEST: FAIL ($fail_count sub-case(s))"; exit 1; fi
echo "MUTATION-TEST: PASS"; exit 0
