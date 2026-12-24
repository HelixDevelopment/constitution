#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_exported_doc_visually_validated.sh — CM-EXPORTED-DOC-VISUALLY-VALIDATED gate
# (§11.4.168, the exported-document arm of the §11.4.106 docs chain).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.60 / §11.4.59 / §11.4.168 require the rendered `.html` + `.pdf` twins of a
# tracked document to travel with the Markdown and to be VALIDATED, not merely to
# have a newer mtime. Until now this gate was a NAME with no code: it sat in the
# §11.4.227 named-gate ledger as the registered deferral OWED-GATE-192 and in no
# executable seam. MEASURED 2026-12-08 on this tree: no script under scripts/ runs
# an export-validation and reports a verdict (the export writers — pandoc /
# weasyprint — are invoked to PRODUCE the twins and never to INSPECT them), so a
# twin truncated, emptied or rendered from the wrong source passed every existing
# check: the §11.4.60 composite gate compares MTIMES ONLY, which proves an export
# RAN, never that the bytes it wrote carry the document.
#
# ── Why a per-twin OPEN is the only honest instrument (§11.4.38) ─────────────
# "The file exists and is newer" is the artefact-class assertion §11.4.38 forbids:
# a 0-byte or error-page HTML twin satisfies it exactly. So every twin is OPENED
# and asked to prove it carries its own source: the source's H1 text must appear
# in the rendered bytes (HTML) or in the extractable text (PDF). A twin that cannot
# answer is a defect, not a pass.
#
# ── What it FAILs on (exit 1) ────────────────────────────────────────────────
# Per exported pair, each violation is printed as `FAIL: <twin> <reason>` (§11.4.32(3)
# requires a FAIL that names the rule AND the offending path):
#   DEGENERATE   the twin is smaller than the declared floor (default 1024 bytes) —
#                an empty or error-page export
#   NO-H1        the twin's bytes carry no H1-bearing text at all
#   H1-ABSENT    the source's H1 text is not in the twin — the export was rendered
#                from a different source, or the twin is stale beyond its mtime
#   (STALE is ADVISORY, not a FAIL: mtime parity is §11.4.60, owned by the composite gate.)
#   PDF-EMPTY    the PDF yields no extractable text
#   PDF-UNREADABLE  the extractor is PROVEN able to see (control probe below) yet exits
#                non-zero (or times out) on THIS file; the cause (corrupt file, truncated
#                file, extractor fault, hang) is NOT determined here (G6-R3-1, G6-R5-3)
#   UNVERIFIED   the HTML twin cannot be read (a FAIL line; its content is UNCONFIRMED)
# VERDICT PRECEDENCE (same as scripts/verify-all-constitution-rules.sh, FAIL over BLIND):
# a defect PROVEN by an arm that could run is a FAIL even when another arm (the PDF
# extractor) could not run; the unmeasured arm is DISCLOSED in the FAIL line, never hidden.
#
# ── ONE precedence function, ONE expected-verdict table (structural round, G6-R5) ──
# Every verdict comes out of the single function decide() (below), from three facts:
# pairs found, defects proven, PDF arm unmeasured. `--decide P F U` prints its answer
# (`<exit> <TOKEN>`) without measuring anything. The expected verdict of EVERY cell of
# {extractor state} x {HTML outcome} x {PDF outcome} x {pair count} is stated ONCE, in
# scripts/gates/cm_exported_doc_visually_validated_matrix.tsv; the paired test builds each
# cell as a real fixture, runs the gate, and checks exit code, header token and
# disclosure text against that table, checks decide() against the table's fact columns,
# and checks the table is complete (the cross product of the vocabularies, no cell
# missing, none twice). Extractor states: ok, absent, broken-127 (exits 127),
# broken-garbage (exit 0, wrong text), broken-failrc (real text, then exit 1),
# exit0-empty (exit 0, no text), probe-partial (exit 0, only part of the probe phrase),
# timeout (hangs past the time limit). Everything but ok and absent is reported BROKEN.
#
# ── What "the twin's own heading" means (HTML arm, round 6) ───────────────────
# The identity of an HTML twin is a property of the HTML5 TREE, not of a browser's pixels: the text of the first `h1` element that is
# not inside a `template` and has no `title` class token (pandoc's title-metadata heading, made from the FILE NAME), in the tree an
# HTML5 parser (tinyhtml5 2.0.0 / 2.1.0, the parser WeasyPrint itself uses, scripting off) builds. scripts/gates/lib/html_first_h1.py
# computes it (whitespace collapsed to single ASCII spaces, entities decoded by the parser, comments and CDATA-as-comment never text),
# and the gate compares it with the source H1 after the folding half of `norm` (norm_text: no tag strip and no entity fold on the twin side).
# NOT considered: CSS. A hidden, display:none or closed-<details> h1 counts (it is in the tree, never rendered); <noscript> counts;
# a heading inside <select> is dropped by tinyhtml5 where Blink keeps it (Chromium 159 was measured against every oracle row,
# docs/findings/g6_html_oracle_chromium_159.tsv). A helper that cannot answer (no usable python3, self-check failure, timeout, memory
# limit, byte cap, parser error, an answer of more than one line) makes the HTML arm UNMEASURED: BLIND, or FAIL when a defect is proven elsewhere.
#
# ── What it reports BLIND (exit 2) on, and why that is not a FAIL ────────────
# The false-null (§11.4.201(6)) is the defect class this gate must not reproduce: a
# broken extractor and a clean corpus return the same silence.
#   USAGE        bad argument, unmeasurable --root
#   UNVERIFIED   the PDF extractor cannot see while a PDF twin is in scope AND no defect
#                was proven elsewhere: `pdftotext` is ABSENT (command -v fails), or it is
#                present but BROKEN (it fails, times out, or returns other than the known
#                string on the control probe, a known PDF). Per-file failure of a
#                proven-good extractor is NOT this case: it is PDF-UNREADABLE, a FAIL.
#   UNVERIFIED   the enumeration itself failed
#   BLIND        the control needle failed
#   (zero exported pairs found is NOT a BLIND: it is a SKIP, exit 3, reported below and never
#   a PASS; a wrong --root and a tree with no export pipeline are indistinguishable, which is
#   why the SKIP line says so. SKIP fails closed for the sweep: it is never read as compliance.)
#
# ── The control needle (§11.4.273, §11.4.201(6)-(7)) ────────────────────────
# Before ANY PASS the SAME extraction functions are run over a scratch pair whose
# H1 text is deliberately ABSENT from its twin. The needle must report H1-ABSENT.
# An extractor that cannot see a planted miss cannot be believed when it reports a
# real tree clean. The needle runs on the PASS path only: on a FAIL the instrument
# has already demonstrated it can see a defect.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash scripts/gates/cm_exported_doc_visually_validated.sh
#   bash scripts/gates/cm_exported_doc_visually_validated.sh --root /path/to/project
#   bash scripts/gates/cm_exported_doc_visually_validated.sh --min-bytes 2048 --quiet
#   bash scripts/gates/cm_exported_doc_visually_validated.sh --no-pdf   # HTML only
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   --root DIR       the tree to MEASURE (default: the tree that owns this gate)
#   --min-bytes N    the non-degeneracy floor for a twin (default 1024)
#   --decide P F U   print the verdict decide() gives for P pairs, F defects, U (0/1)
#                    unmeasured PDF arm, as `<exit> <TOKEN>`, and exit 0; measures nothing
#   --no-pdf         skip the PDF twins (HTML only); WITHOUT this flag a tree whose
#                    PDFs cannot be text-extracted is a BLIND, never a silent pass
#   --quiet          suppress the live per-defect lines and the needle line; the final FAIL
#                    block still prints the first 20 defects, then `... and N more`, and the
#                    verdict line always carries the full count (G6S-R3-9)
#   --help           print this whole block
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   stdout: the measured tree, the pair census, `FAIL: <path> <reason>` lines, the
#   control-needle result and a machine verdict line beginning with PASS / FAIL /
#   BLIND / SKIP (what scripts/verify-all-constitution-rules.sh reads).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0  PASS   every exported twin opened and carried its source's H1, no twin
#             degenerate or stale, and the needle proved the instrument can see
#   1  FAIL   at least one twin violates the mandate; every path is named
#   2  BLIND  NOT compliance and NOT a pass (§11.4.201(6)); the bracketed subclass
#             (USAGE / UNVERIFIED / BLIND) says which
#   3  SKIP   the tree declares no exported twins at all — nothing was owed there
#             (§11.4.3 SKIP-with-reason: `feature_disabled_by_config`)
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   READ-ONLY with respect to the measured tree: it opens files and never rewrites
#   an export. Scratch space is one 0700 directory (cmxdvv_needle.<pid>.<random>) this run creates and removes
#   on every exit path (§11.4.287(C)(3)).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash >= 4.4 (mapfile -d), find, sort, awk, stat, cat, mktemp, timeout (coreutils; without it the HTML arm cannot run
#   under a time limit and is BLIND, and the PDF extractor is unbounded: the gate says both); `pdftotext` (poppler) only for the PDF arm, and
#   only when PDFs are in scope. The HTML arm needs a python3 that can `import tinyhtml5` (the HTML5 parser WeasyPrint itself uses;
#   a host that exports with WeasyPrint has it, a host without it gets an HTML arm that is BLIND, never a pass); interpreter discovery,
#   the override CMXDVV_HTML_PYTHON and the limits CMXDVV_HTML_TIMEOUT / CMXDVV_HTML_VMEM_KB are described in the guide. No network.
#
# ── Honest boundaries (§11.4.6) ─────────────────────────────────────────────
#   * Round 5 (G6S-R4): EVERY extractor invocation reads stdin from /dev/null (the earlier claim that the loop's
#     the loop stdin redirect made the probe's guard redundant was false: the probe runs outside the loop). Each extraction writes
#     to its OWN mktemp file in the 0700 scratch directory, removed after reading (no file: BLIND), so a writer left behind
#     by one extraction cannot reach another pair. Discovery uses `find -H`: symlinked directories and symlinked `.md` files
#     inside the root are NOT followed. The path fence matches the root-relative path, so a --root under .fc_worktrees/ or
#     submodules/ is measured. A dangling or special-file twin (a link to /dev/stdin, a FIFO) is a defect or UNVERIFIED and is
#     never opened. A TERM/INT/HUP during scratch creation sets a flag and exits once the cleanup trap is armed. A path with a
#     newline is printed with the two characters `\n`.
#   * ONE control probe decides the extractor state. It proves the extractor can read the
#     probe file; an extractor that passes it and then misreads a valid PDF still produces
#     a false PDF H1-ABSENT FAIL (single-probe limit, G6-R5-3).
#   * The extractor runs under `timeout` (CMXDVV_PDFTOTEXT_TIMEOUT seconds, a positive integer
#     without a leading zero, default 20; `0` would switch the limit off and is refused; then
#     a kill after 2 more). `timeout` signals only the process group it created for the child,
#     never a group it did not make, and this gate signals no group itself (never a group id
#     <= 1, §11.4.263). MEASURED on uutils coreutils 0.10.0: the TERM reaches the group, but
#     the kill-after KILL reaches only the DIRECT child, so a grandchild that ignores TERM can
#     outlive the limit (pdftotext honours TERM and spawns none; not independently audited
#     for other timeout implementations). The extractor's output goes to a FILE in the scratch
#     directory, never through a pipe the gate waits on, so a grandchild that outlives the limit no
#     longer holds the gate (G6S-R3-5; MEASURED in review G6S-R3: a 15 s TERM-ignoring grandchild held
#     the older, pipe-reading gate 15.4 s standalone and 6.8 s inside a 6 s outer limit, and the
#     file-output form returned at the 2 s limit). The grandchild itself lives on until it ends; the gate
#     neither signals nor waits for it. Case C8 pins the verdict (PDF-UNREADABLE 'timed out') and that
#     the gate returns in about limit + kill-after, long before the grandchild ends.
#     Without a `timeout` binary the run is unbounded; the
#     gate says so in one notice printed right after the PDF-scope line (before the census).
#   * Files are walked in `LC_ALL=C sort` order, so FAIL lines and the 'first unmeasured PDF'
#     do not depend on the caller's locale (G6S-R1-5); the verdict never depended on it.
#   * It proves each twin OPENS, is non-degenerate and CARRIES ITS SOURCE'S H1. It
#     does NOT prove pixel-level fidelity, layout, CSS, fonts or colour: that is
#     §11.4.168's visual proof and needs a rendered screenshot oracle, which this
#     tree does not ship. A twin whose body is truncated after the H1 passes here.
#   * Only H1 identity is checked, deliberately: a body-level diff would duplicate
#     the renderer and disagree with it (§11.4.227). The truncation gap is recorded
#     as the next detector's work, not claimed closed here.
#   * Pair DISCOVERY is "a `.md` that has a `.html` sibling". A document exported
#     ONLY to PDF (no HTML) is therefore not discovered — recorded, not hidden.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.168 exported-document independent visual validation (the anchor)
#   §11.4.60 composite docs sync (mtime parity — the weaker precondition this extends)
#   §11.4.38 installable-asset evidence (open the artefact, never trust its presence)
#   §11.4.201(6)-(7) false-null; §11.4.273 measuring-instrument verification
#   §11.4.227(A) a named gate must be implemented or carry a registered deferral
#   scripts/gates/cm_exported_doc_visually_validated_mutation_test.sh — the paired §1.1 test
#   scripts/gates/cm_exported_doc_visually_validated_matrix.tsv — the expected-verdict table
#   docs/scripts/cm_exported_doc_visually_validated.md — the operator guide
set -uo pipefail

GATE="CM-EXPORTED-DOC-VISUALLY-VALIDATED"
# PDF identity is STRUCTURAL (round 6, fix round 2: G6V2-B-1..B-3): the H1 must EQUAL one whole layout block of the PDF's first two pages
# (`pdftotext -bbox-layout`; a wrapped title is one block of several lines), and the file-stem title block that pandoc puts first
# (`--metadata title=<stem>`) is not identity. No line count, no containment, no prefix.
PDF_PAGES=2
ANCHOR="11.4.168"

ov_note=""   # set below when a test-mode override is honoured; initialised here so the verdict functions never read an unset name
blind()   { local sub="$1"; shift; echo "⚠ $GATE: BLIND (exit 2, $sub) — $*$ov_note"; echo "BLIND $GATE $sub — $*$ov_note"; exit 2; }
failed()  { echo "❌ $GATE: FAIL — $*$ov_note"; echo "FAIL $GATE — $*$ov_note"; exit 1; }
passed()  { echo "✅ $GATE: PASS — $*$ov_note"; echo "PASS $GATE — $*$ov_note"; exit 0; }
skipped() { echo "⏭ $GATE: SKIP (exit 3) — $*"; echo "SKIP $GATE — $*"; exit 3; }

# THE precedence function (the only place a verdict is chosen). Order: no pairs is a SKIP;
# a proven defect is a FAIL even when a PDF arm could not run; only a defect-free tree with
# an unmeasured PDF arm is BLIND; otherwise PASS. Prints `<exit> <TOKEN>`.
decide() { # <pairs> <defects> <unmeasured 0|1>
    if   [ "$1" -eq 0 ]; then echo "3 SKIP"
    elif [ "$2" -gt 0 ]; then echo "1 FAIL"
    elif [ "$3" -eq 1 ]; then echo "2 BLIND"
    else echo "0 PASS"; fi
}

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
gate_repo="$(cd "$here/../.." && pwd)"
# The interpreter that decides the HTML verdict is a verdict-affecting ambient input (§11.4.201(6)-(8); round-6 review F1: an ambient
# shim named python3 turned a FAIL twin into a PASS). CMXDVV_HTML_PYTHON is therefore routed through the shared guard: honoured only
# under HELIX_TEST_MODE=1 with a path under the temp root, and then announced in the verdict line; otherwise ignored (stderr note).
_ge_lib="$here/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi
cm_gate_env_set html_override CMXDVV_HTML_PYTHON "" path
ov_note=""; [ -z "$html_override" ] || ov_note=" [TEST-MODE OVERRIDE: CMXDVV_HTML_PYTHON=$html_override honoured under HELIX_TEST_MODE=1; never a production verdict]"
# declared before first use (read-before-assign, census gate): both are assigned for real further down
html_state="absent"; needle_dir=""
root="$gate_repo"; root_given=0; min_bytes=1024; do_pdf=1; quiet=0

while [ $# -gt 0 ]; do
    case "$1" in
        --root)      [ $# -ge 2 ] || blind USAGE "--root needs a value; nothing was measured."; root="$2"; root_given=1; shift 2 ;;
        --min-bytes) [ $# -ge 2 ] || blind USAGE "--min-bytes needs a value; nothing was measured."; min_bytes="$2"; shift 2 ;;
        --decide)
            case "${2:-}${3:-}${4:-}" in ''|*[!0-9]*) blind USAGE "--decide takes three non-negative integers (pairs defects unmeasured); nothing was measured." ;; esac
            [ -n "${2:-}" ] && [ -n "${3:-}" ] && [ -n "${4:-}" ] || blind USAGE "--decide takes three integers; nothing was measured."
            decide "$2" "$3" "$4"; exit 0 ;;
        --no-pdf)    do_pdf=0; shift ;;
        --quiet)     quiet=1; shift ;;
        -h|--help)
            awk 'NR<=2 { next }
                 /^#/ { sub(/^# ?/, ""); print; seen=1; next }
                 /^$/ { if (seen) exit; next }
                 { exit }' "${BASH_SOURCE[0]}"
            exit 0 ;;
        *) blind USAGE "unknown argument '$1'; nothing was measured." ;;
    esac
done

case "$min_bytes" in ''|*[!0-9]*) blind USAGE "--min-bytes '$min_bytes' is not a non-negative integer; nothing was measured." ;; esac
[ -z "$root" ] || [ ! -d "$root" ] && blind USAGE "the tree to measure '$root' is not a directory; nothing was measured."
root="$(cd "$root" && pwd)" || blind USAGE "the tree to measure cannot be entered; nothing was measured."

if [ "$root_given" -eq 1 ]; then
    echo "$GATE: measuring root=$root (selected by --root)"
else
    echo "$GATE: measuring root=$root (default: the tree that owns this gate)"
fi
[ "$do_pdf" -eq 0 ] && echo "$GATE: PDF twins NOT in scope (--no-pdf): only the HTML arm is measured, and that gap is disclosed rather than hidden"

# ── the two extraction primitives; ONE implementation, used by the gate and the needle ──
# ONE normaliser, applied IDENTICALLY to the source H1 and to the extracted bytes. MEASURED
# 2026-12-08: without it this gate produced three false-positive classes of its own making —
#   `# Issues_Summary` stripped to 'IssuesSummary' (an H1 may legitimately carry `_`);
#   `&mdash;` folded to a space while the markdown carried a literal em dash;
#   `<code>continue</code>` tag-stripped to 'just:  continue' (double space).
# Every one of those reported a CORRECT twin as H1-ABSENT (§11.4.201(1) false-positive
# refusal). Folding BOTH sides to lower-case alphanumerics-and-spaces removes the entire
# class; identity is then decided by text_carries (the twin's OWN title equals the H1).
# Round 6 (G6S-R5-2): the normaliser works on BYTES (LC_ALL=C) and KEEPS every byte >= 0x80, so a title outside ASCII is compared,
# not reduced to nothing (a Cyrillic title was a false NO-H1 and a mixed title was compared on its ASCII words only). The UTF-8 sequences
# of punctuation and symbols (General Punctuation U+2000-U+207F, Latin-1 punctuation U+00A0-U+00BF, CJK punctuation U+3000-U+303F) are
# folded to a space like their ASCII and entity counterparts, so a literal em dash and `&mdash;` still compare equal. Letters of every
# script are kept; case is folded for ASCII only, identically on both sides. Line breaks are KEPT (each line is trimmed on its own), so a
# caller that needs one flat run folds them itself and a caller that compares whole lines can.
# norm_text — the folding half of `norm` (punctuation, case, whitespace; no tag strip, no entity fold). The TWIN side uses it alone: the twin
# identity comes from the HTML5 tree (scripts/gates/lib/html_first_h1.py), where entities are already decoded and tags are not text, so a
# literal `<` or `&name;` in a heading is TEXT and compared as text. The source side uses `norm` (its H1 is Markdown).
norm_text() {
    LC_ALL=C sed -e 's/[`*_]//g' \
        -e 's/\xe2[\x80\x81]./ /g' -e 's/\xc2[\xa0-\xbf]/ /g' -e 's/\xe3\x80./ /g' \
      | LC_ALL=C tr -c 'A-Za-z0-9\200-\377\n' ' ' | LC_ALL=C tr -s ' ' | LC_ALL=C sed -e 's/^ //' -e 's/ $//' | LC_ALL=C tr 'A-Z' 'a-z'
}
norm() {
    LC_ALL=C sed -e 's/<[^>]*>//g' -e 's/&[a-zA-Z#0-9]\+;/ /g' | norm_text
}
# h1_of <md> — the source's H1 text, normalised. Forms read: `# Title`, `#<TAB>Title`, up to three leading spaces, and a setext
# H1 (`Title` over `===`); a line inside YAML front matter (first line `---` to the next `---`/`...`) or inside a fenced code block
# (``` or ~~~) is never the H1 (G6S-R5-7). The first match wins.
h1_of() {
    LC_ALL=C awk '
        { sub(/\r$/, "") }
        NR==1 && /^---[ \t]*$/ { fm=1; next }
        fm { if ($0 ~ /^(---|\.\.\.)[ \t]*$/) fm=0; next }
        /^ {0,3}(```+|~~~+)/ { match($0, /(```+|~~~+)/); tok = substr($0, RSTART, RLENGTH); c = substr(tok, 1, 1)
            if (!fence) { fence = 1; fc = c; fl = length(tok) }
            else if (c == fc && length(tok) >= fl && substr($0, RSTART + RLENGTH) ~ /^[ \t]*$/) fence = 0
            prev = ""; next }
        fence { next }
        /^ {0,3}#[ \t]+/ { sub(/^ {0,3}#[ \t]+/, ""); print; found=1; exit }
        /^ {0,3}=+[ \t]*$/ { if (prev != "") { print prev; found=1; exit } }
        { prev = ($0 ~ /^[ \t]*$/) ? "" : $0 }' "$1" 2>/dev/null | norm
}
# pdf_blocks — one line per layout block of a `pdftotext -bbox-layout` document on stdin: the height of the block's first line in tenths of a
# point (a digits-only field, so `norm` keeps it), a space, then the words of the block joined by a space (the lines of a wrapped title
# are one block). XML entities are decoded so the text equals the plain-text extraction.
pdf_blocks() {
    LC_ALL=C awk '
        /<block[ >]/ { inb = 1; t = ""; h = -1; next }
        /<\/block>/ { if (inb) print int(h * 10 + 0.5), t; inb = 0; next }
        inb && h < 0 && /<line[ >]/ { y0 = $0; sub(/^.*yMin="/, "", y0); sub(/".*$/, "", y0); y1 = $0; sub(/^.*yMax="/, "", y1); sub(/".*$/, "", y1); h = y1 - y0 }
        inb && /<word[ >]/ { w = $0; sub(/^[^>]*>/, "", w); sub(/<\/word>.*$/, "", w)
            gsub(/&lt;/, "<", w); gsub(/&gt;/, ">", w); gsub(/&quot;/, "\"", w); gsub(/&apos;/, "\047", w); gsub(/&amp;/, "\\&", w)
            t = t (t == "" ? "" : " ") w }'
}
# text_carries <file> <normalised-h1> [html|pdf] — is the rendered twin made from that H1? Prints yes / no; exit 2 = HTML unreadable,
# 3 = PDF with no extractable text, 4 = the PDF extractor failed on this file (the caller has already proven it can see),
# 5 = no scratch file for the extractor output could be made. HTML: the normalised text of the FIRST non-title <h1> element EQUALS the H1. PDF: the
# largest type is measured over EVERY block of the first PDF_PAGES pages (see pdf_blocks), the title-metadata block included (G6V2-C-2); block 1 is skipped for
# matching when it is the largest type and either equals the file stem or another largest-type block exists (the pandoc title-metadata block, never identity);
# the identity is the FIRST remaining largest-type block and it must EQUAL the H1, normalised (a wrapped title is one block of several lines; a later H1,
# an H2 or a body block is never identity: G6V2-C-1, C-2).
# EVERY extraction writes to its OWN fresh file (mktemp) that is removed as soon as it was read (G6S-R4-3): a process an
# extractor left behind holds only ITS file (already removed), so it can never write into the next pair's output.
text_carries() {
    local f="$1" want="$2" kind="$3" txt xrc xf stem
    case "$kind" in
        pdf) xf="$(mktemp -- "$needle_dir/extract.XXXXXX" 2>/dev/null)" || { echo 1; return 5; }
             pdf_run -q -bbox-layout -l "$PDF_PAGES" "$f" - >"$xf" 2>/dev/null; xrc=$?
             txt=""; [ "$xrc" -ne 0 ] || txt="$(pdf_blocks <"$xf" 2>/dev/null)"
             rm -f -- "$xf"
             [ "$xrc" -eq 0 ] || { echo "$xrc"; return 4; }
             [ -n "$(printf '%s' "$txt" | tr -d '[:space:]')" ] || return 3
             [ -n "$want" ] || { echo no; return 0; }
             stem="$(basename -- "${f%.pdf}" | norm)"
             printf '%s\n' "$txt" | norm | LC_ALL=C awk -v want="$want" -v stem="$stem" '
                 { h = $1; sub(/^[^ ]* ?/, ""); n++; H[n] = h + 0; T[n] = $0; if (h + 0 > top) top = h + 0 }
                 END { nt = 0; for (i = 1; i <= n; i++) if (H[i] == top) nt++
                       first = 1; if (n > 0 && H[1] == top && (T[1] == stem || nt > 1)) first = 2
                       for (i = first; i <= n; i++) if (H[i] == top) { print (T[i] == want ? "yes" : "no"); exit }
                       print "no" }' ;;
        *)   [ -f "$f" ] && [ -r "$f" ] || return 2
             [ "$html_state" = ok ] || return 6
             [ -n "$want" ] || { echo no; return 0; }
             txt="$(html_run "$f")"; xrc=$?
             case "$xrc" in
                 0) : ;;
                 3) echo none; return 0 ;;
                 *) return 6 ;;
             esac
             case "$txt" in *$'\n'*) return 6 ;; esac
             printf '%s\n' "$txt" | norm_text | grep -Fx -- "$want" >/dev/null && echo yes || echo no ;;
    esac
}

# ── the pair census (a .md with an .html sibling; JSON-free, deterministic) ──
# SCOPE FENCE (§11.4.28 / §11.4.35). Third-party submodule content, dependency trees
# and captured QA evidence are NOT this project's documents, so a twin there is not
# governed by §11.4.168 for this tree. MEASURED 2026-12-08 without the fence: 33
# "H1-ABSENT" defects, every one of them a vendored skill example under
# `submodules/open_design/` — a false-positive wall that would have buried the real
# signal and taught operators to bypass the gate (§11.4.201(1)). The fence is DATA
# and is printed, so an exclusion is never silent.
EXCLUDE_GLOBS='*/.git/*|*/docs/qa/*|*/submodules/*|*/node_modules/*|*/third_party/*|*/.codegraph/*|*/.fc_worktrees/*'
# ONE scratch directory, its name chosen BEFORE it is created and the trap set FIRST, so a TERM after the trap leaves nothing behind
# (G6S-R3-7). While the directory is being created TERM, INT and HUP only set a flag: the shell waits for the creating child to end,
# then leaves through the EXIT trap, which removes what the child made (G6S-R4-8: a TERM that ends the shell BEFORE its child's mkdir
# returns would run the cleanup on a directory that does not exist yet, and the child would then create it). The child itself ignores
# HUP, INT and TERM (G6S-R5-6): a signal sent to the whole process group (Ctrl-C) must not end it after its mkdir has run, or the
# directory would be left unrecorded; the parent's flag decides what happens next. The pair list lives
# inside the directory, so one removal covers both. The name carries the pid and two random numbers: two runs sharing one TMPDIR do
# not collide (G6S-R4-9; the collision of two simultaneous runs is made improbable by RANDOM, not impossible, and is not asserted).
needle_dir=""; term_seen=""
cleanup() { [ -n "${needle_dir:-}" ] && [ -d "$needle_dir" ] && rm -rf -- "${needle_dir:?}"; return 0; }
trap cleanup EXIT
trap 'term_seen=129' HUP; trap 'term_seen=130' INT; trap 'term_seen=143' TERM
needle_dir="${TMPDIR:-/tmp}/cmxdvv_needle.$$.${RANDOM}${RANDOM}"
if [ -e "$needle_dir" ] || ! ( trap '' HUP INT TERM; umask 077; mkdir -- "$needle_dir" ) 2>/dev/null; then
    needle_dir=""   # an existing entry of that name is not ours, a failed mkdir made nothing: neither may be removed
    [ -z "$term_seen" ] || exit "$term_seen"
    blind USAGE "could not create the scratch directory; nothing was measured."
fi
trap - HUP INT TERM
[ -z "$term_seen" ] || exit "$term_seen"
# every scratch file is made 0600 whatever the caller umask is: created here under umask 077, later writes only truncate them
( umask 077; : > "$needle_dir/pairs.list"; : > "$needle_dir/probe.pdf"; : > "$needle_dir/probe.out"; : > "$needle_dir/needle.md"; : > "$needle_dir/needle.html" ) 2>/dev/null
pairs_file="$needle_dir/pairs.list"

# NUL-delimited, so a newline (or a space) in a directory name cannot split a path (G6S-R3-8); `find -H` descends a --root that is
# itself a symlink (G6S-R3-4) and descends NOTHING else that is a symlink: a symlinked directory inside the tree is not entered and a
# symlinked `.md` is not a document of this tree (`-type f`), a boundary stated in the header (G6S-R4-6). The whole list is read into
# an array BEFORE the walk and the walk's stdin is /dev/null, so nothing the walk runs can consume the list (G6S-R3-1).
find -H "$root" -name '*.md' -type f -print0 2>/dev/null | LC_ALL=C sort -z >"$pairs_file" \
    || blind UNVERIFIED "the document walk failed for root=$root; nothing was measured."
mapfile -d '' -t all_md <"$pairs_file" || blind UNVERIFIED "the pair list could not be read back for root=$root; nothing was measured."
# The fence is matched against each path RELATIVE TO the root (with a leading slash), never against the absolute path: a --root that
# itself lies below a fenced name (the project's own `.fc_worktrees/` vehicles, a vendored `submodules/` checkout) is measured, not
# silently emptied (G6S-R4-11). Only directories BELOW the root are fenced.
pairs_arr=()
for _p in "${all_md[@]}"; do
    case "/${_p#"$root"/}" in
        */.git/*|*/docs/qa/*|*/submodules/*|*/node_modules/*|*/third_party/*|*/.codegraph/*|*/.fc_worktrees/*) ;;  # keep equal to EXCLUDE_GLOBS (pinned by the reviewer-mutants test)
        *) pairs_arr+=("$_p") ;;
    esac
done
total_md="${#pairs_arr[@]}"
echo "$GATE: exclusion fence — $EXCLUDE_GLOBS (third-party and captured-evidence trees are not this project's documents)"

pdf_timeout="${CMXDVV_PDFTOTEXT_TIMEOUT:-20}"
# a positive integer without a leading zero: 0 would switch the limit off (timeout 0 = no limit) and 007 is ambiguous
case "$pdf_timeout" in ''|*[!0-9]*|0*) blind USAGE "CMXDVV_PDFTOTEXT_TIMEOUT '$pdf_timeout' is not a positive integer without a leading zero (0 would switch the limit off); nothing was measured." ;; esac
# host-limit: constant the 2 is the stderr file descriptor of the redirection 2>/dev/null, not a duration
timeout_bin="$(command -v timeout 2>/dev/null || true)"
# pdf_run <args...> — pdftotext under a time limit. `timeout` makes its own process group and
# signals only that, so no group id of ours (or 0/1) is ever signalled (§11.4.263).
pdf_run() {
    if [ -n "$timeout_bin" ]; then "$timeout_bin" -k 2 "$pdf_timeout" pdftotext "$@" </dev/null; else pdftotext "$@" </dev/null; fi
}
rc_text() { case "$1" in 124|137) echo "timed out after ${pdf_timeout}s (status $1)" ;; *) echo "exited $1" ;; esac; }

# ── the PDF extractor state, decided ONCE with a control needle (§11.4.273) ──────────────
# absent  = `command -v pdftotext` fails; broken = present but it cannot extract a known
# PDF (a hand-written minimal PDF whose text is known); ok = the probe came back. Only an
# `ok` extractor may judge a file: after that, a failure on one file is that FILE's defect.
pdf_state="not-in-scope"; pdf_state_why=""
if [ "$do_pdf" -eq 1 ]; then
    if ! command -v pdftotext >/dev/null 2>&1; then
        pdf_state=absent; pdf_state_why="pdftotext (poppler) is absent (command -v failed)"
    else
        printf '%%PDF-1.4\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj\n2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj\n3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 300 100]/Contents 4 0 R/Resources<</Font<</F1 5 0 R>>>>>>endobj\n4 0 obj<</Length 52>>stream\nBT /F1 12 Tf 10 50 Td (Control Probe Phrase) Tj ET\nendstream endobj\n5 0 obj<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>endobj\ntrailer<</Root 1 0 R/Size 6>>\n%%%%EOF\n' > "$needle_dir/probe.pdf"
        pdf_run -q -bbox-layout -l "$PDF_PAGES" "$needle_dir/probe.pdf" - >"$needle_dir/probe.out" 2>/dev/null; probe_rc=$?
        probe_out="$(pdf_blocks <"$needle_dir/probe.out" 2>/dev/null)"
        if [ "$probe_rc" -eq 0 ] && printf '%s' "$probe_out" | norm | grep -F -- "control probe phrase" >/dev/null; then
            pdf_state=ok
        else
            pdf_state=broken; pdf_state_why="pdftotext is present but BROKEN: it $(rc_text "$probe_rc") on the control probe PDF and did not return its known text"
        fi
    fi
    case "$pdf_state" in
        ok)  echo "$GATE: PDF twins in scope (pdftotext present; control probe extracted its known text)" ;;
        *)   echo "$GATE: PDF twins in scope but the PDF arm CANNOT run — $pdf_state_why" ;;
    esac
    [ -n "$timeout_bin" ] || echo "$GATE: no timeout(1) binary — the PDF extractor runs without a time limit"
fi
# ── the HTML arm state, decided ONCE (§11.4.273): the twin's identity is read by scripts/gates/lib/html_first_h1.py (an HTML5 parser,
# tinyhtml5, run with `python3 -I`), so the arm needs a python3 that can import it. Interpreter discovery, in this order, first usable wins:
# CMXDVV_HTML_PYTHON (when set and unusable the arm is unmeasured: no fall-through), the interpreter named by the weasyprint shebang,
# `python3` on PATH. A candidate is usable only if it is an absolute path to an executable regular file whose name (after `readlink -f`, every link resolved)
# is python3 or python3.N, and `-I -c 'import tinyhtml5'` succeeds under it; any other shebang (`env`, `sh`) is ignored and nothing is
# ever run through `env`. The helper's own self-check (golden strings) runs once. Anything that cannot run makes the HTML arm UNMEASURED
# (decide(): BLIND, a proven defect elsewhere stays a FAIL), never a pass.
html_timeout="${CMXDVV_HTML_TIMEOUT:-60}"
case "$html_timeout" in ''|*[!0-9]*|0*) blind USAGE "CMXDVV_HTML_TIMEOUT '$html_timeout' is not a positive integer without a leading zero; nothing was measured." ;; esac
# 3 GiB of address space (a margin, not a measured need: MEASURED 2026-12-20 the helper self-check passes under 256 MiB and an 8 MiB twin parses
# under 1 GiB with the weasyprint interpreter; an interpreter that maps more libraries needs the room, and the cap still bounds a runaway helper)
html_vmem="${CMXDVV_HTML_VMEM_KB:-3145728}"
case "$html_vmem" in ''|*[!0-9]*|0*) blind USAGE "CMXDVV_HTML_VMEM_KB '$html_vmem' is not a positive integer without a leading zero; nothing was measured." ;; esac
html_helper="$here/lib/html_first_h1.py"
html_state="absent"; html_why=""; html_py=""; html_py_src=""
html_candidate_ok() { # <path> — usable interpreter?
    local c="$1" real b
    case "$c" in /*) ;; *) return 1 ;; esac
    [ -f "$c" ] && [ -x "$c" ] || return 1
    real="$(readlink -f -- "$c" 2>/dev/null)" || return 1
    b="${real##*/}"
    case "$b" in python3|python3.[0-9]|python3.[0-9][0-9]) ;; *) return 1 ;; esac
    "$c" -I -c 'import tinyhtml5' >/dev/null 2>&1 </dev/null
}
html_find_python() {
    local wp sb c
    if [ -n "$html_override" ]; then
        if html_candidate_ok "$html_override"; then html_py="$html_override"; html_py_src="CMXDVV_HTML_PYTHON"; return 0; fi
        html_why="CMXDVV_HTML_PYTHON='$html_override' is not a usable python3 (absolute path, python3[.N], able to import tinyhtml5)"; return 1
    fi
    wp="$(command -v weasyprint 2>/dev/null || true)"
    if [ -n "$wp" ] && [ -r "$wp" ]; then
        sb="$(head -n 1 -- "$wp" 2>/dev/null | LC_ALL=C tr -d '\r')"
        case "$sb" in '#!'*) c="${sb#\#!}"; c="${c%% *}"; c="${c%%	*}"
            if html_candidate_ok "$c"; then html_py="$c"; html_py_src="weasyprint shebang ($wp)"; return 0; fi ;; esac
    fi
    c="$(command -v python3 2>/dev/null || true)"
    if [ -n "$c" ] && html_candidate_ok "$c"; then html_py="$c"; html_py_src="python3 on PATH"; return 0; fi
    html_why="no python3 that can import tinyhtml5 was found (tried CMXDVV_HTML_PYTHON, the weasyprint shebang, python3 on PATH)"; return 1
}
# html_run <file> — the identity line of the first non-title h1 of <file>; exit 0 identity on stdout, 3 no such h1, anything else = not measured.
# Time-limited and memory-limited; stdin is /dev/null; the helper's stderr evidence line goes to the scratch directory.
html_run() {
    ( ulimit -v "$html_vmem" 2>/dev/null || exit 2
      exec "$timeout_bin" -k 2 "$html_timeout" "$html_py" -I "$html_helper" "$1" ) </dev/null 2>"$needle_dir/html.err"
}
html_selfcheck_line=""
if [ -z "$timeout_bin" ]; then
    html_state=blind; html_why="no timeout(1) binary, so the HTML helper cannot be run under a time limit"
elif [ ! -r "$html_helper" ]; then
    html_state=blind; html_why="the HTML helper $html_helper is not readable"
elif ! html_find_python; then
    html_state=blind
else
    html_selfcheck_line="$( ( ulimit -v "$html_vmem" 2>/dev/null || exit 2; exec "$timeout_bin" -k 2 "$html_timeout" "$html_py" -I "$html_helper" --selfcheck ) </dev/null 2>"$needle_dir/html.err")"; html_src=$?
    # exit status AND the helper's own `selfcheck ok` line (a shim that exits 0 and prints nothing is not a passing self-check)
    if [ "$html_src" -eq 0 ] && case "$html_selfcheck_line" in "selfcheck ok "*) true ;; *) false ;; esac; then
        html_state=ok
    else
        html_state=blind; html_why="the HTML helper self-check failed under $html_py (exit $html_src, stdout '${html_selfcheck_line:0:80}': $(head -c 300 "$needle_dir/html.err" 2>/dev/null | tr '\n' ' '))"
    fi
fi
if [ "$html_state" = ok ]; then
    html_ver="$( ( "$timeout_bin" -k 2 "$html_timeout" "$html_py" -I "$html_helper" --version ) </dev/null 2>/dev/null | head -n 1 | tr '\n' ' ')"
    echo "$GATE: HTML arm — interpreter $html_py (selected by: $html_py_src${html_override:+; TEST-MODE OVERRIDE CMXDVV_HTML_PYTHON honoured, never a production verdict}), $html_ver, helper self-check: $html_selfcheck_line"
else
    echo "$GATE: HTML arm CANNOT run — $html_why"
fi
n_pairs=0; n_fail=0; fail_lines=""; no_extract=0; no_extract_first=""; n_pdf_checked=0; n_seen=0; unm_scratch=""; unm_walk=""; unm_html=""; n_unm_html=0; unm_html_first=""; html_err_first=""
for md in "${pairs_arr[@]}"; do
    n_seen=$((n_seen + 1))
    html="${md%.md}.html"
    # a twin ENTRY that exists but is not a regular file (a dangling link, a directory, a device, /dev/stdin) is a twin whose content
    # cannot be read: the pair is discovered and the twin is a defect, never a silently undiscovered pair (G6S-R4-10)
    { [ -e "$html" ] || [ -L "$html" ]; } || continue
    n_pairs=$((n_pairs + 1))
    rel="${md#$root/}"
    h1="$(h1_of "$md")"
    sz="$(stat -L -c %s "$html" 2>/dev/null || echo 0)"
    src_unreadable=0; [ -r "$md" ] || src_unreadable=1
    # a path with a newline would print over two lines: it is shown with the two characters \n (G6S-R4-12)
    record_fail() { local p="${1//$'\n'/\\n}" m="${2//$'\n'/\\n}"; n_fail=$((n_fail + 1)); fail_lines="${fail_lines}FAIL: $p $m"$'\n'; [ "$quiet" -eq 1 ] || echo "   FAIL: $p $m"; }

    [ ! -f "$html" ] || [ "$sz" -ge "$min_bytes" ] || record_fail "$html" "DEGENERATE ($sz bytes < floor $min_bytes) — the twin is empty or an error page, so it carries nothing (§11.4.168)"
    if [ "$src_unreadable" -eq 1 ]; then
        record_fail "$md" "UNVERIFIED — the source could not be read, so its H1 and its twins are UNCONFIRMED (§11.4.168)"
        continue
    fi
    if [ -z "$h1" ]; then
        record_fail "$md" "NO-H1 — the source has no H1, so no twin can be validated against it"
        continue
    fi
    hc_out="$(text_carries "$html" "$h1" html)"; hrc=$?
    case "$hrc:$hc_out" in
        6:*) n_unm_html=$((n_unm_html + 1))
             [ -n "$unm_html" ] || { unm_html_first="$html"; html_err_first="$(head -c 300 "$needle_dir/html.err" 2>/dev/null | tr '\n' ' ')"; }
             unm_html="the HTML arm could not read $n_unm_html twin(s) (first: $unm_html_first; ${html_why:-the helper failed, timed out or answered with more than one line on this file}${html_err_first:+; helper said: $html_err_first}), so those twins could not be measured"; : ;;
        0:none) record_fail "$html" "H1-ABSENT — the twin has no heading-1 element of its own (a title-metadata <h1 class=title> is skipped), so it was not rendered from $rel (§11.4.168)" ;;
        0:yes) : ;;
        0:no)  record_fail "$html" "H1-ABSENT — the source H1 '$h1' does not appear in the rendered bytes, so this twin was not rendered from $rel (§11.4.168)" ;;
        *)   record_fail "$html" "UNVERIFIED — the HTML twin could not be read (unreadable, a dangling link, or not a regular file); its content is UNCONFIRMED" ;;
    esac
    # STALE is ADVISORY here, never a FAIL: mtime parity is §11.4.60's mandate and it is
    # already owned by cm_docs_composite_sync.sh + cm_universal_markdown_export_sync.sh.
    # Re-asserting it in a second gate would be the §11.4.227 duplicate-mechanism defect and
    # would make THIS gate red for a condition another gate owns (MEASURED 2026-12-08: a
    # concurrent writer touched 5 Markdown sources, so this gate reported 5 STALE FAILs for
    # a moment — noise that belongs to the composite gate, not here). It is still PRINTED so
    # the operator sees it, and the guide records that it is not this gate's verdict.
    if [ "$(stat -L -c %Y "$html" 2>/dev/null || echo 0)" -lt "$(stat -L -c %Y "$md" 2>/dev/null || echo 0)" ]; then
        echo "   ADVISORY: $html predates its source $rel — mtime parity is §11.4.60's, owned by CM-DOCS-COMPOSITE-SYNC, not a FAIL here"
    fi
    if [ "$do_pdf" -eq 1 ] && { [ -e "${md%.md}.pdf" ] || [ -L "${md%.md}.pdf" ]; }; then
        pdf="${md%.md}.pdf"
        psz="$(stat -L -c %s "$pdf" 2>/dev/null || echo 0)"
        if [ ! -f "$pdf" ]; then
            record_fail "$pdf" "UNVERIFIED — the PDF twin could not be read (a dangling link, or not a regular file); its content is UNCONFIRMED (§11.4.168)"
            continue
        fi
        [ "$psz" -ge "$min_bytes" ] || record_fail "$pdf" "DEGENERATE ($psz bytes < floor $min_bytes) (§11.4.168)"
        if [ "$pdf_state" != ok ]; then
            no_extract=1; [ -n "$no_extract_first" ] || no_extract_first="$pdf"
        else
            pc_out="$(text_carries "$pdf" "$h1" pdf)"; prc=$?
            case "$prc" in
                0) n_pdf_checked=$((n_pdf_checked + 1)); [ "$pc_out" = "yes" ] || record_fail "$pdf" "H1-ABSENT — the source H1 '$h1' is not in the PDF's extractable text, so it was not rendered from $rel (§11.4.168)" ;;
                3) record_fail "$pdf" "PDF-EMPTY — no extractable text, so the twin carries no document (§11.4.168)" ;;
                5) [ -n "$unm_scratch" ] || unm_scratch="no scratch file could be made for the extractor output, so the PDF twin $pdf (and every later one that fails the same way) could not be measured" ;;
                *) record_fail "$pdf" "PDF-UNREADABLE — pdftotext (proven able to extract by the control probe) $(rc_text "${pc_out:-?}") on this file, so it could not be read (corrupt, truncated, or an extractor fault; the cause is not determined here) (§11.4.168)" ;;
            esac
        fi
    fi
done </dev/null
# the walk must have visited EVERY listed file: a loop that ends early must never read as a pass (G6S-R3-1)
[ "$n_seen" -eq "$total_md" ] || unm_walk="the walk visited $n_seen of the $total_md listed Markdown file(s); the rest were never measured, so no verdict is given"

echo "$GATE: census — $n_pairs exported pair(s) discovered of $total_md Markdown file(s) under root=$root"

# ── THE VERDICT: one precedence function, decide() (see the header) ──────────
# EVERY arm that could not run (the PDF extractor, a scratch file for it, a walk that ended early) is one "unmeasured" input: a proven
# defect stays a FAIL whichever arm could not run (G6S-R5-1), and only a defect-free tree with an unmeasured arm is BLIND.
unmeasured=0; { [ "$no_extract" -eq 1 ] || [ -n "$unm_scratch" ] || [ -n "$unm_walk" ] || [ -n "$unm_html" ]; } && unmeasured=1
unm_text=""
[ "$no_extract" -eq 1 ] && unm_text="$pdf_state_why, so the PDF twin(s) (first: $no_extract_first) could not be text-extracted and the PDF arm could not run; install a working poppler-utils or pass --no-pdf to declare PDFs out of scope — this is NOT a finding about the tree"
[ -z "$unm_scratch" ] || unm_text="${unm_text:+$unm_text | }$unm_scratch"
[ -z "$unm_walk" ] || unm_text="${unm_text:+$unm_text | }$unm_walk"
[ -z "$unm_html" ] || unm_text="${unm_text:+$unm_text | }$unm_html"
read -r _ v_tok <<<"$(decide "$n_pairs" "$n_fail" "$unmeasured")"
case "$v_tok" in
SKIP)
    skipped "root=$root declares NO exported .html twin for any Markdown document (of $total_md walked), so §11.4.168 owes nothing there; reason code feature_disabled_by_config. A wrong --root and a tree with no export pipeline are indistinguishable, so this is NOT a PASS." ;;
FAIL)
    printf '%s' "$fail_lines" | head -20
    [ "$n_fail" -gt 20 ] && echo "   ... and $((n_fail - 20)) more"
    disclosure=""
    [ "$no_extract" -eq 1 ] && disclosure=" DISCLOSURE: the PDF arm was NOT measured ($pdf_state_why; first unmeasured PDF: $no_extract_first), so only the defects above are proven, not the PDFs' state."
    [ -z "$unm_scratch" ] || disclosure="$disclosure DISCLOSURE: $unm_scratch, so only the defects above are proven."
    [ -z "$unm_walk" ] || disclosure="$disclosure DISCLOSURE: $unm_walk, so only the defects above are proven."
    [ -z "$unm_html" ] || disclosure="$disclosure DISCLOSURE: $unm_html, so only the defects above are proven."
    failed "§$ANCHOR: $n_fail defect(s) across $n_pairs exported pair(s) under root=$root. Each twin MUST open and carry its own source's H1 (regenerate with the declared export pipeline; never hand-edit a twin).$disclosure" ;;
BLIND)
    blind UNVERIFIED "$unm_text" ;;
PASS) : ;;
*)
    blind BLIND "internal: decide() returned the unknown token '$v_tok'; refusing to read it as a pass (§11.4.201(4))." ;;
esac

# ── PASS path: prove the extraction primitives can SEE a planted miss ────────
printf '# Needle Document Title\n\nbody\n' > "$needle_dir/needle.md"
printf '<html><body><h1>A Different Title Entirely</h1><p>%s</p></body></html>\n' "$(head -c 2000 /dev/zero | tr '\0' 'x')" > "$needle_dir/needle.html"
needle_h1="$(h1_of "$needle_dir/needle.md")"
needle_seen="$(text_carries "$needle_dir/needle.html" "$needle_h1" html)"
if [ "$needle_h1" != "needle document title" ] || [ "$needle_seen" != "no" ]; then
    echo "   needle: extracted H1 '$needle_h1', detection result '$needle_seen'"
    blind BLIND "the control needle FAILED: the same extraction primitives could not report a planted source-H1 miss (they answered '$needle_seen', expected 'no'), so this clean result is a blind instrument talking, not a measurement (§11.4.273 / §11.4.201(6))."
fi

[ "$quiet" -eq 0 ] && echo "   needle: a planted source-H1 miss was detected — the extractor can see a violation"
if [ "$do_pdf" -eq 1 ]; then pdf_note="PDF-CHECKED=$n_pdf_checked (PDF twins opened and compared; 0 means the tree has none)"; else pdf_note="PDF-CHECKED=0 (PDF arm out of scope by --no-pdf)"; fi
passed "§$ANCHOR satisfied across root=$root — $n_pairs exported pair(s) opened; every HTML twin is non-degenerate and carries its source's H1; $pdf_note (mtime parity stays §11.4.60's, owned by the composite gate). Control needle: a planted H1 miss was reported, so this is a measurement and not a blind instrument."
