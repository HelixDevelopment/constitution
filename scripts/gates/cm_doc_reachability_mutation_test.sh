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
#   M6  the gate's instrument is moved back under `--root` (the 2026-11-26 defect)
#                                                  -> the mutant refuses (3) on a
#                                                     consumer fixture while the real
#                                                     gate FAILs (1), so the suite can
#                                                     TELL them apart and reinstating
#                                                     the defect fails M1/M6
#   M7a a --root run names the absolute tree it measured
#   M7b a default run names that tree AND says it was default-chosen
#   M8  a consumer with zero reachable docs        -> BLIND (2), tree named
#   G0  golden-FALSE: the real repository           -> PASS (the gate is not a
#                                                     always-fail instrument either)
#
# M3/M4/M8 are the §11.4.201(6)/§11.4.201(7) FALSE-NULL guards: the defect this gate
# exists to prevent is a silent green over an unmeasured corpus, so a blind instrument
# MUST produce a distinct verdict from a clean one. M6/M7 guard the 2026-11-26
# instrument-under-`--root` defect, where the gate measured one tree and reported on
# another (or refused a real consumer outright).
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
cleanup() { [ -n "${work:-}" ] && [ -d "$work" ] && rm -rf -- "${work:?}"; }
trap cleanup EXIT

# Build a minimal but REAL fixture. Deliberately it does NOT ship scripts/testing/:
# that is the CONSUMER shape, and it is the shape that exposed the defect this test now
# pins — an instrument resolved under --root cannot measure a tree that has no
# instrument, which is every consumer.
mkfixture() {
    local d="$1"
    mkdir -p "$d/docs"
    printf '# Fixture project\n\n- [a](docs/a.md)\n' > "$d/README.md"
    printf '# Doc A\n\nReachable from the README.\n' > "$d/docs/a.md"
}

run_gate() { bash "$gate" --root "$1" --quiet >/dev/null 2>&1; echo $?; }
run_gate_out() { bash "$gate" --root "$1" --quiet 2>&1; }

# A mutant gate must live in a SHADOW GATE-REPO of its own, because the gate resolves
# its instrument relative to ITSELF (that is the fix). Dropping a mutant anywhere else
# makes it fail for the wrong reason — which is exactly how a mutation test lies.
# Layout: <shadow>/scripts/gates/<gate> + <shadow>/scripts/testing/<instrument>.
mk_gate_shadow() {
    local d="$1" src="$2"
    mkdir -p "$d/scripts/gates" "$d/scripts/testing"
    cp "$src" "$d/scripts/gates/cm_doc_reachability.sh"
    cp "$instrument" "$d/scripts/testing/doc_reachability_report.py"
    echo "$d/scripts/gates/cm_doc_reachability.sh"
}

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
f3="$work/f3"; mkdir -p "$f3"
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
mutant="$work/mut5.sh"
cp "$gate" "$mutant"
# Make the FAIL branch unreachable: force the orphan comparison to never trigger.
sed -i 's/if \[ "\$orphans" -gt "\$max_orphans" \]; then/if false; then/' "$mutant"
if grep -q 'if false; then' "$mutant"; then
    mutant_gate="$(mk_gate_shadow "$work/mut5" "$mutant")"
    rc=$(bash "$mutant_gate" --root "$f1" --quiet >/dev/null 2>&1; echo $?)
    # f1 currently has NO orphan (M2 removed it), so re-plant for the mutation check.
    printf '# Orphan2\n\nunreferenced\n' > "$f1/docs/orphan2.md"
    rc=$(bash "$mutant_gate" --root "$f1" --quiet >/dev/null 2>&1; echo $?)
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
# ── M6: the paired §1.1 mutation for the STAR GATE-SIDE DEFECT ───────────────
# The defect: the instrument was resolved under --root, so a consumer (which ships no
# scripts/testing/) could not be measured at all, and a bare run quietly measured the
# constitution instead. The mutation reintroduces exactly that line and asserts the
# suite's own consumer-shaped cases can TELL THE DIFFERENCE.
f6="$work/f6"; mkfixture "$f6"; printf '# Orphan\n\nunreferenced\n' > "$f6/docs/orphan.md"
rc=$?
mut6="$work/mut6.sh"
cp "$gate" "$mut6"
# Re-introduce the defect verbatim: swap the gate-owned instrument for the measured tree's.
sed -i 's|^tool="\$gate_repo/scripts/testing/doc_reachability_report.py"$|tool="$root/scripts/testing/doc_reachability_report.py"|' "$mut6"
if grep -q '^tool="\$root/scripts/testing/doc_reachability_report.py"$' "$mut6"; then
    mutant6_gate="$(mk_gate_shadow "$work/mut6" "$mut6")"
    # The mutant's OWN tool path is now under --root, so remove the shadow instrument
    # proof: the fixture has no scripts/testing/ by construction, so the mutant refuses.
    rc_mut=$(bash "$mutant6_gate" --root "$f6" --quiet >/dev/null 2>&1; echo $?)
    rc_real=$(bash "$gate" --root "$f6" --quiet >/dev/null 2>&1; echo $?)
    if [ "$rc_mut" = 3 ] && [ "$rc_real" = 1 ]; then
        ok "M6 instrument-under---root mutation -> mutant USAGE(3) on a consumer fixture while the real gate FAILs(1): the suite discriminates, so reinstating the defect breaks M1/M6"
    else
        notok "M6 discrimination failed: mutant rc=$rc_mut (expected 3), real gate rc=$rc_real (expected 1)"
    fi
else
    notok "M6 could not construct the instrument-under---root mutation (the tool= line changed — update this test with the gate)"
fi

# ── M7: a blind verdict about ONE tree is never reported as a verdict about ANOTHER ─
# Every verdict must name the ABSOLUTE tree it measured, and the default run must say
# that it measured the tree owning the gate. Silence here is the silent substitution.
out7=$(run_gate_out "$f6")
if printf '%s' "$out7" | grep -qF "measuring root=$f6"; then
    ok "M7a --root run names the absolute tree it measured"
else
    notok "M7a --root run did not name $f6 as the measured tree"
fi
out7d=$(bash "$gate" --quiet 2>&1)
if printf '%s' "$out7d" | grep -qF "measuring root=$repo" && printf '%s' "$out7d" | grep -qi 'default'; then
    ok "M7b default run names the tree it measured AND says the tree was chosen by default (no silent substitution)"
else
    notok "M7b default run did not name $repo as a default-chosen tree"
fi

# ── M8: a consumer with ZERO documents is BLIND and SAYS it measured zero ────
f8="$work/f8"; mkdir -p "$f8"; printf '# Only the entry doc, nothing to reach\n' > "$f8/README.md"
out8=$(run_gate_out "$f8")
rc8=$(run_gate "$f8")
if [ "$rc8" = 2 ] && printf '%s' "$out8" | grep -qF "root=$f8"; then
    ok "M8 zero-document consumer -> BLIND(2) and the message names the measured tree with zero documents (§11.4.201(7) control needle)"
else
    notok "M8 zero-document consumer -> rc=$rc8, expected 2 with the measured tree named"
fi

echo
echo "RESULT: $([ "$fail" -eq 0 ] && echo PASS || echo FAIL) $pass passed, $fail failed"
[ "$fail" -eq 0 ]
