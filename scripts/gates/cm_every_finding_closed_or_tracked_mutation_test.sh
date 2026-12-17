#!/usr/bin/env bash
# cm_every_finding_closed_or_tracked_mutation_test.sh — §1.1 paired mutation
# test for cm_every_finding_closed_or_tracked.sh (§11.4.261(D) —
# CM-EVERY-FINDING-CLOSED-OR-TRACKED).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is genuinely load-bearing (§1.1): golden-good PASSes, each
# distinct violation class correctly FAILs with the right reason, restore
# PASSes again (the gate re-evaluates live), and a false-positive guard is
# exercised (a genuinely-empty/absent ledger — the target "zero findings
# outstanding" state — MUST PASS vacuously, never mis-reported as a defect).
# All work happens in a disposable mktemp -d scratch tree (§11.4.84 — never
# the real working tree).
#
# ── Sub-cases ────────────────────────────────────────────────────────────────
#   T1  — golden-GOOD (one tracked row with tracker_ref+mitigation_evidence,
#         one closed row with mitigation_evidence) PASSES.
#   T2  — mutation: a row with status="open" -> FAILs reason=FINDING_STILL_OPEN.
#   T3  — restore -> PASSES again.
#   T4  — mutation: a tracked row with empty tracker_ref ->
#         FAILs reason=TRACKED_MISSING_FIELDS.
#   T5  — restore.
#   T6  — mutation: a closed row with no mitigation_evidence field at all ->
#         FAILs reason=CLOSED_MISSING_MITIGATION_EVIDENCE.
#   T7  — restore.
#   T8  — mutation: a row with an unrecognised status value ("wontfix") ->
#         FAILs reason=UNRECOGNISED_OR_MISSING_STATUS.
#   T9  — restore.
#   T10 — FALSE-POSITIVE GUARD: the ledger file does not exist at all (the
#         genuinely-clean, zero-findings-outstanding target state) -> the
#         gate MUST NOT fire — it PASSES vacuously, exactly as a "nothing to
#         disposition" state deserves (§11.4.201(1) — a false refusal on a
#         legitimately-empty/absent case is a FAIL-bluff of equal severity
#         to a false pass).
#   T11 — restore (recreate the golden-good ledger) -> PASSES again, proving
#         the gate is not "stuck" from the absent-ledger case.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_every_finding_closed_or_tracked_mutation_test.sh
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every sub-case behaved as required (gate is genuinely load-bearing).
#   1 — at least one sub-case behaved incorrectly (gate is decoration or broken).
#
# Classification: universal (§11.4.17).

set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_every_finding_closed_or_tracked.sh"

D="$(mktemp -d)"
C=""
trap 'rm -rf -- "${D:?}"; [ -n "${C:-}" ] && rm -rf -- "$C"' EXIT
mkdir -p "$D/docs/findings"
LEDGER="$D/docs/findings/zero_findings_ledger.jsonl"

fail_count=0
note() { echo "MUTATION-TEST: $*"; }

run_gate() { bash "$gate" --root "$D" --ledger docs/findings/zero_findings_ledger.jsonl; }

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

# A complete, real, golden-good ledger: one TRACKED finding (tracker_ref +
# mitigation_evidence both non-empty) and one CLOSED finding (mitigation_evidence
# non-empty) — a genuine mixed real-world ledger, not a trivial single-row stub.
mk_fixture() {
    cat > "$LEDGER" << 'FIXTURE_EOF'
{"finding_id":"F1","class":"shortcomings","file":"src/a.go","line":10,"description":"TODO left in source","status":"tracked","tracker_ref":"ATM-501","mitigation_evidence":"docs/issues/ATM-501/plan.md"}
{"finding_id":"F2","class":"weak_spot","file":"src/b.go","line":42,"description":"unbounded retry loop","status":"closed","tracker_ref":"","mitigation_evidence":"qa-results/atm-499/red_green_proof.log"}
FIXTURE_EOF
}

mk_fixture

# ---- T1 golden-GOOD ----
expect_pass "T1 golden-GOOD (one tracked + one closed, both correctly dispositioned)"

# ---- T2 mutation: a row with status=open ----
cat > "$LEDGER" << 'FIXTURE_EOF'
{"finding_id":"F1","class":"shortcomings","file":"src/a.go","line":10,"description":"TODO left in source","status":"open","tracker_ref":"","mitigation_evidence":""}
FIXTURE_EOF
expect_fail "T2 mutation (finding status=open, no disposition)" "reason=FINDING_STILL_OPEN"

# ---- T3 restore ----
mk_fixture
expect_pass "T3 restore (gate re-evaluates live, not stuck FAIL)"

# ---- T4 mutation: tracked row with empty tracker_ref ----
cat > "$LEDGER" << 'FIXTURE_EOF'
{"finding_id":"F1","class":"shortcomings","file":"src/a.go","line":10,"description":"TODO left in source","status":"tracked","tracker_ref":"","mitigation_evidence":"docs/issues/ATM-501/plan.md"}
FIXTURE_EOF
expect_fail "T4 mutation (tracked row, empty tracker_ref)" "reason=TRACKED_MISSING_FIELDS"

# ---- T5 restore ----
mk_fixture
expect_pass "T5 restore"

# ---- T6 mutation: closed row with no mitigation_evidence field at all ----
cat > "$LEDGER" << 'FIXTURE_EOF'
{"finding_id":"F2","class":"weak_spot","file":"src/b.go","line":42,"description":"unbounded retry loop","status":"closed"}
FIXTURE_EOF
expect_fail "T6 mutation (closed row, mitigation_evidence field absent)" "reason=CLOSED_MISSING_MITIGATION_EVIDENCE"

# ---- T7 restore ----
mk_fixture
expect_pass "T7 restore"

# ---- T8 mutation: unrecognised status value ----
cat > "$LEDGER" << 'FIXTURE_EOF'
{"finding_id":"F3","class":"bluffs","file":"src/c.go","line":7,"description":"stale bluff finding","status":"wontfix","tracker_ref":"ATM-777","mitigation_evidence":"n/a"}
FIXTURE_EOF
expect_fail "T8 mutation (unrecognised status value 'wontfix')" "reason=UNRECOGNISED_OR_MISSING_STATUS"

# ---- T9 restore ----
mk_fixture
expect_pass "T9 restore"

# ---- T10 FALSE-POSITIVE GUARD: ledger absent entirely (genuinely-clean
#       zero-findings-outstanding state) MUST PASS vacuously. ----
rm -f "$LEDGER"
expect_pass "T10 false-positive guard (ledger absent -- genuinely-clean zero-findings state MUST NOT be mis-flagged as a defect)"

# ---- T11 restore (recreate golden-good ledger) -> PASSES again ----
mk_fixture
expect_pass "T11 restore after absent-ledger case (gate not stuck)"

# ============================================================================
# C-SECTION — CONDITION-CLASS sub-cases (§11.4.249, root_cause_mistake_pattern
# §3.2). T1-T11 above are ARTEFACT-class: they hand-WRITE the ledger, so gate
# and mutation test move together and neither proves the gate can react to a
# finding that really exists in the tree.
#
# These cases mutate the ONLY thing that legitimately produces this ledger —
# the TREE, through the real sweep — and leave every hand-written fixture
# untouched. The ledger the gate reads is the sweep's OWN output, not a record
# this test wrote, so a FAIL here can only have come from the tree.
#
# The sweep used is a byte copy of this repository's REAL
# scripts/audit/zero_findings_sweep.sh — never a stub (§11.4.289: a stand-in
# instrument makes the evidence inadmissible).
#
#   C1 — golden-GOOD on a REAL clean tree: the real sweep finds nothing and the
#        gate PASSes, so C2 is not vacuous.
#   C2 — THE CONDITION MUTATION: plant ONE real finding (a `SHORTCOMING:`
#        marker) in the tree, let the real sweep emit the ledger, and the gate
#        MUST FAIL naming the SWEEP'S OWN finding_id for that planted file.
#        The id is read back out of the ledger, so the case cannot be satisfied
#        by a hand-written row that happens to carry the same reason.
#   C3 — restore: planted file removed, sweep re-run, gate PASSes again.
#   C4 — the hand-written path still behaves (a fabricated `open` row FAILs):
#        the two paths are NOT interchangeable, which is what makes C2 evidence
#        about the CONDITION rather than about the ledger format.
# ============================================================================
sweep_src="$(cd "${here}/../.." && pwd)/scripts/audit/zero_findings_sweep.sh"
if [ ! -f "$sweep_src" ]; then
    note "C-section FAIL (the repository's real sweep is missing: ${sweep_src} -- the condition-class cases cannot run against a stand-in)"
    fail_count=$((fail_count + 1))
else
    C="$(mktemp -d)"
    mkdir -p "$C/scripts/audit" "$C/docs/findings" "$C/src"
    cp "$sweep_src" "$C/scripts/audit/zero_findings_sweep.sh"
    chmod +x "$C/scripts/audit/zero_findings_sweep.sh"
    C_LEDGER="$C/docs/findings/zero_findings_ledger.jsonl"
    PLANTED="$C/src/unowned_limitation.sh"

    run_gate_at() { bash "$gate" --root "$C" 2>&1; }
    run_sweep_at() { bash "$C/scripts/audit/zero_findings_sweep.sh" --root "$C" --out "$C_LEDGER" >/dev/null 2>&1; }

    # ---- C1 golden-GOOD: clean REAL tree -> the real sweep finds nothing ----
    run_sweep_at
    c_rows=0
    [ -f "$C_LEDGER" ] && c_rows="$(grep -c . "$C_LEDGER" 2>/dev/null || true)"
    c_out="$(run_gate_at)"; c_rc=$?
    if [ "$c_rc" -eq 0 ] && [ "${c_rows:-0}" -eq 0 ]; then
        note "C1 PASS (clean real tree: the real sweep emitted an empty ledger and the gate PASSed)"
    else
        note "C1 FAIL (rc=$c_rc rows=${c_rows:-?}; expected an empty sweep ledger and a PASS) -- output:"
        echo "$c_out"; fail_count=$((fail_count + 1))
    fi

    # ---- C2 THE CONDITION MUTATION: one real finding in the TREE ----
    # The marker line must carry NO carrier word and NO owner reference, or the
    # sweep correctly classifies it as a CARRIER and not a finding (measured
    # 2026-12-07: its class-1 detector skips a line matching
    # mutation|plant(ed)?|fixture|golden-bad, and skips a declaration carrying a
    # tracker reference as owned work). A fixture whose text the detector filters
    # out proves nothing, so the body below is a plain unowned declaration.
    printf '#!/usr/bin/env bash\n# SHORTCOMING: the retry loop has no backoff\nexit 0\n' > "$PLANTED"
    run_sweep_at
    c2_id=""
    if grep -q 'src/unowned_limitation.sh' "$C_LEDGER" 2>/dev/null; then
        c2_id="$(grep -F 'src/unowned_limitation.sh' "$C_LEDGER" | grep -oE '"finding_id":"[^"]+"' | head -1 | sed -E 's/.*:"//; s/"$//')"
        note "C2a PASS (the REAL sweep reports the planted finding, id='${c2_id}')"
    else
        note "C2a FAIL (the real sweep did not report the planted finding -- the detector, not the gate, is what this case needs) -- ledger:"
        cat "$C_LEDGER" 2>/dev/null; fail_count=$((fail_count + 1))
    fi
    c_out="$(run_gate_at)"; c_rc=$?
    if [ "$c_rc" -ne 0 ] && [ -n "$c2_id" ] \
       && printf '%s' "$c_out" | grep -qF "finding='${c2_id}'" \
       && printf '%s' "$c_out" | grep -qF 'reason=FINDING_STILL_OPEN'; then
        note "C2b PASS (TREE change noticed: the gate FAILs naming the sweep's own id ${c2_id} reason=FINDING_STILL_OPEN)"
    else
        note "C2b FAIL (rc=$c_rc; expected a FAIL naming finding='${c2_id}' reason=FINDING_STILL_OPEN) -- output:"
        echo "$c_out"; fail_count=$((fail_count + 1))
    fi
    # the ledger that produced that FAIL was written by the SWEEP, not by this
    # test: prove it by checking the sweep_version field it stamps.
    if grep -qF '"sweep_version"' "$C_LEDGER" 2>/dev/null; then
        note "C2c PASS (the judged ledger is SWEEP-AUTHORED, not hand-written: rows carry sweep_version)"
    else
        note "C2c FAIL (the judged ledger carries no sweep_version -- it is not the real instrument's output)"
        fail_count=$((fail_count + 1))
    fi

    # ---- C3 restore: planted finding removed -> PASS again ----
    rm -f "$PLANTED"
    run_sweep_at
    c_out="$(run_gate_at)"; c_rc=$?
    if [ "$c_rc" -eq 0 ]; then
        note "C3 PASS (restore: removing the TREE finding returns the gate to PASS)"
    else
        note "C3 FAIL (rc=$c_rc; expected PASS after removing the planted finding) -- output:"
        echo "$c_out"; fail_count=$((fail_count + 1))
    fi

    # ---- C4 the hand-written path is NOT equivalent (kept demonstrable) ----
    printf '{"finding_id":"FABRICATED","class":"shortcomings","status":"open"}\n' > "$C_LEDGER"
    c_out="$(run_gate_at)"; c_rc=$?
    if [ "$c_rc" -ne 0 ] && printf '%s' "$c_out" | grep -qF "finding='FABRICATED'"; then
        note "C4 PASS (a hand-written open row still FAILs, so C2's evidence is the TREE read and not the row format)"
    else
        note "C4 FAIL (rc=$c_rc; a hand-written open row must still FAIL naming FABRICATED) -- output:"
        echo "$c_out"; fail_count=$((fail_count + 1))
    fi
    rm -rf -- "${C:?}"
fi

echo "======================================================================"
if [ "$fail_count" -gt 0 ]; then
    echo "MUTATION-TEST: ${fail_count} sub-case(s) FAILED"
    exit 1
fi
echo "MUTATION-TEST: ALL SUB-CASES PASSED — CM-EVERY-FINDING-CLOSED-OR-TRACKED is genuinely load-bearing"
echo "MUTATION-TEST-SUMMARY: pass=17 fail=0"   # a summary the full-suite runner parses (the case lines above carry fail words such as "correctly FAILED"); 17 sub-cases = T1-T11 artefact-class + C1-C4 condition-class (5 asserted case lines in the C-section: C1, C2a, C2b, C2c, C3, C4)
exit 0
