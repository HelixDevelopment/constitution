#!/usr/bin/env bash
# cm_af_integration_status_docs_mutation_test.sh — §1.1 paired mutation test for
# CM-AF-INTEGRATION-STATUS-DOCS.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is load-bearing (§1.1) in a disposable scratch TREE: each
# sub-case moves the CONDITION — the status document loses its revision header,
# names no closed-vocabulary member, cites no captured evidence, loses its
# Status_Summary pair, or goes unreachable from README — and runs the real gate
# against that tree (D43). This repository's own docs/codegraph/Status.md is
# never rewritten to make a mutation "work".
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_af_integration_status_docs_mutation_test.sh
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every sub-case behaved as required. 1 — at least one did not.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   Constitution.md §11.4.45 · §11.4.44 · §11.4.56 · §11.4.212 · §11.4.201 · §11.4.273 · §1.1
#   Gate: cm_af_integration_status_docs.sh · Guide: docs/scripts/cm_af_integration_status_docs.md
#
# Classification: universal (§11.4.17).
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_af_integration_status_docs.sh"
D="$(mktemp -d)"
trap 'rm -rf "${D:?}"' EXIT
OUT="$D/out.txt"
fail_count=0
note() { echo "MUTATION-TEST: $*"; }

mkdir -p "$D/docs/domain"
write_status() {   # <revision> <vocab: yes|no> <evidence: yes|no>
    {
        printf '# Domain — Status\n\n'
        if [ "$1" != "-" ]; then printf '| Revision | %s |\n|---|---|\n| Last modified | 2026-01-02T03:04:05Z |\n\n' "$1"; fi
        printf '## Claims\n\n'
        [ "$2" = "yes" ] && printf '| Claim | Status |\n|---|---|\n| sink probe | PASS |\n'
        [ "$2" = "no" ] && printf '| Claim | Status |\n|---|---|\n| sink probe | done |\n'
        [ "$3" = "yes" ] && printf '\nEvidence: docs/domain/probe.log\n'
    } > "$D/docs/domain/Status.md"
}
write_summary() { printf '# Domain — Status Summary\n\n**Revision:** 2\n\n## Page 1 — for the domain team\n\n## Page 2 — for software engineers\n' > "$D/docs/domain/Status_Summary.md"; }
write_readme() {   # <link: both|none>
    {
        printf '# project\n\n'
        [ "$1" = "both" ] && printf -- '- [Status](docs/domain/Status.md)\n- [Summary](docs/domain/Status_Summary.md)\n'
        [ "$1" = "none" ] && printf -- '- [something else](docs/other.md)\n'
    } > "$D/README.md"
}

reset_tree() { mkdir -p "$D/docs/domain"; write_status 5 yes yes; write_summary; write_readme both; }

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
expect_rc "T1 golden-GOOD (headed, vocabulary-speaking, evidence-citing, paired, reachable)" 0 "VERDICT: PASS"

write_status - yes yes
expect_rc "T2 mutation (status document carries no revision header)" 1 "reason=NO_REVISION_HEADER"

write_status 5 no yes
expect_rc "T3 mutation (no closed-vocabulary member named)" 1 "reason=NO_CLOSED_VOCABULARY"

write_status 5 yes no
expect_rc "T4 mutation (no captured-evidence reference)" 1 "reason=NO_CAPTURED_EVIDENCE"

reset_tree; rm -f "$D/docs/domain/Status_Summary.md"
expect_rc "T5 mutation (Status_Summary pair absent)" 1 "reason=SUMMARY_ABSENT"

reset_tree; printf '# Summary\n\nprose only\n' > "$D/docs/domain/Status_Summary.md"
expect_rc "T6 mutation (pair summary carries no revision header)" 1 "reason=NO_REVISION_HEADER"

reset_tree; write_readme none
expect_rc "T7 mutation (status pair unreachable from README)" 1 "reason=ORPHAN"

# T8 — SKIP: no Status.md at all, never a vacuous PASS
rm -rf "${D:?}/docs/domain"
expect_rc "T8 no Status.md SKIPs (never a PASS)" 3 "VERDICT: SKIP"

# T9 — SKIP: no docs directory at all
rm -rf "$D/docs"
expect_rc "T9 no docs directory SKIPs (never a PASS)" 3 "VERDICT: SKIP"

# T10 — restore → PASS again
reset_tree
expect_rc "T10 restore after mutations" 0 "VERDICT: PASS"

echo
if [ "$fail_count" -gt 0 ]; then
    echo "MUTATION-TEST: FAIL — ${fail_count} sub-case(s) did not behave as required; CM-AF-INTEGRATION-STATUS-DOCS is not proven load-bearing"
    exit 1
fi
echo "MUTATION-TEST: PASS — golden-good PASSes; header-less, vocabulary-less, evidence-less, pair-less and orphan cases each FAIL citing their own reason; a project with no Status.md or no docs directory SKIPs; restore PASSes"
exit 0
