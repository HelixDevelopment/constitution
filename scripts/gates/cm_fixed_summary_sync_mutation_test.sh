#!/usr/bin/env bash
# cm_fixed_summary_sync_mutation_test.sh — §1.1 paired mutation test for
# CM-FIXED-SUMMARY-SYNC.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is load-bearing (§1.1) in a disposable scratch TREE: each
# sub-case moves the CONDITION — the closed-archive summary vanishes, empties,
# loses its revision header, the wrapper vanishes or stops naming it, an export
# falls behind — and runs the real gate against that tree (D43).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_fixed_summary_sync_mutation_test.sh
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every sub-case behaved as required. 1 — at least one did not.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   Constitution.md §11.4.53 · §11.4.12 · §11.4.44 · §11.4.201 · §11.4.273 · §1.1
#   Gate: cm_fixed_summary_sync.sh · Guide: docs/scripts/cm_fixed_summary_sync.md
#
# Classification: universal (§11.4.17).
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_fixed_summary_sync.sh"
D="$(mktemp -d)"
trap 'rm -rf "${D:?}"' EXIT
OUT="$D/out.txt"
fail_count=0
note() { echo "MUTATION-TEST: $*"; }

mkdir -p "$D/docs" "$D/scripts/testing"
printf '# Fixed\n\n**Revision:** 1\n' > "$D/docs/Fixed.md"

reset_tree() {
    printf '# Fixed_Summary\n\n**Revision:** 22\n**Last modified:** 2026-01-02T03:04:05Z\n' > "$D/docs/Fixed_Summary.md"
    printf '<html/>\n' > "$D/docs/Fixed_Summary.html"
    printf '%%PDF\n' > "$D/docs/Fixed_Summary.pdf"
    touch "$D/docs/Fixed_Summary.md"
    printf '#!/usr/bin/env bash\necho "regenerating Fixed_Summary"\n' > "$D/scripts/testing/sync_issues_docs.sh"
    [ -e "$D/docs/Fixed.md" ] || printf '# Fixed\n\n**Revision:** 1\n' > "$D/docs/Fixed.md"
}

expect_rc() {                          # <label> <expected-rc> [<cite>]
    local label="$1" want="$2" cite="${3:-}" rc
    bash "$gate" --root "$D" >"$OUT" 2>&1
    rc=$?
    if [ "$rc" -ne "$want" ]; then
        note "$label INCORRECT rc=${rc} (expected ${want}) — output:"; sed 's/^/    /' "$OUT"
        fail_count=$((fail_count + 1)); return
    fi
    if [ -n "$cite" ] && ! grep -qF "$cite" "$OUT"; then
        note "$label rc correct but did NOT cite '$cite' — output:"; sed 's/^/    /' "$OUT"
        fail_count=$((fail_count + 1)); return
    fi
    note "$label behaved as required (rc=${rc}${cite:+, cited '$cite'})"
}

reset_tree
expect_rc "T1 golden-GOOD (summary present, headed, regenerated, exports current)" 0 "VERDICT: PASS"

rm -f "$D/docs/Fixed_Summary.md"
expect_rc "T2 mutation (summary absent)" 1 "reason=ABSENT"

reset_tree; : > "$D/docs/Fixed_Summary.md"
expect_rc "T3 mutation (summary empty)" 1 "reason=EMPTY"

reset_tree; printf '# Fixed_Summary\n\nprose only\n' > "$D/docs/Fixed_Summary.md"
expect_rc "T4 mutation (summary carries no revision header)" 1 "reason=NO_REVISION_HEADER"

reset_tree; rm -f "$D/scripts/testing/sync_issues_docs.sh"
expect_rc "T5 mutation (sync wrapper absent)" 1 "reason=NO_SYNC_WRAPPER"

reset_tree; printf '#!/usr/bin/env bash\necho "regenerating something else"\n' > "$D/scripts/testing/sync_issues_docs.sh"
expect_rc "T6 mutation (wrapper ignores Fixed_Summary)" 1 "reason=WRAPPER_IGNORES_SUMMARY"

reset_tree; touch -t 202001010000 "$D/docs/Fixed_Summary.pdf"
expect_rc "T7 mutation (PDF export backdated behind the summary)" 1 "reason=STALE"

reset_tree; rm -f "$D/docs/Fixed_Summary.html"
expect_rc "T8 mutation (HTML export absent)" 1 "reason=ABSENT"

rm -f "$D/docs/Fixed.md"
expect_rc "T9 no closed-item tracker SKIPs (never a PASS)" 3 "VERDICT: SKIP"

reset_tree
expect_rc "T10 restore after mutations" 0 "VERDICT: PASS"

echo
if [ "$fail_count" -gt 0 ]; then
    echo "MUTATION-TEST: FAIL — ${fail_count} sub-case(s) did not behave as required; CM-FIXED-SUMMARY-SYNC is not proven load-bearing"
    exit 1
fi
echo "MUTATION-TEST: PASS — golden-good PASSes; absent, empty, header-less, wrapper-less, wrapper-ignoring, stale-export and absent-export cases each FAIL citing their own reason; a missing closed-item tracker SKIPs; restore PASSes"
exit 0
