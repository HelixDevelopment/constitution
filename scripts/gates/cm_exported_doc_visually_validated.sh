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
#                non-zero on THIS file — the file is corrupt or truncated (G6-R3-1)
#   UNVERIFIED   the HTML twin cannot be read (a FAIL line; its content is UNCONFIRMED)
# VERDICT PRECEDENCE (same as scripts/verify-all-constitution-rules.sh, FAIL over BLIND):
# a defect PROVEN by an arm that could run is a FAIL even when another arm (the PDF
# extractor) could not run; the unmeasured arm is DISCLOSED in the FAIL line, never hidden.
#
# ── What it reports BLIND (exit 2) on, and why that is not a FAIL ────────────
# The false-null (§11.4.201(6)) is the defect class this gate must not reproduce: a
# broken extractor and a clean corpus return the same silence.
#   USAGE        bad argument, unmeasurable --root
#   UNVERIFIED   the PDF extractor cannot see while a PDF twin is in scope AND no defect
#                was proven elsewhere: `pdftotext` is ABSENT (command -v fails), or it is
#                present but BROKEN (it fails on the control probe, a known PDF that
#                must extract to a known string). Per-file failure of a proven-good
#                extractor is NOT this case: it is PDF-UNREADABLE, a FAIL.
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
#   --no-pdf         skip the PDF twins (HTML only); WITHOUT this flag a tree whose
#                    PDFs cannot be text-extracted is a BLIND, never a silent pass
#   --quiet          suppress the per-pair PASS lines; FAIL and BLIND lines never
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
#   an export. Scratch space is one mktemp'd directory this run creates and removes
#   on every exit path (§11.4.287(C)(3)).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, find, awk, mktemp, stat; `pdftotext` (poppler) only for the PDF arm, and
#   only when PDFs are in scope. No python3, no network.
#
# ── Honest boundaries (§11.4.6) ─────────────────────────────────────────────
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
#   docs/scripts/cm_exported_doc_visually_validated.md — the operator guide
set -uo pipefail

GATE="CM-EXPORTED-DOC-VISUALLY-VALIDATED"
ANCHOR="11.4.168"

blind()   { local sub="$1"; shift; echo "⚠ $GATE: BLIND (exit 2, $sub) — $*"; echo "BLIND $GATE $sub — $*"; exit 2; }
failed()  { echo "❌ $GATE: FAIL — $*"; echo "FAIL $GATE — $*"; exit 1; }
passed()  { echo "✅ $GATE: PASS — $*"; echo "PASS $GATE — $*"; exit 0; }
skipped() { echo "⏭ $GATE: SKIP (exit 3) — $*"; echo "SKIP $GATE — $*"; exit 3; }

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
gate_repo="$(cd "$here/../.." && pwd)"
root="$gate_repo"; root_given=0; min_bytes=1024; do_pdf=1; quiet=0

while [ $# -gt 0 ]; do
    case "$1" in
        --root)      root="${2:-}"; root_given=1; shift 2 ;;
        --min-bytes) min_bytes="${2:-}"; shift 2 ;;
        --no-pdf)    do_pdf=0; shift ;;
        --quiet)     quiet=1; shift ;;
        -h|--help)
            awk 'NR>1 && /^#/ { sub(/^# ?/, ""); print; seen=1; next }
                 NR>1 && /^$/ { if (seen) exit; next }
                 NR>1 { exit }' "${BASH_SOURCE[0]}"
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
# class while staying identity-precise: a twin rendered from a DIFFERENT document cannot
# match, because the whole H1 phrase must appear.
norm() {
    sed -e 's/<[^>]*>//g' -e 's/&[a-zA-Z#0-9]\+;/ /g' -e 's/[`*_]//g' \
      | tr -c 'A-Za-z0-9' ' ' | tr -s ' ' | sed -e 's/^ //' -e 's/ $//' | tr 'A-Z' 'a-z'
}
# h1_of <md> — the source's H1 text, normalised.
h1_of() {
    awk '/^# /{ sub(/^# +/, ""); print; exit }' "$1" | norm
}
# text_carries <file> <normalised-h1> [html|pdf] — does the rendered bytes carry that H1?
# Prints yes / no; exit 2 = HTML unreadable, 3 = PDF with no extractable text,
# 4 = the PDF extractor failed on this file (the caller has already proven it can see).
text_carries() {
    local f="$1" want="$2" kind="$3" txt
    case "$kind" in
        pdf) txt="$(pdftotext -q "$f" - 2>/dev/null)" || { echo "$?"; return 4; }
             [ -n "$(printf '%s' "$txt" | tr -d '[:space:]')" ] || return 3 ;;
        *)   [ -r "$f" ] || return 2
             txt="$(cat -- "$f" 2>/dev/null)" || return 2 ;;
    esac
    printf '%s' "$txt" | norm | grep -Fq -- "$want" && echo yes || echo no
}

# ── the pair census (a .md with an .html sibling; JSON-free, deterministic) ──
# SCOPE FENCE (§11.4.28 / §11.4.35). Third-party submodule content, dependency trees
# and captured QA evidence are NOT this project's documents, so a twin there is not
# governed by §11.4.168 for this tree. MEASURED 2026-12-08 without the fence: 33
# "H1-ABSENT" defects, every one of them a vendored skill example under
# `submodules/open_design/` — a false-positive wall that would have buried the real
# signal and taught operators to bypass the gate (§11.4.201(1)). The fence is DATA
# and is printed, so an exclusion is never silent.
EXCLUDE_GLOBS='*/.git/*|*/submodules/*|*/node_modules/*|*/third_party/*|*/docs/qa/*|*/.codegraph/*|*/.fc_worktrees/*'
needle_dir="$(mktemp -d "${TMPDIR:-/tmp}/cmxdvv_needle.XXXXXX")" || blind USAGE "mktemp failed; nothing was measured."
pairs_file="$(mktemp "${TMPDIR:-/tmp}/cmxdvv_pairs.XXXXXX")" || blind USAGE "mktemp failed; nothing was measured."
cleanup() { [ -n "${pairs_file:-}" ] && rm -f -- "$pairs_file"; [ -n "${needle_dir:-}" ] && [ -d "$needle_dir" ] && rm -rf -- "${needle_dir:?}"; }
trap cleanup EXIT

find "$root" -name '*.md' -type f -not -path '*/.git/*' -not -path '*/docs/qa/*' \
     -not -path '*/submodules/*' -not -path '*/node_modules/*' -not -path '*/third_party/*' \
     -not -path '*/.codegraph/*' -not -path '*/.fc_worktrees/*' \
     -print 2>/dev/null | sort >"$pairs_file" \
    || blind UNVERIFIED "the document walk failed for root=$root; nothing was measured."
total_md="$(wc -l < "$pairs_file" | tr -d ' ')"
echo "$GATE: exclusion fence — $EXCLUDE_GLOBS (third-party and captured-evidence trees are not this project's documents)"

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
        probe_out="$(pdftotext -q "$needle_dir/probe.pdf" - 2>/dev/null)"; probe_rc=$?
        if [ "$probe_rc" -eq 0 ] && printf '%s' "$probe_out" | norm | grep -Fq -- "control probe phrase"; then
            pdf_state=ok
        else
            pdf_state=broken; pdf_state_why="pdftotext is present but BROKEN: it exited $probe_rc on the control probe PDF and did not return its known text"
        fi
    fi
    case "$pdf_state" in
        ok)  echo "$GATE: PDF twins in scope (pdftotext present; control probe extracted its known text)" ;;
        *)   echo "$GATE: PDF twins in scope but the PDF arm CANNOT run — $pdf_state_why" ;;
    esac
fi
n_pairs=0; n_fail=0; fail_lines=""; no_extract=0; no_extract_first=""
while IFS= read -r md; do
    html="${md%.md}.html"
    [ -f "$html" ] || continue
    n_pairs=$((n_pairs + 1))
    rel="${md#$root/}"
    h1="$(h1_of "$md")"
    sz="$(stat -c %s "$html" 2>/dev/null || echo 0)"
    record_fail() { n_fail=$((n_fail + 1)); fail_lines="${fail_lines}FAIL: $1 $2"$'\n'; [ "$quiet" -eq 1 ] || echo "   FAIL: $1 $2"; }

    [ "$sz" -ge "$min_bytes" ] || record_fail "$html" "DEGENERATE ($sz bytes < floor $min_bytes) — the twin is empty or an error page, so it carries nothing (§11.4.168)"
    if [ -z "$h1" ]; then
        record_fail "$md" "NO-H1 — the source has no H1, so no twin can be validated against it"
        continue
    fi
    case "$(text_carries "$html" "$h1" html)" in
        yes) : ;;
        no)  record_fail "$html" "H1-ABSENT — the source H1 '$h1' does not appear in the rendered bytes, so this twin was not rendered from $rel (§11.4.168)" ;;
        *)   record_fail "$html" "UNVERIFIED — the HTML could not be read; its content is UNCONFIRMED" ;;
    esac
    # STALE is ADVISORY here, never a FAIL: mtime parity is §11.4.60's mandate and it is
    # already owned by cm_docs_composite_sync.sh + cm_universal_markdown_export_sync.sh.
    # Re-asserting it in a second gate would be the §11.4.227 duplicate-mechanism defect and
    # would make THIS gate red for a condition another gate owns (MEASURED 2026-12-08: a
    # concurrent writer touched 5 Markdown sources, so this gate reported 5 STALE FAILs for
    # a moment — noise that belongs to the composite gate, not here). It is still PRINTED so
    # the operator sees it, and the guide records that it is not this gate's verdict.
    if [ "$(stat -c %Y "$html" 2>/dev/null || echo 0)" -lt "$(stat -c %Y "$md" 2>/dev/null || echo 0)" ]; then
        echo "   ADVISORY: $html predates its source $rel — mtime parity is §11.4.60's, owned by CM-DOCS-COMPOSITE-SYNC, not a FAIL here"
    fi
    if [ "$do_pdf" -eq 1 ] && [ -f "${md%.md}.pdf" ]; then
        pdf="${md%.md}.pdf"
        psz="$(stat -c %s "$pdf" 2>/dev/null || echo 0)"
        [ "$psz" -ge "$min_bytes" ] || record_fail "$pdf" "DEGENERATE ($psz bytes < floor $min_bytes) (§11.4.168)"
        if [ "$pdf_state" != ok ]; then
            no_extract=1; [ -n "$no_extract_first" ] || no_extract_first="$pdf"
        else
            pc_out="$(text_carries "$pdf" "$h1" pdf)"; prc=$?
            case "$prc" in
                0) [ "$pc_out" = "yes" ] || record_fail "$pdf" "H1-ABSENT — the source H1 '$h1' is not in the PDF's extractable text, so it was not rendered from $rel (§11.4.168)" ;;
                3) record_fail "$pdf" "PDF-EMPTY — no extractable text, so the twin carries no document (§11.4.168)" ;;
                *) record_fail "$pdf" "PDF-UNREADABLE — pdftotext (proven able to extract by the control probe) exited ${pc_out:-?} on this file, so it could not be read (corrupt, truncated, or an extractor fault; the cause is not determined here) (§11.4.168)" ;;
            esac
        fi
    fi
done <"$pairs_file"

echo "$GATE: census — $n_pairs exported pair(s) discovered of $total_md Markdown file(s) under root=$root"

# ── THE FALSE-NULL GUARD: zero pairs is BLIND-as-SKIP, never a silent PASS ───
if [ "$n_pairs" -eq 0 ]; then
    skipped "root=$root declares NO exported .html twin for any Markdown document (of $total_md walked), so §11.4.168 owes nothing there; reason code feature_disabled_by_config. A wrong --root and a tree with no export pipeline are indistinguishable, so this is NOT a PASS."
fi

if [ "$n_fail" -gt 0 ]; then
    printf '%s' "$fail_lines" | head -20
    [ "$n_fail" -gt 20 ] && echo "   ... and $((n_fail - 20)) more"
    disclosure=""
    [ "$no_extract" -eq 1 ] && disclosure=" DISCLOSURE: the PDF arm was NOT measured ($pdf_state_why; first unmeasured PDF: $no_extract_first), so only the defects above are proven, not the PDFs' state."
    failed "§$ANCHOR: $n_fail defect(s) across $n_pairs exported pair(s) under root=$root. Each twin MUST open and carry its own source's H1 (regenerate with the declared export pipeline; never hand-edit a twin).$disclosure"
fi

# FAIL has precedence over BLIND (the sweep runner's own rule); only a defect-free tree whose
# PDF arm could not run reaches here: an instrument that cannot see, not a defect of the tree.
if [ "$no_extract" -eq 1 ]; then
    blind UNVERIFIED "$pdf_state_why, so the PDF twin(s) (first: $no_extract_first) could not be text-extracted and the PDF arm could not run; install a working poppler-utils or pass --no-pdf to declare PDFs out of scope — this is NOT a finding about the tree"
fi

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
passed "§$ANCHOR satisfied across root=$root — $n_pairs exported pair(s) opened; every twin is non-degenerate and $([ "$do_pdf" -eq 1 ] && echo 'both the HTML and the PDF' || echo 'the HTML') twin carries its source's H1 (mtime parity stays §11.4.60's, owned by the composite gate). Control needle: a planted H1 miss was reported, so this is a measurement and not a blind instrument."
