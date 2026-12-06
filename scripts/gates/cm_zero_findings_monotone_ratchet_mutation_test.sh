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
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_zero_findings_monotone_ratchet_mutation_test.sh
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every sub-case behaved as required (gate is genuinely load-bearing).
#   1 — at least one sub-case behaved incorrectly (gate is decoration or broken).
#
# Classification: universal (§11.4.17).

set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_zero_findings_monotone_ratchet.sh"

D="$(mktemp -d)"
trap 'rm -rf "$D"' EXIT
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
note() { echo "MUTATION-TEST: $*"; }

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

# ---- L1/L2 live-tree mode: prove the gate measures the TREE, not the ledger ----
# Before 2026-12-06 the gate ALWAYS read the checked-in ledger, so a stale ledger
# and a clean tree were indistinguishable (measured: ledger 1311 == ceiling, live
# tree 1899). These two cases make the live path load-bearing.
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

echo "======================================================================"
if [ "$fail_count" -gt 0 ]; then
    echo "MUTATION-TEST: ${fail_count} sub-case(s) FAILED"
    exit 1
fi
echo "MUTATION-TEST: ALL SUB-CASES PASSED — CM-ZERO-FINDINGS-MONOTONE-RATCHET is genuinely load-bearing"
echo "MUTATION-TEST-SUMMARY: pass=16 fail=0"   # a summary the full-suite runner parses (the case lines above carry fail words such as "correctly FAILED"); 16 sub-cases (13 ledger-comparison + 3 live-tree)
exit 0
