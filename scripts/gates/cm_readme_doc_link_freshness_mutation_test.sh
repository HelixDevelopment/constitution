#!/usr/bin/env bash
# cm_readme_doc_link_freshness_mutation_test.sh — §1.1 paired mutation test for
# CM-README-DOC-LINK-FRESHNESS.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is genuinely load-bearing (§1.1) WITHOUT touching the gate's own
# data: every sub-case builds a disposable scratch TREE (mktemp -d, §11.4.84 /
# §11.4.287) in which the CONDITION the anchor asserts is moved — a document's own
# revision is bumped, its last-modified is bumped, a row points at a document that
# does not exist or carries no header, and the marker section is removed — then
# runs the real gate against that tree. A mutation that only rewrote this
# repository's README would move the gate's input and the gate together and would
# prove nothing (D43).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_readme_doc_link_freshness_mutation_test.sh
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every sub-case behaved as required. 1 — at least one did not.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   Constitution.md §11.4.57 · §11.4.44 · §11.4.201 · §11.4.273 · §1.1
#   Gate: cm_readme_doc_link_freshness.sh · Guide: docs/scripts/cm_readme_doc_link_freshness.md
#
# Classification: universal (§11.4.17).
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_readme_doc_link_freshness.sh"
D="$(mktemp -d)"
trap 'rm -rf "${D:?}"' EXIT
OUT="$D/out.txt"
fail_count=0
note() { echo "MUTATION-TEST: $*"; }
BEGIN='<!-- doc-link-section:begin -->'
END='<!-- doc-link-section:end -->'

mkdir -p "$D/docs"
write_doc() {   # <path> <revision> <last-modified>
    printf '# doc\n\n**Revision:** %s\n**Last modified:** %s\n' "$2" "$3" > "$1"
}
write_readme() {   # <doc-path> <revision> <last-modified>
    { printf '# project\n\n%s\n' "$BEGIN"
      printf '| Document | Last modified | Revision | Markdown | HTML | PDF |\n'
      printf '|---|---|---|---|---|---|\n'
      printf '| Tracker | %s | %s | [md](%s) | — | — |\n' "$3" "$2" "$1"
      printf '%s\n' "$END"; } > "$D/README.md"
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

write_doc "$D/docs/tracker.md" 4 2026-01-02T03:04:05Z
write_readme docs/tracker.md 4 2026-01-02T03:04:05Z
expect_rc "T1 golden-GOOD (row equals the document's own header)" 0 "VERDICT: PASS"

# T2 — the CONDITION: the document moved on, the row did not
write_doc "$D/docs/tracker.md" 5 2026-01-02T03:04:05Z
expect_rc "T2 mutation (document revision advanced, row left stale)" 1 "reason=STALE_REVISION"

# T3 — same revision literal, different last-modified
write_doc "$D/docs/tracker.md" 4 2026-02-02T03:04:05Z
expect_rc "T3 mutation (document last-modified advanced, row left stale)" 1 "reason=STALE_LAST_MODIFIED"

# T4 — the linked document does not exist
rm -f "$D/docs/tracker.md"
expect_rc "T4 mutation (row links a document that is absent)" 1 "reason=DOC_UNREADABLE"

# T5 — the document exists but carries no §11.4.44 header at all
printf '# doc\n\nno header here\n' > "$D/docs/tracker.md"
expect_rc "T5 mutation (document carries no revision header)" 1 "reason=NO_REVISION_HEADER"

# T6 — a row that names no Markdown document
write_doc "$D/docs/tracker.md" 4 2026-01-02T03:04:05Z
{ printf '# project\n\n%s\n|\| Document \| Last modified \| Revision \| Markdown \| HTML \| PDF \|\n|---|---|---|---|---|---|\n| Tracker | 2026-01-02T03:04:05Z | 4 | — | — | — |\n%s\n' "$BEGIN" "$END"; } > "$D/README.md"
expect_rc "T6 mutation (row names no Markdown document)" 1 "reason=NO_MD_LINK"

# T7 — the field-table §11.4.44 shape must PASS (the reader must not be blind to it)
printf '# doc\n\n| Field | Value |\n|---|---|\n| Revision | 4 |\n| Last modified | 2026-01-02T03:04:05Z |\n' > "$D/docs/tracker.md"
write_readme docs/tracker.md 4 2026-01-02T03:04:05Z
expect_rc "T7 field-table header shape is read (no false refusal)" 0 "VERDICT: PASS"

# T8 — SKIP: this project publishes no marker section
printf '# project\n\nno doc-link section\n' > "$D/README.md"
expect_rc "T8 marker-less README SKIPs (never a PASS)" 3 "VERDICT: SKIP"

# T9 — SKIP: a marker section holding no rows
printf '# project\n\n%s\n%s\n' "$BEGIN" "$END" > "$D/README.md"
expect_rc "T9 empty section SKIPs (never a PASS)" 3 "VERDICT: SKIP"

# T10 — restore → PASS again
write_readme docs/tracker.md 4 2026-01-02T03:04:05Z
expect_rc "T10 restore after mutations" 0 "VERDICT: PASS"

echo
if [ "$fail_count" -gt 0 ]; then
    echo "MUTATION-TEST: FAIL — ${fail_count} sub-case(s) did not behave as required; CM-README-DOC-LINK-FRESHNESS is not proven load-bearing"
    exit 1
fi
echo "MUTATION-TEST: PASS — golden-good PASSes; stale revision, stale last-modified, absent document, header-less document and link-less row each FAIL citing their own reason; field-table headers are read; marker-less and row-less sections SKIP; restore PASSes"
exit 0
