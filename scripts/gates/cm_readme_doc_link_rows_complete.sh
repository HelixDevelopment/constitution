#!/usr/bin/env bash
# cm_readme_doc_link_rows_complete.sh — CM-README-DOC-LINK-ROWS-COMPLETE gate
# (§11.4.57).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.57 mandates a README section whose heading contains the literal
# `Tracked-Items`, rendering a row per tracked-items / status document between
# the markers `<!-- doc-link-section:begin -->` and `<!-- doc-link-section:end
# -->`. It names the required document set: "Links to: Issues.md +
# Issues_Summary.md, Fixed.md + Fixed_Summary.md, CONTINUATION.md, every
# `docs/**/Status.md` + its Status_Summary.md pair. Status docs auto-discovered
# by the generator via `find docs -name 'Status.md'`." The companion deferred
# gate `CM-README-DOC-LINK-FRESHNESS` decides whether the row VALUES are
# current; THIS gate decides whether the row SET is complete, which is the
# stronger failure mode: a document with no row is invisible to every reader,
# while a stale row is at least present.
#
# Checks:
#   C0 control needle — a scratch README whose section omits one required row
#      is run through the SAME extractor/auditor pair first; if the auditor
#      does not name exactly the omitted label, the gate is BLIND (exit 2).
#   C1 both markers exist and are ordered (missing ⇒ FAIL, never SKIP: §11.4.57
#      mandates the section, and `CM-README-DOC-LINK-SECTION-PRESENT` gates its
#      mere presence — this gate is the ROW SET on top of it).
#   C2 a table (a `|`-delimited header plus separator) exists inside them.
#   C3 every required label has a row: the five base documents
#      (Issues, Issues_Summary, Fixed, Fixed_Summary, CONTINUATION) plus
#      `docs/<rel>/Status` and `docs/<rel>/Status_Summary` for every
#      `docs/**/Status.md` / `Status_Summary.md` found in the tree.
#
# ── Honest boundary (§11.4.6) ───────────────────────────────────────────────
# Presence of a row is not presence of a WORKING link: whether the Markdown /
# HTML / PDF cells point at files that exist is `CM-README-DOC-LINK-FRESHNESS`'s
# neighbouring concern and the export-parity family (§11.4.59 / §11.4.60).
# This gate decides the ROW SET only, which is what its name claims.
#
# ── Usage ───────────────────────────────────────────────────────────────────
#   cm_readme_doc_link_rows_complete.sh [--root DIR] [--readme RELPATH] [--quiet]
#     --readme RELPATH  README path relative to the root (default README.md)
#     --quiet           suppress PASS lines
#     -h|--help         print this header
#
# ── Inputs ──────────────────────────────────────────────────────────────────
#   `<root>/<readme>` and the `Status.md` / `Status_Summary.md` documents found
#   under `<root>/docs`. No environment variable affects the verdict.
#
# ── Outputs ─────────────────────────────────────────────────────────────────
#   `✅ PASS` / `❌ FAIL` lines, one FAIL per missing label, then a summary.
#
# ── Side-effects / Dependencies ─────────────────────────────────────────────
#   Read-only over the project; the needle README lives in a `mktemp -d` removed
#   on exit. Needs bash, awk, find, mktemp. Parses clean under `bash -n`.
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §11.4.57 (the anchor), §11.4.44 (the revision header each row quotes —
#   freshness is the sibling gate's subject), §11.4.212 (README as the entry
#   point of every document), §11.4.60 (export parity), §11.4.201(6),
#   §1.1 (paired mutation: cm_readme_doc_link_rows_complete_mutation_test.sh),
#   §11.4.18 (guide: docs/scripts/cm_readme_doc_link_rows_complete.md).
#
# ── Exit codes ──────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND · 3 SKIP (no README in this project) · 64 usage.
#
# Classification: universal (§11.4.17).

set -uo pipefail

GATE="CM-README-DOC-LINK-ROWS-COMPLETE"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
README="README.md"
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --readme) [ $# -ge 2 ] || { echo "${GATE}: --readme needs a value" >&2; exit 64; }; README="$2"; shift 2 ;;
        --quiet) QUIET=1; shift ;;
        -h|--help) sed -n '1,100p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done
[ -d "$ROOT" ] || { echo "${GATE}: BLIND -- root not found: $ROOT" >&2; exit 2; }
ROOT="$(cd "$ROOT" && pwd)"

FAILN=0
say()  { [ "$QUIET" -eq 1 ] || echo "$@"; }
pass() { say "✅ PASS  $1"; }
fail() { echo "❌ FAIL  $1"; FAILN=$((FAILN + 1)); }
blind() { echo "${GATE}: BLIND -- $1" >&2; exit 2; }
skip()  { echo "${GATE}: SKIP -- $1"; exit 3; }

# rows <readme> : prints the section's table row LABELS, one per line.
rows() {
    awk '
        /<!-- doc-link-section:begin -->/ { inb = 1; next }
        /<!-- doc-link-section:end -->/   { inb = 0; next }
        inb && /^\|/ {
            line = $0
            sub(/^\|[[:space:]]*/, "", line)
            sub(/[[:space:]]*\|.*$/, "", line)
            if (line == "" || line ~ /^-+$/ || line == "Document") next
            print line
        }
    ' "$1"
}

# audit <readme> <required-file> : prints "MISSING<TAB>label" per absent label.
audit() {
    local readme="$1" required="$2" label
    while IFS= read -r label; do
        [ -n "$label" ] || continue
        rows "$readme" | grep -Fxq -- "$label" || printf 'MISSING\t%s\n' "$label"
    done < "$required"
}

# required_labels <root> : the §11.4.57 required set, one label per line.
required_labels() {
    local root="$1" rel
    printf '%s\n' Issues Issues_Summary Fixed Fixed_Summary CONTINUATION
    while IFS= read -r rel; do
        [ -n "$rel" ] || continue
        printf '%s\n' "${rel#docs/}" | sed 's/\.md$//'
    done < <(cd "$root" && find docs -type f \( -name 'Status.md' -o -name 'Status_Summary.md' \) 2>/dev/null | sort)
}

WORK="$(mktemp -d "${TMPDIR:-/tmp}/cm_doc_link_rows.XXXXXX")" || blind "cannot create a scratch dir"
trap 'rm -rf -- "${WORK:?}"' EXIT

# ── C0: certify the auditor on a synthetic README ──────────────────────────
printf '%s\n' Issues Issues_Summary Fixed CONTINUATION > "$WORK/needle_required.txt"
cat > "$WORK/needle_readme.md" <<'MD'
# Project
<!-- doc-link-section:begin -->
## Tracked-Items + Status Documents

| Document | Last modified | Revision | Markdown | HTML | PDF |
|---|---|---|---|---|---|
| Issues | 2026-01-01T00:00:00Z | 1 | [md](docs/Issues.md) | - | - |
| Issues_Summary | 2026-01-01T00:00:00Z | 1 | [md](docs/Issues_Summary.md) | - | - |
| Fixed | 2026-01-01T00:00:00Z | 1 | [md](docs/Fixed.md) | - | - |
<!-- doc-link-section:end -->
MD
needle_bad="$(audit "$WORK/needle_readme.md" "$WORK/needle_required.txt" | cut -f2 | tr '\n' ' ')"
case "$(printf '%s' "$needle_bad" | tr -d '[:space:]')" in
    CONTINUATION) pass "C0 control needle: the auditor names exactly the omitted required row (CONTINUATION) and accepts the three present rows" ;;
    '') blind "the auditor did not flag an omitted required row — a clean real README would be blindness, not compliance" ;;
    *)  blind "the auditor flagged '${needle_bad}' for a sample whose only omission is CONTINUATION — the instrument is not measuring what this gate claims" ;;
esac

# ── C1: README + markers ───────────────────────────────────────────────────
[ -f "$ROOT/$README" ] || skip "no ${README} in this project — §11.4.57 binds a project README, and this tree has none"
grep -Fq -- '<!-- doc-link-section:begin -->' "$ROOT/$README" \
    || { fail "C1 ${README} has no '<!-- doc-link-section:begin -->' marker — §11.4.57 mandates the section (its presence alone is CM-README-DOC-LINK-SECTION-PRESENT's subject; the row set cannot exist without it)"; echo "❌ ${GATE}: FAIL -- 1 check(s) failed"; exit 1; }
grep -Fq -- '<!-- doc-link-section:end -->' "$ROOT/$README" \
    || { fail "C1 ${README} has no '<!-- doc-link-section:end -->' marker — the section is unterminated, so its row set cannot be read"; echo "❌ ${GATE}: FAIL -- 1 check(s) failed"; exit 1; }
BEG="$(grep -nF -- '<!-- doc-link-section:begin -->' "$ROOT/$README" | head -1 | cut -d: -f1)"
END="$(grep -nF -- '<!-- doc-link-section:end -->' "$ROOT/$README" | head -1 | cut -d: -f1)"
[ "$BEG" -lt "$END" ] || { fail "C1 the doc-link markers are inverted (begin at line ${BEG}, end at line ${END})"; echo "❌ ${GATE}: FAIL -- 1 check(s) failed"; exit 1; }
pass "C1 ${README} carries an ordered doc-link section (lines ${BEG}..${END})"

# ── C2: a table inside the section ─────────────────────────────────────────
awk -v b="$BEG" -v e="$END" 'NR>b && NR<e && /^\|/ {n++} END {exit (n>=3 ? 0 : 1)}' "$ROOT/$README" \
    || { fail "C2 the doc-link section contains no table (a header row, a separator row and at least one document row are required)"; echo "❌ ${GATE}: FAIL -- 1 check(s) failed"; exit 1; }
pass "C2 the section carries a table"

# ── C3: every required label has a row ─────────────────────────────────────
required_labels "${ROOT:?}" > "$WORK/required.txt"
REQ_N="$(grep -c . "$WORK/required.txt")"
MISSING="$(audit "$ROOT/$README" "$WORK/required.txt")"
if [ -z "$MISSING" ]; then
    pass "C3 all ${REQ_N} required document(s) have a row (5 base + every docs/**/Status.md and Status_Summary.md pair found in the tree)"
else
    while IFS=$'\t' read -r kind label; do
        [ -n "$label" ] || continue
        fail "C3 required document '${label}' has no row in the ${README} doc-link section — §11.4.57 requires a row for EVERY tracked-items / status document, and an absent row makes the document unreachable from the mandated entry point"
    done <<< "$MISSING"
fi

echo "----------------------------------------------------------------------"
if [ "$FAILN" -ne 0 ]; then
    echo "❌ ${GATE}: FAIL -- ${FAILN} check(s) failed"
    exit 1
fi
echo "✅ ${GATE}: PASS — ${REQ_N} required document(s) all have a row"
exit 0
