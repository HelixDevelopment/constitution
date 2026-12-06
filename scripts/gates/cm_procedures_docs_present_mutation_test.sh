#!/usr/bin/env bash
# cm_procedures_docs_present_mutation_test.sh — §1.1 paired mutation test for
# cm_procedures_docs_present.sh (§11.4.19 / CM-PROCEDURES-DOCS-PRESENT).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is genuinely load-bearing (§1.1) by mutating the CONDITION —
# the document SET and the summary column contract — in a disposable scratch
# tree (§11.4.84). D43: mutations remove a document, a column or a title; they
# never touch decoration.
#
# ── Sub-cases ────────────────────────────────────────────────────────────────
#   T1 golden-GOOD (all five documents, aligned summaries) PASSES.
#   T2 mutate CONDITION: Fixed_Summary.md is deleted -> FAILs.
#   T3 restore -> PASSES.
#   T4 mutate CONDITION: the Fixed_Summary header loses its Type column -> FAILs.
#   T5 mutate CONDITION: Issues.md is emptied -> FAILs.
#   T6 mutate CONDITION: CONTINUATION.md loses its H1 title -> FAILs.
#   T7 false-positive guard: summaries carrying ADDITIONAL columns still PASS.
#   T8 SKIP path: a root with no procedure document at all -> exit 3, never PASS.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_procedures_docs_present_mutation_test.sh
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Creates + removes a temp directory ($(mktemp -d)).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, mktemp. Invokes the gate from the same directory.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1, §11.4.19, §11.4.12, §11.4.53, §12.10, cm_procedures_docs_present.sh.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every sub-case behaved as required. 1 — at least one did not.
#
# Classification: universal (§11.4.17).

set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_procedures_docs_present.sh"

scratch="$(mktemp -d)"
cleanup() { rm -rf "${scratch:?must be non-empty}"; }
trap cleanup EXIT

fail_count=0
pass=0
check() { if [ "$1" -eq 0 ]; then pass=$((pass + 1)); echo "MUTATION-TEST: $2"; else fail_count=$((fail_count + 1)); echo "MUTATION-TEST-FAIL: $2"; fi; }

mk_fixture() {
    mkdir -p "$scratch/docs"
    cat > "$scratch/docs/Issues.md" << 'EOF'
# Issues

## §1.1 — an open item

**Status:** In progress
**Type:** Task

Body of the open item.
EOF
    cat > "$scratch/docs/Issues_Summary.md" << 'EOF'
# Issues Summary

| # | Type | Status | One-line description |
|---|---|---|---|
| 1 | Task | In progress | an open item |
EOF
    cat > "$scratch/docs/Fixed.md" << 'EOF'
# Fixed

## §2.1 — a closed item

**Status:** Completed (→ Fixed.md)
**Type:** Task

Body of the closed item.
EOF
    cat > "$scratch/docs/Fixed_Summary.md" << 'EOF'
# Fixed Summary

| # | Type | Status | One-line description |
|---|---|---|---|
| 1 | Task | Completed (→ Fixed.md) | a closed item |
EOF
    cat > "$scratch/docs/CONTINUATION.md" << 'EOF'
# Continuation

Live state: the suite is green.
EOF
}
mk_fixture

out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && check 0 "T1 golden-GOOD (all five documents, aligned summaries) PASSED as required" || { check 1 "T1 golden-GOOD did not PASS"; echo "$out"; }

# ---- T2 mutate the CONDITION: a companion document is deleted ----
rm -f "$scratch/docs/Fixed_Summary.md"
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 1 ] && check 0 "T2 mutation (Fixed_Summary.md deleted) correctly FAILED" || { check 1 "T2 mutation (missing companion) did NOT fail (rc=$rc)"; echo "$out"; }

# ---- T3 restore ----
mk_fixture
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && check 0 "T3 restore PASSED as required" || { check 1 "T3 restore did not PASS"; echo "$out"; }

# ---- T4 mutate the CONDITION: the Type column disappears from a summary ----
sed -i 's/^| # | Type | Status | One-line description |$/| # | Status | One-line description |/' "$scratch/docs/Fixed_Summary.md"
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 1 ] && check 0 "T4 mutation (summary header loses the Type column) correctly FAILED" || { check 1 "T4 mutation (no Type column) did NOT fail (rc=$rc)"; echo "$out"; }

# ---- T5 mutate the CONDITION: the open tracker is emptied ----
mk_fixture
: > "$scratch/docs/Issues.md"
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 1 ] && check 0 "T5 mutation (empty Issues.md) correctly FAILED" || { check 1 "T5 mutation (empty tracker) did NOT fail (rc=$rc)"; echo "$out"; }

# ---- T6 mutate the CONDITION: a document loses its H1 title ----
mk_fixture
printf '%s\n' 'Live state: the suite is green.' > "$scratch/docs/CONTINUATION.md"
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 1 ] && check 0 "T6 mutation (untitled CONTINUATION.md) correctly FAILED" || { check 1 "T6 mutation (no H1) did NOT fail (rc=$rc)"; echo "$out"; }

# ---- T7 false-positive guard: extra columns are compliant ----
mk_fixture
sed -i 's/^| # | Type | Status | One-line description |$/| # | ATM ID | Type | Status | Reopens | One-line description |/' "$scratch/docs/Issues_Summary.md"
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && check 0 "T7 false-positive guard (summaries with extra columns) PASSED as required" || { check 1 "T7 false-positive guard incorrectly FAILED"; echo "$out"; }

# ---- T8 SKIP path: no procedure document at all -> exit 3 ----
rm -f "$scratch/docs/Issues.md" "$scratch/docs/Issues_Summary.md" "$scratch/docs/Fixed.md" "$scratch/docs/Fixed_Summary.md" "$scratch/docs/CONTINUATION.md"
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 3 ] && check 0 "T8 SKIP path (no procedure document) exited 3 as required (never PASS)" || { check 1 "T8 SKIP path did not exit 3 (rc=$rc)"; echo "$out"; }

echo "======================================================================"
if [ "$fail_count" -gt 0 ]; then
    echo "MUTATION-TEST: ${fail_count} sub-case(s) FAILED"
    echo "MUTATION-TEST-SUMMARY: pass=${pass} fail=${fail_count}"
    exit 1
fi
echo "MUTATION-TEST: ALL SUB-CASES PASSED — CM-PROCEDURES-DOCS-PRESENT is genuinely load-bearing"
echo "MUTATION-TEST-SUMMARY: pass=${pass} fail=0"
exit 0
