#!/usr/bin/env bash
# cm_readme_doc_link_section_present.sh — CM-README-DOC-LINK-SECTION-PRESENT gate (§11.4.57).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.57 makes the project README the canonical index of every tracked-items
# and status document. Its first pre-build gate is `CM-README-DOC-LINK-SECTION-PRESENT`:
#
#   "README.md contains the literal `Tracked-Items` heading AND both section
#    markers (`<!-- doc-link-section:begin -->`, `<!-- doc-link-section:end -->`)."
#
# This script asserts exactly that, plus the two structural properties without
# which the declared section cannot be the GENERATED section the anchor
# requires (a marker pair whose order is inverted, or duplicated, cannot bound a
# replaceable region — `scripts/testing/update_readme_doc_links.sh` replaces the
# text BETWEEN the first begin marker and the first end marker), and plus the
# mandated column set of the table inside it (§11.4.57 lists the six columns
# `Document` / `Last modified` / `Revision` / `Markdown` / `HTML` / `PDF`).
#
# Honest boundary (§11.4.6): this gate proves the section EXISTS with the right
# shape. It does NOT prove every canonical document has a ROW
# (`CM-README-DOC-LINK-ROWS-COMPLETE`) and does NOT prove any row is FRESH
# (`CM-README-DOC-LINK-FRESHNESS`) — those are separate gates, never implied
# here.
#
# ── Control needle (§11.4.201(7)(b)) ────────────────────────────────────────
# "the marker is absent" and "the scan cannot see markers" are different facts
# that produce the identical quiet empty result (§11.4.201(6) FALSE-NULL). Before
# any absence is reported, the SAME greps, through the SAME path, are run against
# a synthetic sample containing one of each needle; if the needles are not seen,
# the gate reports BLIND (exit 2) and claims nothing about the README.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_readme_doc_link_section_present.sh [--root <project-root>] [--quiet]
#     --root DIR   project root holding README.md (default: this script's repo)
#     --quiet      suppress PASS lines (FAIL/BLIND lines are always printed)
#     -h|--help    print this header
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   <root>/README.md. No environment variable affects the verdict: `--root` is
#   the only selector, so no ambient override can silently change the answer.
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   One `✅ PASS` / `❌ FAIL` line per check, then a summary line. Nothing else
#   on stdout; diagnostics on stderr.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Read-only with respect to the repository. Control-needle fixtures live in a
#   `mktemp -d`, removed on exit.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, grep, awk, sed, mktemp. Parses clean under `bash -n`.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.57 (the anchor), §11.4.201(6)/(7)(b) (control needle), §11.4.201(1)
#   (never refuse a correct tree), §11.4.6, §1.1 (paired mutation:
#   cm_readme_doc_link_section_present_mutation_test.sh), and the sibling gates
#   CM-README-DOC-LINK-ROWS-COMPLETE / CM-README-DOC-LINK-FRESHNESS.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND (the instrument could not be certified) · 64 usage.
#
# Classification: universal (§11.4.17).

set -uo pipefail

GATE="CM-README-DOC-LINK-SECTION-PRESENT"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --quiet) QUIET=1; shift ;;
        -h|--help) sed -n '1,70p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done
[ -d "$ROOT" ] || { echo "${GATE}: BLIND -- root not found: $ROOT" >&2; exit 2; }
ROOT="$(cd "$ROOT" && pwd)"
README="$ROOT/README.md"

FAILN=0
say()  { [ "$QUIET" -eq 1 ] || echo "$@"; }
pass() { say "✅ PASS  $1"; }
fail() { echo "❌ FAIL  $1"; FAILN=$((FAILN + 1)); }
blind() { echo "${GATE}: BLIND -- $1" >&2; exit 2; }

BEGIN_MARK='<!-- doc-link-section:begin -->'
END_MARK='<!-- doc-link-section:end -->'
COLS_WANT=(Document 'Last modified' Revision Markdown HTML PDF)

# lines_with_fixed <file> <fixed-string> : 1-based line numbers, one per line
lines_with_fixed() {
    grep -nF -- "$2" "$1" 2>/dev/null | cut -d: -f1
}

# ── Control needle: certify BOTH instruments before any absence is reported ──
needle_dir="$(mktemp -d "${TMPDIR:-/tmp}/cm_readme_doclink.XXXXXX")" || blind "cannot create a scratch dir"
trap 'rm -rf -- "${needle_dir:?}"' EXIT
{
    printf '# Needle Title\n'
    printf '%s\n' "$BEGIN_MARK"
    printf '## Tracked-Items needle\n'
    printf '| %s | %s | %s | %s | %s | %s |\n' Document 'Last modified' Revision Markdown HTML PDF
    printf '%s\n' "$END_MARK"
} > "${needle_dir:?}/NEEDLE.md"

[ "$(lines_with_fixed "${needle_dir:?}/NEEDLE.md" "$BEGIN_MARK" | wc -l)" -eq 1 ] \
    || blind "the marker-search instrument did not see a known-present begin marker (a zero would be blindness, not absence)"
[ "$(grep -cE '^#{1,6}[[:space:]]+.*Tracked-Items' "${needle_dir:?}/NEEDLE.md")" -eq 1 ] \
    || blind "the heading-search instrument did not see a known-present 'Tracked-Items' heading"
needle_cols="$(grep -c '^[[:space:]]*|' "${needle_dir:?}/NEEDLE.md" 2>/dev/null || true)"
[ "${needle_cols:-0}" -ge 1 ] || blind "the table-row instrument did not see a known-present table row"

# ── C1: README exists ────────────────────────────────────────────────────────
if [ ! -f "$README" ]; then
    fail "C1 README.md present at $README — §11.4.57's canonical index has no home"
    echo "----------------------------------------------------------------------"
    echo "❌ ${GATE}: FAIL -- $FAILN check(s) failed"
    exit 1
fi
pass "C1 README.md present at $README"

# ── C2: heading naming the section ───────────────────────────────────────────
head_lines="$(grep -nE '^#{1,6}[[:space:]]+.*Tracked-Items' "$README" 2>/dev/null | cut -d: -f1 || true)"
if [ -n "$head_lines" ]; then
    pass "C2 'Tracked-Items' heading present (line $(printf '%s' "$head_lines" | head -1))"
else
    fail "C2 no markdown heading contains the literal 'Tracked-Items' — the section §11.4.57 mandates is absent"
fi

# ── C3/C4: exactly one of each marker ────────────────────────────────────────
begin_lines="$(lines_with_fixed "$README" "$BEGIN_MARK" || true)"
end_lines="$(lines_with_fixed "$README" "$END_MARK" || true)"
begin_n="$(printf '%s' "$begin_lines" | grep -c . || true)"
end_n="$(printf '%s' "$end_lines" | grep -c . || true)"
if [ "${begin_n:-0}" -eq 1 ]; then
    pass "C3 begin marker present exactly once (line $(printf '%s' "$begin_lines" | head -1))"
else
    fail "C3 begin marker '$BEGIN_MARK' occurs ${begin_n:-0} time(s), expected exactly 1"
fi
if [ "${end_n:-0}" -eq 1 ]; then
    pass "C4 end marker present exactly once (line $(printf '%s' "$end_lines" | head -1))"
else
    fail "C4 end marker '$END_MARK' occurs ${end_n:-0} time(s), expected exactly 1"
fi

# ── C5/C6: ordered pair, then the table inside it ────────────────────────────
if [ "${begin_n:-0}" -eq 1 ] && [ "${end_n:-0}" -eq 1 ]; then
    b="$(printf '%s' "$begin_lines" | head -1)"
    e="$(printf '%s' "$end_lines" | head -1)"
    if [ "$b" -lt "$e" ]; then
        pass "C5 markers bound a region (begin line $b < end line $e)"
    else
        fail "C5 markers are inverted or coincident (begin line $b, end line $e) — no replaceable region exists"
    fi
    if [ "$b" -lt "$e" ]; then
        block="$(sed -n "$((b + 1)),$((e - 1))p" "$README")"
        hdr_row="$(printf '%s\n' "$block" | grep -m1 -E '^[[:space:]]*\|' || true)"
        if [ -z "$hdr_row" ]; then
            fail "C6 the marked region contains no markdown table header row"
        else
            missing=""
            IFS='|' read -r -a _cells <<<"$hdr_row"
            for _want in "${COLS_WANT[@]}"; do
                _found=0
                for _cell in "${_cells[@]}"; do
                    _trim="$(printf '%s' "$_cell" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
                    [ "$_trim" = "$_want" ] && { _found=1; break; }
                done
                [ "$_found" -eq 1 ] || missing="$missing '$_want'"
            done
            if [ -z "$missing" ]; then
                pass "C6 the marked region's table declares all six §11.4.57 columns"
            else
                fail "C6 the marked region's table is missing column(s):$missing"
            fi
        fi
    fi
fi

echo "----------------------------------------------------------------------"
if [ "$FAILN" -ne 0 ]; then
    echo "❌ ${GATE}: FAIL -- $FAILN check(s) failed"
    exit 1
fi
echo "✅ ${GATE}: PASS — README carries the ordered doc-link section with the mandated table columns"
exit 0
