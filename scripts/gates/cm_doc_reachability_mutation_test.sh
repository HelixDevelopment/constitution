#!/usr/bin/env bash
# cm_doc_reachability_mutation_test.sh — paired §1.1 mutation test for CM-DOC-REACHABILITY.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §1.1 forbids a gate that cannot fail. This test proves CM-DOC-REACHABILITY is
# load-bearing in BOTH directions plus the direction everyone forgets — the blind
# one. Every case below mutates exactly one condition and asserts the gate's verdict
# flips accordingly:
#
#   M1  an unreferenced document is planted        -> FAIL (exit 1)
#   M2  that document is removed                   -> PASS (exit 0)
#   M3  the corpus is emptied                      -> BLIND (exit 2), never PASS
#   M4  the start document is deleted              -> BLIND (exit 2), never PASS
#   M5  the gate itself is mutated to always-pass  -> the M1 verdict stops flipping,
#                                                     so THIS test fails (the gate
#                                                     is not decoration)
#   G0  golden-FALSE: the real repository           -> PASS (the gate is not a
#                                                     always-fail instrument either)
#
# M3/M4 are the §11.4.201(6) FALSE-NULL guards: the defect this gate exists to
# prevent is a silent green over an unmeasured corpus, so a blind instrument MUST
# produce a distinct verdict from a clean one.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash tests/gates/cm_doc_reachability_mutation_test.sh
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   The repository this file lives in (the real corpus is used for G0).
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   One `ok`/`NOT ok` line per assertion, a summary, and:
#   exit 0  all assertions passed
#   exit 1  at least one assertion failed
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Builds throwaway fixtures under `mktemp -d` and removes them on exit. Never
#   touches the real corpus (G0 only READS it). Temp paths are registered for
#   cleanup through a subshell-safe guard.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, python3, mktemp, the gate under test, and the reachability instrument.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   scripts/gates/cm_doc_reachability.sh — the gate under test
#   docs/scripts/cm_doc_reachability.md  — the companion guide
#   §1.1 paired mutation · §11.4.201(6) false-null · §11.4.273 control needle
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo="$(cd "$here/../.." && pwd)"
gate="$repo/scripts/gates/cm_doc_reachability.sh"
instrument="$repo/scripts/testing/doc_reachability_report.py"

pass=0 fail=0
ok()   { echo "ok     - $1"; pass=$((pass+1)); }
notok(){ echo "NOT ok - $1"; fail=$((fail+1)); }

[ -f "$gate" ] || { echo "NOT ok - gate missing: $gate"; echo "RESULT: FAIL 0 passed, 1 failed"; exit 1; }
[ -f "$instrument" ] || { echo "NOT ok - instrument missing: $instrument"; echo "RESULT: FAIL 0 passed, 1 failed"; exit 1; }

work="$(mktemp -d "${TMPDIR:-/tmp}/cmdocrch.XXXXXX")" || { echo "NOT ok - mktemp failed"; exit 1; }
cleanup() { [ -n "${work:-}" ] && [ -d "$work" ] && rm -rf -- "$work"; }
trap cleanup EXIT

# Build a minimal but REAL fixture: the gate consumes the actual instrument, so the
# fixture must look enough like a project for the instrument to walk it.
mkfixture() {
    local d="$1"
    mkdir -p "$d/scripts/testing" "$d/docs"
    cp "$instrument" "$d/scripts/testing/doc_reachability_report.py"
    printf '# Fixture project\n\n- [a](docs/a.md)\n' > "$d/README.md"
    printf '# Doc A\n\nReachable from the README.\n' > "$d/docs/a.md"
}

run_gate() { bash "$gate" --root "$1" --quiet >/dev/null 2>&1; echo $?; }

# ── G0: golden-FALSE on the real corpus ──────────────────────────────────────
rc=$(bash "$gate" --quiet >/dev/null 2>&1; echo $?)
if [ "$rc" = 0 ]; then ok "G0 golden-FALSE: the real repository PASSes (the gate is not always-fail)"; else notok "G0 golden-FALSE: real repository returned rc=$rc, expected 0"; fi

# ── M1: plant an unreferenced document -> FAIL ──────────────────────────────
f1="$work/f1"; mkfixture "$f1"
printf '# Orphan\n\nNobody links to me.\n' > "$f1/docs/orphan.md"
rc=$(run_gate "$f1")
if [ "$rc" = 1 ]; then ok "M1 unreferenced document -> FAIL (rc=1)"; else notok "M1 unreferenced document -> rc=$rc, expected 1 (gate did not catch an orphan)"; fi

# ── M2: remove it -> PASS ───────────────────────────────────────────────────
rm -f "$f1/docs/orphan.md"
rc=$(run_gate "$f1")
if [ "$rc" = 0 ]; then ok "M2 orphan removed -> PASS (rc=0)"; else notok "M2 orphan removed -> rc=$rc, expected 0 (gate stuck FAIL)"; fi

# ── M3: empty corpus -> BLIND, never PASS ───────────────────────────────────
f3="$work/f3"; mkdir -p "$f3/scripts/testing"
cp "$instrument" "$f3/scripts/testing/doc_reachability_report.py"
printf '# Empty scope\n' > "$f3/README.md"
rc=$(run_gate "$f3")
if [ "$rc" = 2 ]; then ok "M3 empty corpus -> BLIND (rc=2), not PASS"; else notok "M3 empty corpus -> rc=$rc, expected 2 (a blind instrument reported green)"; fi

# ── M4: start document deleted -> BLIND, never PASS ─────────────────────────
f4="$work/f4"; mkfixture "$f4"
rm -f "$f4/README.md"
rc=$(run_gate "$f4")
if [ "$rc" = 2 ]; then ok "M4 missing start document -> BLIND (rc=2), not PASS"; else notok "M4 missing start document -> rc=$rc, expected 2"; fi

# ── M5: mutate the GATE to always-pass -> M1 must stop catching ─────────────
# This is the mutation that proves the gate, not just the instrument, is tested.
mutant="$work/gate_mutant.sh"
cp "$gate" "$mutant"
# Make the FAIL branch unreachable: force the orphan comparison to never trigger.
sed -i 's/if \[ "\$orphans" -gt "\$max_orphans" \]; then/if false; then/' "$mutant"
if grep -q 'if false; then' "$mutant"; then
    rc=$(bash "$mutant" --root "$f1" --quiet >/dev/null 2>&1; echo $?)
    # f1 currently has NO orphan (M2 removed it), so re-plant for the mutation check.
    printf '# Orphan2\n\nunreferenced\n' > "$f1/docs/orphan2.md"
    rc=$(bash "$mutant" --root "$f1" --quiet >/dev/null 2>&1; echo $?)
    if [ "$rc" = 0 ]; then
        ok "M5 gate mutated to always-pass -> returns 0 on a corpus with an orphan, so THIS test's M1 assertion is what catches it"
    else
        notok "M5 gate mutation did not take effect (rc=$rc) — the gate's FAIL branch may be unreachable by other means"
    fi
    # And the real gate must still catch the same corpus.
    rc=$(bash "$gate" --root "$f1" --quiet >/dev/null 2>&1; echo $?)
    if [ "$rc" = 1 ]; then ok "M5b real gate still FAILs the same corpus the mutant passed (discriminating)"; else notok "M5b real gate returned rc=$rc on a corpus with an orphan"; fi
else
    notok "M5 could not construct the gate mutation (FAIL branch text changed — update this test with the gate)"
fi

echo
echo "RESULT: $([ "$fail" -eq 0 ] && echo PASS || echo FAIL) $pass passed, $fail failed"
[ "$fail" -eq 0 ]
