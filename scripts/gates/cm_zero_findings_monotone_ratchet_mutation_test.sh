#!/usr/bin/env bash
# cm_zero_findings_monotone_ratchet_mutation_test.sh — §1.1 paired mutation
# test for cm_zero_findings_monotone_ratchet.sh (§11.4.261(C) —
# CM-ZERO-FINDINGS-MONOTONE-RATCHET).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is genuinely load-bearing (§1.1): golden-good PASSes, each
# distinct violation class correctly FAILs with the right reason, restore
# PASSes again, and a false-positive guard is exercised (a live count
# EXACTLY EQUAL to its ratchet ceiling MUST PASS — the invariant is <=, not
# <; a gate that refuses on equality is a FAIL-bluff, §11.4.201(1)). All work
# happens in a disposable mktemp -d scratch tree (§11.4.84).
#
# ── Sub-cases ────────────────────────────────────────────────────────────────
#   T1 — golden-GOOD (every class's live count strictly under its ceiling)
#        PASSES.
#   T2 — mutation: add findings so one class's live count EXCEEDS its
#        ceiling -> FAILs reason=RATCHET_EXCEEDED.
#   T3 — restore -> PASSES again.
#   T4 — mutation: a finding of a class with NO ratchet-snapshot entry at all
#        -> FAILs reason=UNRATCHETED_CLASS_PRESENT (implicit ceiling 0).
#   T5 — restore.
#   T6 — mutation: the ratchet-snapshot file is deleted entirely ->
#        FAILs reason=RATCHET_SNAPSHOT_MISSING (a hard FAIL, never BLIND).
#   T7 — restore.
#   T8 — FALSE-POSITIVE GUARD: a class's live count is set EXACTLY EQUAL to
#        its ratchet ceiling -> the gate MUST PASS (the invariant is <=, not
#        <; refusing on exact equality would be a FAIL-bluff §11.4.201(1)).
#   T9 — restore -> PASSES again (gate not stuck after the boundary case).
#   T10 — the RETIRED bare `TOTAL` ceiling key -> FAILs
#        reason=LEGACY_TOTAL_KEY_AMBIGUOUS (that key does not record which
#        metric its number meant, so it is refused rather than guessed).
#   T11 — SEPARATION, load-bearing: register rows (`gap`) push
#        UNIMPLEMENTED_GATE_DEBT over its ceiling while CODE_TOTAL stays at 0
#        -> the gate MUST FAIL citing UNIMPLEMENTED_GATE_DEBT and MUST NOT
#        report CODE_TOTAL exceeded.
#   T12 — SEPARATION, false-positive guard: the SAME register rows under a
#        debt ceiling that admits them, CODE_TOTAL ceiling 0 -> MUST PASS
#        (promise-list debt never fails the code metric, §11.4.201(1)).
#   T13 — SEPARATION, the other direction: code rows push CODE_TOTAL over its
#        ceiling while the debt ceiling has headroom -> MUST FAIL citing
#        CODE_TOTAL only.
#   T14 — the class-kind registry is deleted -> FAILs
#        reason=CLASS_KINDS_MISSING (never a silently merged single total).
#
# ── The two CLASSES of sub-case, and why both are required (§11.4.249) ──────
# T1-T14 and L1/L2 are ARTEFACT-class: they mutate the ledger, the ratchet
# snapshot, the class-kind registry, or (L1/L2) replace the measurement
# INSTRUMENT with a stub. All of them prove the gate is falsifiable about its
# INPUTS. None of them proves those inputs are the right ones: mutate the
# artefact the gate reads and gate + mutation test change together, so every
# case passes while the gate still cannot tell a clean tree from a stale ledger
# (measured 2026-12-06: ledger 1311 == the ceiling, PASS by construction, while
# the tree carried 1899). That is §11.4.249's third collapse — gate = verifier —
# and it is invisible to an artefact-class mutation test. Full analysis:
# docs/research/root_cause_mistake_pattern.md §3.2.
#
# C1-C6 are CONDITION-class: they mutate the TREE (the thing the gate is about)
# and leave the checked-in ledger UNTOUCHED, so the only way the gate can report
# the change is by actually MEASURING the tree. The sweep used in that tree is a
# byte copy of this repository's REAL sweep, never a stub: C2/C4/C5 fail if the
# copy is replaced by a sweep that emits nothing, and C1 fails if it emits a
# constant, so both directions of a substituted instrument are covered.
#
#   C1 — golden-GOOD on a REAL tree: clean scratch tree + a green stale ledger
#        -> live-tree mode PASSES (the baseline that makes C2 non-vacuous).
#   C2 — THE CONDITION MUTATION: plant ONE real finding (a `SHORTCOMING:`
#        marker in a .sh file) in the tree; the checked-in ledger is NOT
#        touched -> live-tree mode FAILs reason=RATCHET_EXCEEDED class=
#        'shortcoming', while `--from-ledger` on the SAME tree still PASSES.
#        The FAIL can only have come from the tree. The case also asserts the
#        real sweep's own ledger names the planted file, so the verdict is
#        traceable to the DETECTOR, not to the gate's arithmetic.
#   C3 — restore (planted file removed) -> live-tree mode PASSES again.
#   C4 — the METRIC axis reads the tree too: per-class headroom (ceiling 5) but
#        CODE_TOTAL 0; one planted real finding -> FAIL citing
#        metric='CODE_TOTAL' and NOT the per-class check.
#   C5 — an UN-RATCHETED class appears in the TREE (a `scripts/*.sh` with no
#        `set -u`), with no weak_spot row in the snapshot -> FAIL
#        reason=UNRATCHETED_CLASS_PRESENT.
#   C6 — THE REVERSE DIRECTION: the ledger claims 3 shortcomings (a stale RED
#        ledger) while the tree is clean -> live-tree mode PASSES and
#        `--from-ledger` FAILs. A stale artefact can neither manufacture a
#        failure nor hide one.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_zero_findings_monotone_ratchet_mutation_test.sh
#
#   GATE_UNDER_TEST=<path>  run this suite against a COPY of the gate instead of
#     the sibling script. This is how the condition-class cases are proved
#     load-bearing: point it at a copy whose live-tree read is removed (e.g.
#     `live=0` forced at the top) and C2/C4/C5/C6 MUST then FAIL, while a copy
#     with the read intact passes every case. Never used by the normal run.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every sub-case behaved as required (gate is genuinely load-bearing).
#   1 — at least one sub-case behaved incorrectly (gate is decoration or broken).
#
# Classification: universal (§11.4.17).

set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
repo_root="$(cd "${here}/../.." && pwd)"
gate="${GATE_UNDER_TEST:-${here}/cm_zero_findings_monotone_ratchet.sh}"
sweep_src="${repo_root}/scripts/audit/zero_findings_sweep.sh"

D="$(mktemp -d)"
C=""
trap 'rm -rf -- "${D:?}"; [ -n "${C:-}" ] && rm -rf -- "$C"' EXIT
mkdir -p "$D/docs/findings"
LEDGER="$D/docs/findings/zero_findings_ledger.jsonl"
RATCHET="$D/docs/findings/zero_findings_ratchet.tsv"
KINDS="$D/docs/findings/zero_findings_class_kinds.tsv"

# The class-kind registry is REQUIRED by the gate (the code-vs-register split).
# `gap` is the register class; everything else is a codebase class.
mk_kinds() {
    cat > "$KINDS" << 'FIXTURE_EOF'
# class	kind
gap	register
shortcomings	code
weak_spot	code
FIXTURE_EOF
}
mk_kinds

fail_count=0
notes=0                      # every sub-case emits exactly one note; the
                             # summary line is DERIVED from it, never hand-typed
note() { notes=$((notes + 1)); echo "MUTATION-TEST: $*"; }

run_gate() {
    # --from-ledger: this suite fabricates ledgers under a temp --root that has no
    # sweep, so it exercises the COMPARISON logic. Live-tree mode is covered
    # separately by L1 below, which plants a real sweep.
    bash "$gate" --root "$D" \
        --from-ledger \
        --ledger docs/findings/zero_findings_ledger.jsonl \
        --ratchet docs/findings/zero_findings_ratchet.tsv \
        --class-kinds docs/findings/zero_findings_class_kinds.tsv
}

expect_pass() {
    local label="$1"
    local out; out="$(run_gate 2>&1)"; local rc=$?
    if [ "$rc" -eq 0 ]; then
        note "$label PASSED as required"
    else
        note "$label FAILED unexpectedly (should have PASSed) — output:"
        echo "$out"
        fail_count=$((fail_count + 1))
    fi
}

expect_fail() {
    local label="$1" grep_for="$2"
    local out; out="$(run_gate 2>&1)"; local rc=$?
    if [ "$rc" -eq 0 ]; then
        note "$label INCORRECTLY PASSED (should have FAILed) — output:"
        echo "$out"
        fail_count=$((fail_count + 1))
    else
        if echo "$out" | grep -qF "$grep_for"; then
            note "$label correctly FAILED citing '$grep_for'"
        else
            note "$label FAILED but did NOT cite expected reason '$grep_for' — output:"
            echo "$out"
            fail_count=$((fail_count + 1))
        fi
    fi
}

# Golden-good ledger: 1 shortcomings finding (ceiling 2, headroom), 2
# weak_spot findings (ceiling 3, headroom) -- both strictly under ceiling.
mk_ledger_good() {
    cat > "$LEDGER" << 'FIXTURE_EOF'
{"finding_id":"F1","class":"shortcomings","status":"tracked","tracker_ref":"ATM-1","mitigation_evidence":"docs/a.md"}
{"finding_id":"F2","class":"weak_spot","status":"tracked","tracker_ref":"ATM-2","mitigation_evidence":"docs/b.md"}
{"finding_id":"F3","class":"weak_spot","status":"closed","mitigation_evidence":"qa-results/c.log"}
FIXTURE_EOF
}
mk_ratchet_good() {
    cat > "$RATCHET" << 'FIXTURE_EOF'
shortcomings	2
weak_spot	3
CODE_TOTAL	5
UNIMPLEMENTED_GATE_DEBT	0
FIXTURE_EOF
}

mk_ledger_good
mk_ratchet_good

# ---- T1 golden-GOOD ----
expect_pass "T1 golden-GOOD (every class strictly under its ceiling)"

# ---- T2 mutation: push shortcomings over its ceiling (2) ----
cat > "$LEDGER" << 'FIXTURE_EOF'
{"finding_id":"F1","class":"shortcomings","status":"tracked","tracker_ref":"ATM-1","mitigation_evidence":"docs/a.md"}
{"finding_id":"F1b","class":"shortcomings","status":"tracked","tracker_ref":"ATM-1b","mitigation_evidence":"docs/a2.md"}
{"finding_id":"F1c","class":"shortcomings","status":"tracked","tracker_ref":"ATM-1c","mitigation_evidence":"docs/a3.md"}
{"finding_id":"F2","class":"weak_spot","status":"tracked","tracker_ref":"ATM-2","mitigation_evidence":"docs/b.md"}
FIXTURE_EOF
expect_fail "T2 mutation (shortcomings live=3 exceeds ceiling=2)" "reason=RATCHET_EXCEEDED"

# ---- T3 restore ----
mk_ledger_good
expect_pass "T3 restore (gate re-evaluates live, not stuck FAIL)"

# ---- T4 mutation: an un-ratcheted class appears (no entry in ratchet snapshot) ----
cat > "$LEDGER" << 'FIXTURE_EOF'
{"finding_id":"F1","class":"shortcomings","status":"tracked","tracker_ref":"ATM-1","mitigation_evidence":"docs/a.md"}
{"finding_id":"F4","class":"brand_new_danger_zone_class","status":"tracked","tracker_ref":"ATM-4","mitigation_evidence":"docs/d.md"}
FIXTURE_EOF
expect_fail "T4 mutation (un-ratcheted class present, implicit ceiling 0)" "reason=UNRATCHETED_CLASS_PRESENT"

# ---- T5 restore ----
mk_ledger_good
expect_pass "T5 restore"

# ---- T6 mutation: ratchet-snapshot deleted entirely ----
rm -f "$RATCHET"
expect_fail "T6 mutation (ratchet-snapshot deleted -- hard FAIL not BLIND)" "reason=RATCHET_SNAPSHOT_MISSING"

# ---- T7 restore ----
mk_ratchet_good
expect_pass "T7 restore"

# ---- T8 FALSE-POSITIVE GUARD: live count EXACTLY EQUAL to ceiling MUST PASS ----
# shortcomings ceiling is 2; set live shortcomings count to exactly 2.
cat > "$LEDGER" << 'FIXTURE_EOF'
{"finding_id":"F1","class":"shortcomings","status":"tracked","tracker_ref":"ATM-1","mitigation_evidence":"docs/a.md"}
{"finding_id":"F1b","class":"shortcomings","status":"tracked","tracker_ref":"ATM-1b","mitigation_evidence":"docs/a2.md"}
FIXTURE_EOF
expect_pass "T8 false-positive guard (live shortcomings count == ceiling exactly -- <=, not <, MUST PASS)"

# ---- T9 restore -> PASSES again ----
mk_ledger_good
mk_ratchet_good
expect_pass "T9 restore after boundary case (gate not stuck)"

# ---- T10 mutation: the retired bare `TOTAL` ceiling key ----
cat > "$RATCHET" << 'FIXTURE_EOF'
shortcomings	2
weak_spot	3
TOTAL	5
FIXTURE_EOF
expect_fail "T10 mutation (retired bare TOTAL key -- ambiguous metric)" "reason=LEGACY_TOTAL_KEY_AMBIGUOUS"
mk_ratchet_good
expect_pass "T10b restore"

# ---- T11/T12/T13 the CODE / REGISTER separation is load-bearing -------------
# T11: two register rows (`gap`) with CODE_TOTAL ceiling 0 and debt ceiling 1.
# The debt metric must be the one that fails; the code metric must NOT.
mk_register_debt_ledger() { # $1 = number of gap rows
    : > "$LEDGER"
    local i=0
    while [ "$i" -lt "$1" ]; do
        printf '{"finding_id":"G%s","class":"gap","status":"tracked","tracker_ref":"OWED-GATE-%s","mitigation_evidence":"scripts/gates/gate_ledger_deferrals.tsv"}\n' "$i" "$i" >> "$LEDGER"
        i=$((i + 1))
    done
}
mk_code_ledger() { # $1 = number of shortcomings (code) rows
    : > "$LEDGER"
    local i=0
    while [ "$i" -lt "$1" ]; do
        printf '{"finding_id":"C%s","class":"shortcomings","status":"tracked","tracker_ref":"ATM-%s","mitigation_evidence":"docs/a.md"}\n' "$i" "$i" >> "$LEDGER"
        i=$((i + 1))
    done
}
mk_separation_ratchet() { # $1 = CODE_TOTAL ceiling, $2 = UNIMPLEMENTED_GATE_DEBT ceiling, $3 = `gap` per-class ceiling (default: $2)
    # The per-class rows mirror the metric ceilings BY DEFAULT, so the per-class
    # rule (an un-ratcheted class tolerates zero) is not what fails these cases —
    # the metric axis is (that is the whole point of T11/T12/T13). T11 raises the
    # `gap` per-class ceiling above its metric ceiling on purpose, so the ONLY
    # failure it can produce is the metric one.
    local gap_max="${3:-$2}"
    cat > "$RATCHET" << FIXTURE_EOF
gap	${gap_max}
shortcomings	$1
CODE_TOTAL	$1
UNIMPLEMENTED_GATE_DEBT	$2
FIXTURE_EOF
}

mk_register_debt_ledger 2
mk_separation_ratchet 0 1 2
sep_out="$(run_gate 2>&1)"; sep_rc=$?
if [ "$sep_rc" -ne 0 ] \
   && printf '%s' "$sep_out" | grep -q "metric='UNIMPLEMENTED_GATE_DEBT' reason=RATCHET_EXCEEDED" \
   && ! printf '%s' "$sep_out" | grep -q "metric='CODE_TOTAL' reason=RATCHET_EXCEEDED"; then
    note "T11 PASSED (register debt breached ITS ceiling; CODE_TOTAL was NOT touched by the promise-list rows)"
else
    note "T11 FAILED (rc=$sep_rc; expected only UNIMPLEMENTED_GATE_DEBT to exceed its ceiling) -- output:"
    echo "$sep_out"
    fail_count=$((fail_count + 1))
fi

# T12 false-positive guard: the same promise-list debt within ITS ceiling and a
# zero code ceiling MUST PASS -- register rows are not code findings.
mk_register_debt_ledger 2
mk_separation_ratchet 0 2
expect_pass "T12 false-positive guard (register debt within its own ceiling never fails CODE_TOTAL=0)"

# T13 the other direction: code rows must fail the CODE metric and only it.
mk_code_ledger 3
mk_separation_ratchet 2 99
expect_fail "T13 mutation (code rows exceed CODE_TOTAL)" "metric='CODE_TOTAL' reason=RATCHET_EXCEEDED"

# ---- T14 mutation: the class-kind registry deleted --------------------------
mk_ledger_good
mk_ratchet_good
rm -f "$KINDS"
expect_fail "T14 mutation (class-kind registry deleted -- split not guessable)" "reason=CLASS_KINDS_MISSING"
mk_kinds
expect_pass "T14b restore (registry back)"

# ---- L1/L2 live-tree mode: prove the gate INVOKES a sweep, not that the sweep
# ---- measures the tree ----------------------------------------------------
# CLASSIFICATION (§11.4.249, stated so the coverage is not overclaimed): L1 and
# L2 are ARTEFACT-class. They substitute the measurement INSTRUMENT — the sweep
# is replaced by a stub that emits a chosen count — so they prove the gate
# forwards the live path's output into the comparison. They do NOT prove the
# sweep reads the tree: a stub answers whatever it is told. The CONDITION-class
# proof (a real finding planted in a real tree, detected by this repository's
# REAL sweep with the ledger untouched) is C1-C6 below.
mk_sweep() {  # $1 = number of findings the planted sweep will emit
    mkdir -p "$D/scripts/audit"
    cat > "$D/scripts/audit/zero_findings_sweep.sh" <<SWEEP
#!/usr/bin/env bash
# planted by the mutation test: emits exactly $1 shortcoming findings
out=""
while [ \$# -gt 0 ]; do case "\$1" in --out) out="\$2"; shift 2 ;; *) shift ;; esac; done
i=0
while [ \$i -lt $1 ]; do printf '{"class":"shortcoming"}\n'; i=\$((i+1)); done > "\$out"
SWEEP
    chmod +x "$D/scripts/audit/zero_findings_sweep.sh"
}

# L1: the gate actually INVOKES the planted sweep. L1 asserts invocation, not a
# particular verdict: the temp --root's ratchet ceilings are the fixture's own, so
# whether 2 findings pass depends on that fixture. L2 carries the verdict oracle.
mk_sweep 2
out=$(bash "$gate" --root "$D" --ratchet docs/findings/zero_findings_ratchet.tsv 2>&1); rc=$?
if printf '%s' "$out" | grep -q 'mode=live-tree' && [ "$rc" -ne 2 ]; then
    note "L1 PASS (live mode invoked the planted sweep: mode=live-tree, rc=$rc not BLIND)"
else
    note "L1 FAIL (expected mode=live-tree and rc!=2; got rc=$rc; out=$out)"; fail_count=$((fail_count+1))
fi

# L2: planted sweep emits ABOVE the ceiling -> live mode FAILS. This is the case
# the old always-ledger gate could never produce: the LEDGER still says pass, the
# TREE says fail, and the gate must report the tree.
mk_sweep 99
out=$(bash "$gate" --root "$D" --ratchet docs/findings/zero_findings_ratchet.tsv 2>&1); rc=$?
if [ "$rc" -eq 1 ] && printf '%s' "$out" | grep -q 'RATCHET_EXCEEDED'; then
    note "L2 PASS (live mode caught a tree that exceeds the ceiling while the ledger stayed green)"
else
    note "L2 FAIL (rc=$rc; expected rc=1 + RATCHET_EXCEEDED; out=$out)"; fail_count=$((fail_count+1))
fi
rm -f "$D/scripts/audit/zero_findings_sweep.sh"

# ═══════════════════════════════════════════════════════════════════════════
# C1-C6 — CONDITION-class: mutate the TREE, leave the ARTEFACT untouched
# ═══════════════════════════════════════════════════════════════════════════
# Every case here changes something the gate is supposed to be ABOUT (a real
# finding in a real tree) and leaves the thing it READS in the old design (the
# checked-in ledger) exactly as it was. A gate that still measured the ledger
# would report the same verdict in C1 and C2; only a gate that measures the tree
# can tell them apart. The sweep in this tree is this repository's REAL sweep,
# copied — not the L1/L2 stub (§11.4.289: the real instrument, no stand-in).
if [ ! -f "$sweep_src" ]; then
    note "C-section FAIL (the repository's real sweep is missing: ${sweep_src} — the condition-class cases cannot run against a stand-in)"
    fail_count=$((fail_count + 1))
else
    C="$(mktemp -d)"
    mkdir -p "$C/scripts/audit" "$C/docs/findings" "$C/src"
    cp "$sweep_src" "$C/scripts/audit/zero_findings_sweep.sh"
    chmod +x "$C/scripts/audit/zero_findings_sweep.sh"
    C_LEDGER="$C/docs/findings/zero_findings_ledger.jsonl"
    C_RATCHET="$C/docs/findings/zero_findings_ratchet.tsv"
    C_KINDS="$C/docs/findings/zero_findings_class_kinds.tsv"
    PLANTED_SHORTCOMING="$C/src/planted_shortcoming.sh"
    PLANTED_WEAK="$C/scripts/planted_weak_spot.sh"

    # Real closed-vocabulary classes: the sweep validates its class-kind registry
    # against the vocabulary it can actually emit (§11.4.6, no guessed class).
    printf '# class\tkind\ngap\tregister\nshortcoming\tcode\nweak_spot\tcode\n' > "$C_KINDS"
    # The STALE ARTEFACT: a ledger that claims the tree is clean. It is written
    # ONCE and never touched again in this section -- that is the whole point.
    : > "$C_LEDGER"
    printf 'shortcoming\t0\nCODE_TOTAL\t0\nUNIMPLEMENTED_GATE_DEBT\t0\n' > "$C_RATCHET"

    # live mode is the gate's DEFAULT (no --live flag passed: the default is
    # itself part of what is under test); --from-ledger is the explicit opt-out.
    run_tree_live() { bash "$gate" --root "$C" 2>&1; }
    run_tree_ledger() { bash "$gate" --root "$C" --from-ledger 2>&1; }

    # ---- C1 golden-GOOD: clean REAL tree + green stale ledger -> PASS ----
    c_out="$(run_tree_live)"; c_rc=$?
    if [ "$c_rc" -eq 0 ] && printf '%s' "$c_out" | grep -q 'mode=live-tree'; then
        note "C1 PASS (clean real tree: live-tree mode PASSes, so the planted-finding case below is not vacuous)"
    else
        note "C1 FAIL (rc=$c_rc; expected a PASS in mode=live-tree on a clean tree) -- output:"; echo "$c_out"
        fail_count=$((fail_count + 1))
    fi

    # ---- C2 THE CONDITION MUTATION: one real finding in the TREE ----
    # FIXTURE-TEXT CONSTRAINT (measured 2026-12-07): the sweep's class-1 detector
    # now classifies a `SHORTCOMING:` line carrying a carrier word
    # (mutation|plant(ed)?|fixture|golden-bad) or an owner reference (ATM-/
    # CON-/OWED-GATE/tracked:/§11.4) as a CARRIER, not a finding — correctly, since
    # such a line describes a planted subject or names its owner. The previous
    # fixture text said "planted by the mutation test (C2)" and was filtered out,
    # so C2a/C2b/C4 silently stopped proving anything while this table still
    # declared the pair load-bearing. C2a is the guard that surfaced it. The body
    # below therefore declares an UNOWNED limitation with no carrier word.
    printf '#!/usr/bin/env bash\n# SHORTCOMING: the retry loop has no backoff\nexit 0\n' > "$PLANTED_SHORTCOMING"
    # first: prove the DETECTOR sees the planted condition (not the gate's arithmetic)
    c2_sweep="$(mktemp)"
    bash "$C/scripts/audit/zero_findings_sweep.sh" --root "$C" --out "$c2_sweep" >/dev/null 2>&1
    if grep -q 'src/planted_shortcoming.sh' "$c2_sweep" 2>/dev/null; then
        note "C2a PASS (the REAL sweep reports the planted finding: src/planted_shortcoming.sh)"
    else
        note "C2a FAIL (the real sweep did not report the planted finding -- the detector, not the gate, is what this case needs) -- sweep output:"
        cat "$c2_sweep"; fail_count=$((fail_count + 1))
    fi
    rm -f "$c2_sweep"
    c_live="$(run_tree_live)"; c_live_rc=$?
    c_ledger="$(run_tree_ledger)"; c_ledger_rc=$?
    if [ "$c_live_rc" -eq 1 ] \
       && printf '%s' "$c_live" | grep -qF "class='shortcoming' reason=RATCHET_EXCEEDED (live=1 > ceiling=0)"; then
        note "C2b PASS (TREE change noticed: live-tree mode FAILs class='shortcoming' reason=RATCHET_EXCEEDED)"
    else
        note "C2b FAIL (rc=$c_live_rc; expected rc=1 and class='shortcoming' RATCHET_EXCEEDED from the TREE alone) -- output:"
        echo "$c_live"; fail_count=$((fail_count + 1))
    fi
    if [ "$c_ledger_rc" -eq 0 ]; then
        note "C2c PASS (the ARTEFACT did not move: --from-ledger on the same tree still PASSes, so the FAIL above came only from the tree)"
    else
        note "C2c FAIL (rc=$c_ledger_rc; the untouched ledger must still PASS -- otherwise this case mutated the artefact too) -- output:"
        echo "$c_ledger"; fail_count=$((fail_count + 1))
    fi

    # ---- C3 restore: planted finding removed -> PASS again ----
    rm -f "$PLANTED_SHORTCOMING"
    c_out="$(run_tree_live)"; c_rc=$?
    if [ "$c_rc" -eq 0 ]; then
        note "C3 PASS (restore: removing the tree finding returns live-tree mode to PASS)"
    else
        note "C3 FAIL (rc=$c_rc; expected PASS after removing the planted finding) -- output:"; echo "$c_out"
        fail_count=$((fail_count + 1))
    fi

    # ---- C4 the METRIC axis also reads the TREE ----
    # Per-class headroom (5) leaves the per-class loop green; only the CODE_TOTAL
    # sum -- derived from the same live ledger -- can catch this planted finding.
    printf 'shortcoming\t5\nCODE_TOTAL\t0\nUNIMPLEMENTED_GATE_DEBT\t0\n' > "$C_RATCHET"
    # same fixture-text constraint as C2 (no carrier word, no owner reference)
    printf '#!/usr/bin/env bash\n# SHORTCOMING: the retry loop has no backoff\nexit 0\n' > "$PLANTED_SHORTCOMING"
    c_out="$(run_tree_live)"; c_rc=$?
    if [ "$c_rc" -eq 1 ] \
       && printf '%s' "$c_out" | grep -q "metric='CODE_TOTAL' reason=RATCHET_EXCEEDED (live=1 > ceiling=0)" \
       && ! printf '%s' "$c_out" | grep -q "FAIL class='shortcoming'"; then
        note "C4 PASS (the TREE-driven CODE_TOTAL metric FAILs while the per-class check stays under its own ceiling)"
    else
        note "C4 FAIL (rc=$c_rc; expected ONLY metric='CODE_TOTAL' RATCHET_EXCEEDED from the tree) -- output:"
        echo "$c_out"; fail_count=$((fail_count + 1))
    fi
    rm -f "$PLANTED_SHORTCOMING"

    # ---- C5 an UN-RATCHETED real class in the TREE ----
    # A shell script under scripts/ that never enables nounset is a real weak_spot
    # finding; the snapshot carries no weak_spot row, so its implicit ceiling is 0.
    # The planted body must NOT mention the nounset option even in a comment: the
    # detector matches the option's TEXT, so a mention would make the file read as
    # already enabling it — the carrier-vs-thing shape (§11.4.201(7)(a)) and the
    # reason this case plants a bare script with no comment about the option.
    printf 'shortcoming\t0\nCODE_TOTAL\t0\nUNIMPLEMENTED_GATE_DEBT\t0\n' > "$C_RATCHET"
    printf '#!/usr/bin/env bash\n# planted by the mutation test (C5)\necho planted\n' > "$PLANTED_WEAK"
    c_out="$(run_tree_live)"; c_rc=$?
    if [ "$c_rc" -eq 1 ] && printf '%s' "$c_out" | grep -qF "class='weak_spot' reason=UNRATCHETED_CLASS_PRESENT"; then
        note "C5 PASS (a class absent from the snapshot but present in the TREE FAILs reason=UNRATCHETED_CLASS_PRESENT)"
    else
        note "C5 FAIL (rc=$c_rc; expected class='weak_spot' UNRATCHETED_CLASS_PRESENT from the tree) -- output:"
        echo "$c_out"; fail_count=$((fail_count + 1))
    fi
    rm -f "$PLANTED_WEAK"

    # ---- C6 the REVERSE direction: a stale RED artefact cannot fail a clean tree ----
    { printf '{"finding_id":"S1","class":"shortcoming","status":"open"}\n'
      printf '{"finding_id":"S2","class":"shortcoming","status":"open"}\n'
      printf '{"finding_id":"S3","class":"shortcoming","status":"open"}\n'
    } > "$C_LEDGER"
    c_live="$(run_tree_live)"; c_live_rc=$?
    c_ledger="$(run_tree_ledger)"; c_ledger_rc=$?
    if [ "$c_live_rc" -eq 0 ]; then
        note "C6a PASS (a stale RED ledger does not manufacture a failure: live-tree mode PASSes on the clean tree)"
    else
        note "C6a FAIL (rc=$c_live_rc; a clean TREE must PASS whatever the ledger claims) -- output:"
        echo "$c_live"; fail_count=$((fail_count + 1))
    fi
    if [ "$c_ledger_rc" -eq 1 ]; then
        note "C6b PASS (control: the same stale ledger read directly via --from-ledger still FAILs, so C6a's PASS is the tree read, not a blind gate)"
    else
        note "C6b FAIL (rc=$c_ledger_rc; --from-ledger on the stale RED ledger must FAIL -- otherwise C6a proves nothing) -- output:"
        echo "$c_ledger"; fail_count=$((fail_count + 1))
    fi
fi

echo "======================================================================"
if [ "$fail_count" -gt 0 ]; then
    echo "MUTATION-TEST: ${fail_count} sub-case(s) FAILED"
    exit 1
fi
echo "MUTATION-TEST: ALL SUB-CASES PASSED — CM-ZERO-FINDINGS-MONOTONE-RATCHET is genuinely load-bearing"
echo "MUTATION-TEST-SUMMARY: pass=$((notes - fail_count)) fail=${fail_count}"   # DERIVED, never hand-typed (a hand-maintained count is the same defect as a hand-typed badge, §11.4.259): `notes` counts every sub-case that emitted a verdict line above, so the summary cannot drift from the cases it claims to summarise
exit 0
