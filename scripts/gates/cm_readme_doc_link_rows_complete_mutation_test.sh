#!/usr/bin/env bash
# cm_readme_doc_link_rows_complete_mutation_test.sh — §1.1 paired mutation test
# for CM-README-DOC-LINK-ROWS-COMPLETE.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §1.1: the mutation must change the CONDITION and the gate must FAIL. The
# condition here is the README DOC-LINK ROW SET plus the set of status documents
# present in the tree, so each case builds a whole scratch project root with its
# own README.md and docs/ tree and runs the gate against it with `--root`. One
# case plants a NEW Status document in the tree (the tree changes, not a record)
# — that is the failure mode the gate exists for: a document with no row.
#
# ── Cases ───────────────────────────────────────────────────────────────────
#   G1 golden-good   — rows for all five base documents          => exit 0
#   G2 missing row   — the CONTINUATION row deleted              => exit 1
#   G3 new document  — docs/dom2/Status.md planted, no row added => exit 1
#   G4 no markers    — the section markers stripped              => exit 1
#   G5 no README     — a tree with no README at all              => exit 3
#   G6 spare row     — a complete set plus an unrelated row      => exit 0
#   L1 LIVE          — the real repository                       => exit 0
#   M1 gate mutant   — the row-match test neutered; G2 must stop failing
#
# ── Usage / Side-effects ────────────────────────────────────────────────────
#   cm_readme_doc_link_rows_complete_mutation_test.sh [--quiet]
#   Scratch roots under `mktemp -d`; the repository is READ only. bash, mktemp,
#   sed, find. Parses clean under `bash -n`.
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §1.1, §11.4.57, §11.4.201(1), §11.4.18 (guide:
#   docs/scripts/cm_readme_doc_link_rows_complete_mutation_test.md).
#
# ── Exit codes ──────────────────────────────────────────────────────────────
#   0 every case behaved as required · 1 at least one did not.
#
# Classification: universal (§11.4.17).

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
GATE_SRC="$HERE/cm_readme_doc_link_rows_complete.sh"
QUIET=0
[ "${1:-}" = "--quiet" ] && QUIET=1
[ -f "$GATE_SRC" ] || { echo "mutation test: gate missing at $GATE_SRC" >&2; exit 1; }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/cm_docrows_mut.XXXXXX")" || exit 1
trap 'rm -rf -- "${WORK:?}"' EXIT

PASSN=0
FAILN=0
ok()  { PASSN=$((PASSN + 1)); [ "$QUIET" -eq 1 ] || echo "  ✅ $1"; }
bad() { FAILN=$((FAILN + 1)); echo "  ❌ $1"; }

# make_readme <dir> <rows-newline-list> [--no-markers]
make_readme() {
    local dir="$1" rows="$2" markers="${3:-}"
    mkdir -p "$dir"
    {
        echo '# Project'
        [ "$markers" = "--no-markers" ] || echo '<!-- doc-link-section:begin -->'
        echo '## Tracked-Items + Status Documents'
        echo
        echo '| Document | Last modified | Revision | Markdown | HTML | PDF |'
        echo '|---|---|---|---|---|---|'
        local r
        while IFS= read -r r; do
            [ -n "$r" ] || continue
            printf '| %s | 2026-01-01T00:00:00Z | 1 | [md](docs/%s.md) | - | - |\n' "$r" "$r"
        done <<< "$rows"
        [ "$markers" = "--no-markers" ] || echo '<!-- doc-link-section:end -->'
    } > "$dir/README.md"
}

run_gate() { # <root> [gate-path]
    local root="$1" gate="${2:-$GATE_SRC}"
    local rc=0
    "$gate" --root "$root" --readme README.md --quiet >"$WORK/out.txt" 2>&1 || rc=$?
    echo "$rc"
}

ALL_ROWS='Issues
Issues_Summary
Fixed
Fixed_Summary
CONTINUATION'

# ── G1 golden-good ─────────────────────────────────────────────────────────
R="$WORK/g1"; make_readme "$R" "$ALL_ROWS"
rc="$(run_gate "$R")"
[ "$rc" = 0 ] && ok "G1 golden-good: rows for all five base documents => exit 0" \
    || bad "G1 golden-good: a complete row set exited ${rc}, expected 0 — false-positive refusal (§11.4.201(1))"

# ── G2 the condition: a required row is absent ─────────────────────────────
R="$WORK/g2"; make_readme "$R" 'Issues
Issues_Summary
Fixed
Fixed_Summary'
rc="$(run_gate "$R")"
[ "$rc" = 1 ] && ok "G2 mutation: the CONTINUATION row deleted => exit 1" \
    || bad "G2 mutation: a missing required row exited ${rc}, expected 1 — the gate is decoration"
grep -q "CONTINUATION" "$WORK/out.txt" && ok "G2 names the missing label (CONTINUATION)" || bad "G2 did not name CONTINUATION"

# ── G3 a NEW status document with no row (the tree changes) ────────────────
R="$WORK/g3"; make_readme "$R" "$ALL_ROWS"
mkdir -p "$R/docs/dom2"
printf '# dom2 Status\n\n**Revision:** 1\n**Last modified:** 2026-01-01T00:00:00Z\n' > "$R/docs/dom2/Status.md"
rc="$(run_gate "$R")"
[ "$rc" = 1 ] && ok "G3 mutation: a newly planted docs/dom2/Status.md with no row => exit 1 (the document-is-unreachable failure mode)" \
    || bad "G3 mutation: a status document with no row exited ${rc}, expected 1"
grep -q "dom2/Status" "$WORK/out.txt" && ok "G3 names the unrowed document (dom2/Status)" || bad "G3 did not name dom2/Status"

# ── G4 markers stripped ────────────────────────────────────────────────────
R="$WORK/g4"; make_readme "$R" "$ALL_ROWS" --no-markers
rc="$(run_gate "$R")"
[ "$rc" = 1 ] && ok "G4 mutation: the section markers stripped => exit 1" \
    || bad "G4 mutation: a markerless README exited ${rc}, expected 1"

# ── G5 no README => SKIP, never PASS ───────────────────────────────────────
R="$WORK/g5"; mkdir -p "$R"
rc="$(run_gate "$R")"
[ "$rc" = 3 ] && ok "G5 no README: exit 3 (SKIP), never a vacuous PASS" \
    || bad "G5 no README: expected exit 3, got ${rc}"

# ── G6 a spare unrelated row is not a violation ────────────────────────────
R="$WORK/g6"; make_readme "$R" "$ALL_ROWS
Some_Other_Document"
rc="$(run_gate "$R")"
[ "$rc" = 0 ] && ok "G6 control: a complete set plus an unrelated row => exit 0 (extra rows are not defects)" \
    || bad "G6 control: an extra row exited ${rc}, expected 0"

# ── L1 LIVE ────────────────────────────────────────────────────────────────
rc=0
"$GATE_SRC" --root "$REPO" --quiet >"$WORK/live.txt" 2>&1 || rc=$?
[ "$rc" = 0 ] && ok "L1 live: the real repository PASSes (7 documents, all rowed)" \
    || bad "L1 live: the real repository exited ${rc}, expected 0"

# ── M1 gate mutant must be KILLED ──────────────────────────────────────────
MUT="$WORK/mutant.sh"
python3 - "$GATE_SRC" "$MUT" <<'PY'
import sys
src, dst = sys.argv[1], sys.argv[2]
s = open(src).read()
s = s.replace('rows "$readme" | grep -Fxq -- "$label" || printf \'MISSING\\t%s\\n\' "$label"',
              'true || printf \'MISSING\\t%s\\n\' "$label"')
open(dst, "w").write(s)
PY
chmod +x "$MUT"
R="$WORK/m1"; make_readme "$R" 'Issues
Issues_Summary
Fixed
Fixed_Summary'
rc="$(run_gate "$R" "$MUT")"
if [ "$rc" = 0 ]; then
    ok "M1 gate mutant killed: neutering the row-match test makes the incomplete README pass (exit 0), so case G2 detects it"
elif [ "$rc" = 2 ]; then
    ok "M1 gate mutant killed: neutering the row-match test trips the gate's own C0 control needle (exit 2 BLIND)"
else
    bad "M1 gate mutant: expected exit 0 or 2, got ${rc} — the harness would not notice a broken gate"
fi

echo "----------------------------------------------------------------------"
echo "SUMMARY $([ "$FAILN" -eq 0 ] && echo PASS || echo FAIL) pass=${PASSN} fail=${FAILN}"
[ "$FAILN" -eq 0 ] || exit 1
exit 0
