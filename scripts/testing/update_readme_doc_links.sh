#!/usr/bin/env bash
# Purpose:  §11.4.57 "README.md doc-link section" + §11.4.212 "README is the entry point for
#           every document". Keeps ONE table in README.md listing every tracked-items and status
#           document with its revision and last-modified time, read from the document's own
#           §11.4.44 header, and replaces only the text between two explicit markers.
#
#           Why a generator and not hand editing: the table must never lie about a document's
#           revision. Reading the literal out of each header is the only way to know it (§11.4.44
#           forbids inferring freshness from mtime or the commit log), and a human maintaining 8+
#           rows by hand will eventually paste a stale number.
#
#           Three header forms are handled because this repository really contains all three:
#             bold form   **Revision:** 2                **Last modified:** 2026-12-03T19:17:41Z
#             table form  | Revision | 3 |               | Last modified | 2026-10-05T09:59:56Z |
#             table+alias | Revision | 6 |               | Written | 2026-12-03 17:15 UTC |
#           A document with NO header is emitted with "—" (never a guessed value) and reported,
#           because §11.4.44 requires the header: the run then exits 3 rather than pretending.
#
# Usage:    scripts/testing/update_readme_doc_links.sh [--check] [--readme <path>] [--quiet]
#             (default)  rewrite the section in place, then exit 0 (all headers present)
#                        or 3 (some document lacks a §11.4.44 header)
#             --check    write nothing; exit 0 if up to date, 1 if it would change, 3 if a
#                        header is missing (a missing header is reported either way)
#
# Inputs:   README.md and the documents enumerated below; nothing else is read.
# Outputs:  the README section between <!-- doc-link-section:begin --> and ...:end -->
# Side-effects: rewrites README.md unless --check (a symlinked README is resolved and its target written; under an exclusive flock on the README's directory,
#           bounded wait README_LOCK_WAIT seconds, default 60; written via a same-directory temp file and an
#           atomic rename that keeps the README's mode; a README that is not writable, or a failed write,
#           exits 1 and prints no success). README.html / README.pdf / README.docx are NOT touched: after a
#           README change re-render the governed twins with
#           `DOCS=README bash scripts/render/render-governance-twins.sh` (never the plain-template exporter,
#           which drops the governance theme and the PDF seal). No other file is touched.
# Dependencies: bash, awk, sed, flock, coreutils; documents must be readable.
# Cross-references: docs/scripts/update_readme_doc_links.md, §11.4.44, §11.4.57, §11.4.59,
#                   §11.4.60, §11.4.212; tests/testing/test_update_readme_doc_links.sh
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
README="$ROOT/README.md"
CHECK=0
QUIET=0

while [ $# -gt 0 ]; do
    case "$1" in
        --check) CHECK=1 ;;
        --quiet) QUIET=1 ;;
        --readme) shift; README="${1:?--readme needs a path}" ;;
        -h|--help) sed -n '2,40p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) printf 'update_readme_doc_links: unknown argument %s\n' "$1" >&2; exit 2 ;;
    esac
    shift
done

say() { [ "$QUIET" -eq 1 ] || printf 'update_readme_doc_links: %s\n' "$*"; }
BEGIN_MARK='<!-- doc-link-section:begin -->'
END_MARK='<!-- doc-link-section:end -->'
HEADING='## Tracked-Items + Status Documents'

[ -f "$README" ] || { printf 'update_readme_doc_links: README not found: %s\n' "$README" >&2; exit 2; }

# --- serialise writers ---------------------------------------------------------
# Two parallel runs (e.g. two doc_revision_bump.sh --force) used to interleave `cat >README` and
# truncate or double the table. Lock the README's directory for the whole read+render+write, so no
# lock file is left in the tree. Fail loud when the lock cannot be had within the bound.
# A symlinked README is resolved first: the TARGET is locked and rewritten, the link is kept.
README="$(readlink -f -- "$README")" || { printf 'update_readme_doc_links: cannot resolve %s\n' "$README" >&2; exit 2; }
[ -f "$README" ] || { printf 'update_readme_doc_links: README target not found: %s\n' "$README" >&2; exit 2; }
README_DIR="$(dirname -- "$README")"
LOCK_WAIT="${README_LOCK_WAIT:-60}"
case "$LOCK_WAIT" in ''|*[!0-9]*) printf 'update_readme_doc_links: README_LOCK_WAIT must be a non-negative integer (got %s)\n' "$LOCK_WAIT" >&2; exit 2 ;; esac
command -v flock >/dev/null 2>&1 || { printf 'update_readme_doc_links: flock not found — cannot serialise README writers\n' >&2; exit 2; }
exec 9<"$README_DIR" || { printf 'update_readme_doc_links: cannot open %s for locking\n' "$README_DIR" >&2; exit 2; }
flock -w "$LOCK_WAIT" 9; lrc=$?
case "$lrc" in
    0) ;;
    1) printf 'update_readme_doc_links: timed out waiting for the README lock (%ss)\n' "$LOCK_WAIT" >&2; exit 2 ;;
    *) printf 'update_readme_doc_links: flock failed (rc=%s) — cannot serialise README writers\n' "$lrc" >&2; exit 2 ;;
esac

# --- document enumeration ---------------------------------------------------
# The fixed set is §11.4.57's; the Status pair is discovered per §11.4.212 so a new integration
# cannot silently stay unlinked from the entry point.
TMPD="$(mktemp -d "${TMPDIR:-/tmp}/readme-links.XXXXXX")" || exit 2
trap 'rm -rf "${TMPD:?}"' EXIT
LIST="$TMPD/docs.txt"
: >"$LIST"
{
    for f in docs/Issues.md docs/Issues_Summary.md docs/Fixed.md docs/Fixed_Summary.md docs/CONTINUATION.md; do
        [ -f "$ROOT/$f" ] && printf '%s\n' "$f"
    done
    # Every Status.md, and its Status_Summary.md sibling when it exists (§11.4.56).
    while IFS= read -r st; do
        rel="${st#"$ROOT"/}"
        printf '%s\n' "$rel"
        sib="${rel%Status.md}Status_Summary.md"
        [ -f "$ROOT/$sib" ] && printf '%s\n' "$sib"
    done < <(find "$ROOT/docs" -name 'Status.md' -type f 2>/dev/null | sort)
} >>"$LIST"

[ -s "$LIST" ] || { printf 'update_readme_doc_links: no documents found — refusing to write an empty table\n' >&2; exit 2; }

# --- header extraction ------------------------------------------------------
# print_rev <file> — the literal revision, or empty when absent.
print_rev() {
    sed -n -e 's/^\*\*Revision:\*\*[[:space:]]*\([0-9][0-9]*\).*/\1/p' \
           -e 's/^|[[:space:]]*Revision[[:space:]]*|[[:space:]]*\([0-9][0-9]*\)[[:space:]]*|.*/\1/p' \
           "$1" 2>/dev/null | head -1
}

# print_lastmod <file> — the literal timestamp, or empty when absent.
print_lastmod() {
    sed -n -e 's/^\*\*Last modified:\*\*[[:space:]]*\(.*[^[:space:]]\)[[:space:]]*$/\1/p' \
           -e 's/^|[[:space:]]*Last modified[[:space:]]*|[[:space:]]*\(.*[^[:space:]]\)[[:space:]]*|.*/\1/p' \
           -e 's/^|[[:space:]]*Written[[:space:]]*|[[:space:]]*\(.*[^[:space:]]\)[[:space:]]*|.*/\1/p' \
           "$1" 2>/dev/null | head -1
}

# link_or_dash <path relative to repo> — a markdown link if the file exists, else an em dash.
link_or_dash() {
    if [ -f "$ROOT/$1" ]; then printf '[%s](%s)' "${1##*.}" "$1"; else printf '—'; fi
}

# --- render -----------------------------------------------------------------
RAW="$TMPD/rows.txt"
: >"$RAW"
MISSING=0
while IFS= read -r rel; do
    [ -n "$rel" ] || continue
    abs="$ROOT/$rel"
    rev="$(print_rev "$abs")"
    mod="$(print_lastmod "$abs")"
    if [ -z "$rev" ] || [ -z "$mod" ]; then
        MISSING=$((MISSING + 1))
        say "NO §11.4.44 HEADER: $rel (revision='${rev:-none}' last-modified='${mod:-none}')"
    fi
    # Label is the repository-relative path without the docs/ prefix and the extension, so two
    # Status.md files in different domains can never render as two identical "Status" rows.
    label="${rel#docs/}"; label="${label%.md}"
    # The document cell links the markdown; the sibling columns are separate so a reader can
    # see at a glance that the .html/.pdf were NOT produced rather than assume they exist.
    md_cell="$(link_or_dash "$rel")"
    html_rel="${rel%.md}.html"
    pdf_rel="${rel%.md}.pdf"
    html_cell="$(link_or_dash "$html_rel")"
    pdf_cell="$(link_or_dash "$pdf_rel")"
    printf '| %s | %s | %s | %s | %s | %s |\n' \
        "$label" "${mod:-—}" "${rev:-—}" "$md_cell" "$html_cell" "$pdf_cell" >>"$RAW" \
        || { printf 'update_readme_doc_links: writing the row list failed — README unchanged\n' >&2; exit 1; }
done <"$LIST"

ROWS="$(wc -l <"$RAW" | tr -d ' ')"
[ "$ROWS" -gt 0 ] || { printf 'update_readme_doc_links: rendered zero rows — refusing\n' >&2; exit 2; }

SECTION="$TMPD/section.md"
# One && chain: the status of EVERY command counts, not only the last one (a killed `cat` of the rows must fail the run).
{
    printf '%s\n' "$BEGIN_MARK" &&
    printf '%s\n\n' "$HEADING" &&
    printf 'Every tracked-items and status document, with the revision literal read out of its own\n' &&
    printf 'header (§11.4.44 — never from mtime or the commit log). Generated by\n' &&
    printf '`scripts/testing/update_readme_doc_links.sh` (§11.4.57); do not hand edit these rows.\n' &&
    printf 'The HTML/PDF columns show `—` where that sibling has not been produced, rather than\n' &&
    printf 'implying it exists (§11.4.60 keeps the three formats in sync when export is enabled).\n\n' &&
    printf '| Document | Last modified | Revision | Markdown | HTML | PDF |\n' &&
    printf '|---|---|---|---|---|---|\n' &&
    cat "$RAW" &&
    printf '\n%s\n' "$END_MARK"
} >"$SECTION" || { printf 'update_readme_doc_links: writing the section failed — README unchanged\n' >&2; exit 1; }

# --- splice ------------------------------------------------------------------
NEW="$TMPD/README.new"
# Whole-line detection, the same test the splice awk uses: both markers merely mentioned inline in prose are NOT a block.
if grep -qxF "$BEGIN_MARK" "$README" && grep -qxF "$END_MARK" "$README"; then
    awk -v b="$BEGIN_MARK" -v e="$END_MARK" -v sec="$SECTION" '
        BEGIN { while ((getline line < sec) > 0) block = block line "\n"; inblock = 0; done = 0 }
        $0 == b { inblock = 1; if (!done) { printf "%s", block; done = 1 } ; next }
        $0 == e { inblock = 0; next }
        inblock { next }
        { print }
        END { if (!done) { printf "\n%s\n", block } }
    ' "$README" >"$NEW" || { printf 'update_readme_doc_links: splice failed — README unchanged\n' >&2; exit 1; }
    # Expected length of the result: README lines, minus every line of every marker block, plus the new section.
    DROPPED="$(awk -v b="$BEGIN_MARK" -v e="$END_MARK" '$0==b{i=1} i{n++} $0==e{i=0} END{print n+0}' "$README")" || DROPPED=""
else
    # No markers yet: append the section at the end so nothing existing is disturbed.
    { cat "$README" && printf '\n' && cat "$SECTION"; } >"$NEW" || { printf 'update_readme_doc_links: append failed — README unchanged\n' >&2; exit 1; }
    DROPPED="-1"
fi

[ -s "$NEW" ] || { printf 'update_readme_doc_links: refusing to write an empty README\n' >&2; exit 2; }
# Completeness: a partial $NEW (awk killed, file-size limit, disk full) must never reach README.
lines() { awk 'END{print NR+0}' "$1"; }
L_OLD="$(lines "$README")"; L_SEC="$(lines "$SECTION")"; L_NEW="$(lines "$NEW")"
if [ "$DROPPED" = "-1" ]; then
    # The append branch adds one separator newline only when README already ends in a newline
    # (otherwise that printf just terminates README's last line).
    EXTRA=1; [ -n "$(tail -c 1 -- "$README")" ] && EXTRA=0
    EXPECT=$((L_OLD + EXTRA + L_SEC))
else
    case "$DROPPED" in ''|*[!0-9]*) printf 'update_readme_doc_links: cannot measure the old block — README unchanged\n' >&2; exit 1 ;; esac
    EXPECT=$((L_OLD - DROPPED + L_SEC))
fi
if [ "$L_NEW" != "$EXPECT" ] \
   || [ "$(grep -cxF "$BEGIN_MARK" "$NEW")" != 1 ] || [ "$(grep -cxF "$END_MARK" "$NEW")" != 1 ]; then
    printf 'update_readme_doc_links: rendered README is incomplete (%s lines, expected %s) — README unchanged\n' "$L_NEW" "$EXPECT" >&2
    exit 1
fi

if cmp -s "$README" "$NEW"; then
    say "up to date ($ROWS documents)"
    [ "$MISSING" -eq 0 ] || { printf 'update_readme_doc_links: %d document(s) lack a §11.4.44 header (§11.4.44 violation, not a generator error)\n' "$MISSING" >&2; exit 3; }
    exit 0
fi

if [ "$CHECK" -eq 1 ]; then
    say "DRIFT: README.md would change ($ROWS documents)"
    [ "$MISSING" -eq 0 ] || printf 'update_readme_doc_links: %d document(s) lack a §11.4.44 header\n' "$MISSING" >&2
    exit 1
fi

if [ ! -w "$README" ]; then
    printf 'update_readme_doc_links: %s is not writable — nothing written\n' "$README" >&2
    exit 1
fi
# Temp file in the same directory + rename = readers never see a truncated README; mode is preserved.
OUT="$(mktemp "$README_DIR/.README.new.XXXXXX")" || { printf 'update_readme_doc_links: cannot create a temp file in %s\n' "$README_DIR" >&2; exit 1; }
trap 'rm -f "${OUT:-}"; rm -rf "${TMPD:?}"' EXIT
if ! { cat "$NEW" >"$OUT" && cmp -s "$NEW" "$OUT" && chmod --reference="$README" "$OUT" && mv -f "$OUT" "$README"; }; then
    printf 'update_readme_doc_links: writing %s failed — README unchanged\n' "$README" >&2
    exit 1
fi
say "wrote $ROWS row(s) into $README"
if [ "$MISSING" -gt 0 ]; then
    printf 'update_readme_doc_links: %d document(s) lack a §11.4.44 header and were rendered as "—"\n' "$MISSING" >&2
    exit 3
fi
exit 0
