#!/usr/bin/env bash
# cm_issues_summary_sync_mutation_test.sh — §1.1 paired mutation test for
# CM-ISSUES-SUMMARY-SYNC.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is load-bearing (§1.1) in a disposable scratch TREE: each
# sub-case moves the CONDITION the anchor asserts — the summary vanishes, empties,
# loses its revision header, the regeneration wrapper vanishes or stops naming the
# summary, an export falls behind the summary, the tracker vanishes — and runs the
# real gate against that tree (D43: the condition moves in a scratch tree; this
# repository's own docs are never rewritten to make a mutation "work").
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_issues_summary_sync_mutation_test.sh
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every sub-case behaved as required. 1 — at least one did not.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   Constitution.md §11.4.12 · §11.4.53 · §11.4.44 · §11.4.201 · §11.4.273 · §1.1
#   Gate: cm_issues_summary_sync.sh · Guide: docs/scripts/cm_issues_summary_sync.md
#
# Classification: universal (§11.4.17).
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_issues_summary_sync.sh"
D="$(mktemp -d)"
trap 'rm -rf "${D:?}"' EXIT
OUT="$D/out.txt"
fail_count=0
note() { echo "MUTATION-TEST: $*"; }

mkdir -p "$D/docs" "$D/scripts/testing"
printf '# Issues\n\n**Revision:** 1\n' > "$D/docs/Issues.md"

write_summary() {   # <revision>
    printf '# Issues_Summary\n\n**Revision:** %s\n**Last modified:** 2026-01-02T03:04:05Z\n' "$1" > "$D/docs/Issues_Summary.md"
}
write_wrapper() {   # <body>
    printf '#!/usr/bin/env bash\n%s\n' "$1" > "$D/scripts/testing/sync_issues_docs.sh"
}

reset_tree() {
    write_summary 3
    printf '<html/>\n' > "$D/docs/Issues_Summary.html"
    printf '%%PDF\n' > "$D/docs/Issues_Summary.pdf"
    touch "$D/docs/Issues_Summary.md"
    write_wrapper 'echo "regenerating Issues_Summary"'
    [ -e "$D/docs/Issues.md" ] || printf '# Issues\n\n**Revision:** 1\n' > "$D/docs/Issues.md"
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

# T2 — the CONDITION: no summary at all while the tracker exists
rm -f "$D/docs/Issues_Summary.md"
expect_rc "T2 mutation (summary absent)" 1 "reason=ABSENT"

# T3 — a zero-length summary summarises nothing
reset_tree; : > "$D/docs/Issues_Summary.md"
expect_rc "T3 mutation (summary empty)" 1 "reason=EMPTY"

# T4 — a summary with no §11.4.44 header
reset_tree; printf '# Issues_Summary\n\nprose only\n' > "$D/docs/Issues_Summary.md"
expect_rc "T4 mutation (summary carries no revision header)" 1 "reason=NO_REVISION_HEADER"

# T5 — no regeneration path at all
reset_tree; rm -f "$D/scripts/testing/sync_issues_docs.sh"
expect_rc "T5 mutation (sync wrapper absent)" 1 "reason=NO_SYNC_WRAPPER"

# T6 — a wrapper that never regenerates THIS summary
reset_tree; write_wrapper 'echo "regenerating something else"'
expect_rc "T6 mutation (wrapper ignores Issues_Summary)" 1 "reason=WRAPPER_IGNORES_SUMMARY"

# T7 — an export that fell behind the summary
reset_tree; touch -t 202001010000 "$D/docs/Issues_Summary.html"
expect_rc "T7 mutation (HTML export backdated behind the summary)" 1 "reason=STALE"

# T8 — an enabled export that was never produced
reset_tree; rm -f "$D/docs/Issues_Summary.pdf"
expect_rc "T8 mutation (PDF export absent)" 1 "reason=ABSENT"

# T9 — no tracker → SKIP, never a vacuous PASS
rm -f "$D/docs/Issues.md"
expect_rc "T9 no tracker SKIPs (never a PASS)" 3 "VERDICT: SKIP"

# T10 — a declared-disabled export is a SKIP, never a silent PASS
reset_tree; rm -f "$D/docs/Issues_Summary.html" "$D/docs/Issues_Summary.pdf"
bash "$gate" --root "$D" --exports disabled >"$OUT" 2>&1
rc=$?
if [ "$rc" -ne 0 ]; then
    note "T10 export disabled INCORRECT rc=${rc} (expected 0) — output:"; sed 's/^/    /' "$OUT"
    fail_count=$((fail_count + 1))
else
    note "T10 declared-disabled export skips its parity legs and still PASSes on the rest (rc=0)"
fi

# T11 — restore → PASS again
reset_tree
expect_rc "T11 restore after mutations" 0 "VERDICT: PASS"

echo
if [ "$fail_count" -gt 0 ]; then
    echo "MUTATION-TEST: FAIL — ${fail_count} sub-case(s) did not behave as required; CM-ISSUES-SUMMARY-SYNC is not proven load-bearing"
    exit 1
fi
echo "MUTATION-TEST: PASS — golden-good PASSes; absent, empty, header-less, wrapper-less, wrapper-ignoring, stale-export and absent-export cases each FAIL citing their own reason; a missing tracker SKIPs; restore PASSes"
exit 0
