#!/usr/bin/env bash
# cm_exported_doc_visually_validated_reviewer_mutants_test.sh — replays the REVIEWER MUTANTS of the
# CM-EXPORTED-DOC-VISUALLY-VALIDATED gate (review protocol v2, round 0; G6S-R5-3) as files.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# The big mutation test (cm_exported_doc_visually_validated_mutation_test.sh) pins the gate by a verdict matrix and
# named cells. Review round 5 built 19 further mutants of the gate, each in a dimension that test did not span, and
# 17 of them survived it. They are adopted here as REPLAYABLE FILES: cm_exported_doc_visually_validated_mutants/
# holds, per mutant, NAME.old (the exact text of the gate) and NAME.new (its replacement) and index.tsv (name,
# probe, description). This test builds every mutant (the old text must occur exactly once in the gate, and the
# mutant must differ), runs the mutant's PROBE (a small real tree + a real invocation of the gate) against the
# intact gate and against the mutant, and requires (1) the intact gate to give the probe's documented outcome and
# (2) the mutant to give a DIFFERENT one. Seven further mutants (N1..N6, V1) pin the changes of this round: the twin is compared
# with its own title, non-ASCII titles, the scratch-file arm after a proven defect, the shift guard, the group signal.
# The class they close: every verdict branch of the gate has a probe, and every verdict-bearing exit path goes through decide().
# A probe that needs a tool or a privilege this host lacks (pdftotext, a non-root user, setsid) is an honest SKIP with the
# reason and is counted as a skip, never as a pass.
#
# ── Usage / Side-effects ─────────────────────────────────────────────────────
#   cm_exported_doc_visually_validated_reviewer_mutants_test.sh [--only NAME]
#   Reads the gate and the mutant files, writes only inside one mktemp -d work directory (removed on every exit path with
#   a guarded variable; HOME is never reassigned). Each gate run gets its own TMPDIR and a closed stdin.
# Exit codes: 0 every mutant killed (skips listed) · 1 a survivor or an intact-gate deviation.
# Classification: universal (§11.4.17). Guide: docs/scripts/cm_exported_doc_visually_validated_mutation_test.md.
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="${CMXDVV_GATE_UNDER_TEST:-$HERE/cm_exported_doc_visually_validated.sh}"
MDIR="$HERE/cm_exported_doc_visually_validated_mutants"
ONLY=""; [ "${1:-}" = "--only" ] && ONLY="${2:-}"
export LC_ALL=C
[ -f "$GATE" ] && [ -f "$MDIR/index.tsv" ] || { echo "reviewer-mutants test: gate or mutant index missing" >&2; exit 1; }
WORK="$(mktemp -d "${TMPDIR:-/tmp}/cmxdvv_rm.XXXXXX")" || exit 1
trap 'chmod -R u+rwx "${WORK:?}" 2>/dev/null; rm -rf -- "${WORK:?}"' EXIT
FX="$WORK/fx"; MUT="$WORK/mut"; mkdir -p "$FX" "$MUT"
PASSN=0; FAILN=0; SKIPN=0
ok()  { PASSN=$((PASSN + 1)); echo "  ✅ $1"; }
bad() { FAILN=$((FAILN + 1)); echo "  ❌ $1"; }
skp() { SKIPN=$((SKIPN + 1)); echo "  ⏭ SKIP: $1"; }
have_pdf=0; command -v pdftotext >/dev/null 2>&1 && have_pdf=1
is_root=0; [ "$(id -u)" -eq 0 ] && is_root=1

# ── fixture builders ─────────────────────────────────────────────────────────
write_html() { { printf '<html><body><h1>%s</h1><p>' "$2"; head -c "${4:-2000}" /dev/zero | tr '\0' "${3:-x}"; printf '</p></body></html>\n'; } > "$1"; }
mkpdf() { local f="$1" txt="$2" pad="${3:-1300}" content
    content="BT /F1 12 Tf 10 50 Td ($txt) Tj ET"
    { printf '%%PDF-1.4\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj\n2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj\n'
      printf '3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 300 100]/Contents 4 0 R/Resources<</Font<</F1 5 0 R>>>>>>endobj\n'
      printf '4 0 obj<</Length %s>>stream\n%s\nendstream endobj\n' "${#content}" "$content"
      printf '5 0 obj<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>endobj\n'
      printf '%%'; head -c "$pad" /dev/zero | tr '\0' 'x'; printf '\n'
      printf 'trailer<</Root 1 0 R/Size 6>>\n%%%%EOF\n'; } > "$f"; }
mkpair() { # <dir> <source H1> <twin H1> [pdf text]
    mkdir -p "$1"; printf '# %s\n\nbody\n' "$2" > "$1/doc.md"; write_html "$1/doc.html" "$2" x
    write_html "$1/doc.html" "$3" x; [ -z "${4:-}" ] || mkpdf "$1/doc.pdf" "$4"; }

# run <gate> <args...> -> sets RC, OUT (the whole output), TOK (verdict token), LEFT (entries left in the run's TMPDIR)
run() { local g="$1"; shift; local t="$WORK/t.$RANDOM$RANDOM"; mkdir -p "$t"; RC=0
    TMPDIR="$t" timeout "${RUN_TO:-60}" bash "$g" "$@" </dev/null >"$t.out" 2>&1 || RC=$?
    OUT="$(cat "$t.out")"; TOK="$(printf '%s\n' "$OUT" | grep -m1 -oE '^(PASS|FAIL|BLIND|SKIP) CM-' | cut -d' ' -f1)"
    LEFT="$(ls -A "$t" 2>/dev/null | tr '\n' ' ')"; rm -rf -- "${t:?}" "${t:?}.out"; }
res() { printf 'rc=%s tok=%s%s' "$RC" "${TOK:-none}" "${1:-}"; }

# ── probes: each runs the gate $1 on a fixture and prints one outcome line; EXPECT_<probe> is the intact outcome ───
mk_once() { [ -d "$FX/$1" ] && return 0; mkdir -p "$FX/$1"; "mkfx_$1"; }
mkfx_entity()   { mkdir -p "$FX/entity/a"; printf '# Alpha — Beta\n\nbody\n' > "$FX/entity/a/doc.md"; write_html "$FX/entity/a/doc.html" 'Alpha &mdash; Beta'; }
mkfx_code()     { mkdir -p "$FX/code/a"; printf '# just: `continue`\n\nbody\n' > "$FX/code/a/doc.md"; write_html "$FX/code/a/doc.html" 'just: <code>continue</code>'; }
mkfx_digit()    { mkpair "$FX/digit/a" "Release 2 Notes" "Release 3 Notes"; }
mkfx_htmlfloor(){ mkdir -p "$FX/htmlfloor/a"; printf '# Alpha Report\n\nbody\n' > "$FX/htmlfloor/a/doc.md"; local f="$FX/htmlfloor/a/doc.html" n
    write_html "$f" 'Alpha Report' x 0; n=$(stat -c %s "$f"); write_html "$f" 'Alpha Report' x $((1024 - n)); }
mkfx_pdffloor() { mkpair "$FX/pdffloor/a" "Alpha Report" "Alpha Report"; local f="$FX/pdffloor/a/doc.pdf" n
    mkpdf "$f" "Alpha Report" 0; n=$(stat -c %s "$f"); mkpdf "$f" "Alpha Report" $((1024 - n)); n=$(stat -c %s "$f"); [ "$n" -eq 1024 ] || echo "$n" > "$FX/pdffloor/a/NOT1024"; }
mkfx_walkfail() { mkpair "$FX/walkfail/ok" "Alpha Report" "Alpha Report"; mkpair "$FX/walkfail/locked/x" "Alpha Report" "Wrong Heading"; chmod 000 "$FX/walkfail/locked"; }
mkfx_qareports(){ mkpair "$FX/qareports/ok" "Alpha Report" "Alpha Report"; mkpair "$FX/qareports/docs/qa_reports" "Alpha Report" "Wrong Heading"; }
mkfx_github()   { mkpair "$FX/github/ok" "Alpha Report" "Alpha Report"; mkpair "$FX/github/.github/t" "Alpha Report" "Wrong Heading"; }
mkfx_h2first()  { mkdir -p "$FX/h2first/a"; printf '## Intro Section\n\n# Alpha Report\n\nbody\n' > "$FX/h2first/a/doc.md"; write_html "$FX/h2first/a/doc.html" 'Alpha Report'; }
mkfx_scratchdefect() { mkpair "$FX/scratchdefect/a" "Alpha Report" "Wrong Heading"; mkpair "$FX/scratchdefect/b" "Beta Note" "Beta Note" "Beta Note"
    mkdir -p "$FX/scratchdefect/shim"; printf '#!/bin/sh\ncase "$*" in *extract.*) exit 1 ;; esac\nexec "%s" "$@"\n' "$(command -v mktemp)" > "$FX/scratchdefect/shim/mktemp"; chmod +x "$FX/scratchdefect/shim/mktemp"; }
mkfx_more20()   { local i; for i in $(seq 1 20); do mkpair "$FX/more20/d$(printf %02d "$i")" "Alpha Report" "Wrong Heading"; done; }
mkfx_pdfchecked(){ mkpair "$FX/pdfchecked/a" "Alpha Report" "Alpha Report" "Alpha Report"; }
mkfx_pdftrust() { mkpair "$FX/pdftrust/a" "Alpha Report" "Alpha Report" "Something Else Entirely"; }
mkfx_otherdoc() { mkpair "$FX/otherdoc/a" "Notes" "Footnotes and Errata"; }
mkfx_nonascii() { mkdir -p "$FX/nonascii/a" "$FX/nonascii/b"; printf '# Заголовок\n\nbody\n' > "$FX/nonascii/a/doc.md"; write_html "$FX/nonascii/a/doc.html" 'Заголовок'
    printf '# Заголовок Notes\n\nbody\n' > "$FX/nonascii/b/doc.md"; write_html "$FX/nonascii/b/doc.html" 'Другое Notes'; }
mkfx_pdfsub()   { mkpair "$FX/pdfsub/a" "Notes" "Notes" "Footnotes and Errata"; }
mkfx_emptyfloor(){ mkpair "$FX/emptyfloor/a" "Alpha Report" "Alpha Report"; }
mkfx_one()      { mkpair "$FX/one/a" "Alpha Report" "Alpha Report"; }
mkfx_otherdir() { mkpair "$FX/otherdir/a" "Alpha Report" "Alpha Report"; }
# round-6 fix round 1 (G6V2-R1-1..5): one fixture per H1 form, the SIGPIPE size class, the positional PDF identity
mkdoc() { mkdir -p "$FX/$1/a"; printf -- "$2" > "$FX/$1/a/doc.md"; write_html "$FX/$1/a/doc.html" "${3:-Alpha Report}"; }
mkfx_f_setext() { mkdoc f_setext 'Alpha Report\n============\n\nbody\n'; }
mkfx_f_fm()     { mkdoc f_fm '---\n# yaml comment\ntitle: x\n---\n# Alpha Report\n\nbody\n'; }
mkfx_f_fmdots() { mkdoc f_fmdots '---\n# yaml comment\n...\n# Alpha Report\n\nbody\n'; }
mkfx_f_fence()  { mkdoc f_fence '```\n# Code Line\n```\n# Alpha Report\n\nbody\n'; }
mkfx_f_fencemix(){ mkdoc f_fencemix '```\n~~~\n# Code Line\n```\n# Alpha Report\n\nbody\n'; }
mkfx_f_tab()    { mkdoc f_tab '#\tAlpha Report\n\nbody\n'; }
mkfx_f_indent() { mkdoc f_indent '    # Code Line\n\n# Alpha Report\n\nbody\n'; }
mkfx_f_h1case() { mkdir -p "$FX/f_h1case/a"; printf '# Alpha Report\n\nbody\n' > "$FX/f_h1case/a/doc.md"; { printf '<html><body><H1 ID=x>Alpha Report</H1><p>'; head -c 2000 /dev/zero | tr '\0' x; printf '</p></body></html>\n'; } > "$FX/f_h1case/a/doc.html"; }
mkfx_f_nument() { mkdoc f_nument '# Alpha \xe2\x80\x94 Beta\n\nbody\n' 'Alpha &#8212; Beta'; }
mkfx_f_second() { mkdir -p "$FX/f_second/a"; printf '# Alpha Report\n\n# Shared Heading\n' > "$FX/f_second/a/doc.md"; { printf '<html><body><h1>Shared Heading</h1><h1>Other Document</h1><p>'; head -c 2000 /dev/zero | tr '\0' x; printf '</p></body></html>\n'; } > "$FX/f_second/a/doc.html"; }
mkfx_f_crlf()   { mkdoc f_crlf 'Alpha Report\r\n============\r\n\r\nbody\r\n'; mkdir -p "$FX/f_crlf/b"; printf -- '---\r\n# yaml comment\r\n---\r\n# Alpha Report\r\n\r\nbody\r\n' > "$FX/f_crlf/b/doc.md"; write_html "$FX/f_crlf/b/doc.html" 'Alpha Report'; }
mkfx_shift2()   { :; }
mkfx_sigpipe()  { mkdir -p "$FX/sigpipe/a"; printf '# Alpha Report\n\nbody\n' > "$FX/sigpipe/a/doc.md"
    { printf '<html><body><h1 id="alpha-report">Alpha Report</h1>\n'; local i; for i in $(seq 1 1200); do printf '<h1>Section %05d</h1>\n' "$i"; done; printf '</body></html>\n'; } > "$FX/sigpipe/a/doc.html"; }
# documents rendered by the repository exporter's own commands (pandoc -> sanitizer -> weasyprint; scripts/testing/export_docs_formats.sh), so the
# PDF block structure under test is the one the real exporter makes (G6V2-B-1..B-3)
have_exp=0; SANITIZER="$HERE/../testing/escape_unknown_html_tags.py"
{ command -v pandoc && command -v weasyprint && command -v python3; } >/dev/null 2>&1 && [ -f "$SANITIZER" ] && have_exp=1
export_as() { # <source.md> <destination without extension>: the .html and .pdf twins, titled with the DESTINATION's file stem
    local src="$1" dest="$2" t="$WORK/exp.$RANDOM$RANDOM"; mkdir -p "$t"
    pandoc --standalone -f markdown-yaml_metadata_block -t html5 --metadata "title=$(basename "$dest")" -o "$t/raw.html" "$src" 2>/dev/null \
        && python3 "$SANITIZER" "$t/raw.html" >"$t/out.html" 2>/dev/null && weasyprint "$t/out.html" "$t/out.pdf" 2>/dev/null \
        && cp -- "$t/out.html" "$dest.html" && cp -- "$t/out.pdf" "$dest.pdf"
    local rc=$?; rm -rf -- "${t:?}"; return $rc; }
mkexp() { # <fixture> <stem> <markdown text>: Stem.md and its exported twins
    local d="$FX/$1"; mkdir -p "$d"; printf -- '%b' "$3" > "$d/$2.md"; export_as "$d/$2.md" "$d/$2"; }
# other_twin <fixture> <stem> <other markdown> <html|pdf>: replace one twin of the fixture by the twin of ANOTHER document with the same file name
other_twin() { local d="$FX/$1" o="$FX/$1/o"; mkdir -p "$o"; printf -- '%b' "$3" > "$o/$2.md"; export_as "$o/$2.md" "$o/$2"; cp -- "$o/$2.$4" "$d/$2.$4"; rm -rf -- "${o:?}"; }
mkfx_e_ok()    { mkexp e_ok Status '# Status\n\nbody\n'; }
mkfx_e_fm()    { mkexp e_fm doc '---\nlayout: page\ntitle: Alpha Report\nnav_order: 3\npermalink: /alpha/\n---\n# Alpha Report\n\nBody text here.\n'; }
mkfx_e_notice(){ mkexp e_notice doc '> Generated file. Do not edit by hand.\n> Regenerate it with the exporter script of the project.\n> Source of truth: the tracker database.\n\n# Alpha Report\n\nBody text here.\n'; }
mkfx_e_long()  { mkexp e_long doc '# A Very Long Document Title That Certainly Wraps Across Several Lines In The Rendered Portable Document Format Output\n\nbody\n'; }
mkfx_e_wrapsib(){ mkexp e_wrapsib Status '# CodeGraph — Status\n\nbody\n'; other_twin e_wrapsib Status '# CodeGraph — Status Summarisation\n\nbody\n' pdf; }
mkfx_e_samename_html(){ mkexp e_samename_html Status '# Status\n\nbody\n'; other_twin e_samename_html Status '# Feature B Status\n\nbody\n' html; }
mkfx_e_samename_pdf(){ mkexp e_samename_pdf Status '# Status\n\nbody\n'; other_twin e_samename_pdf Status '# Feature B Status\n\nbody\n' pdf; }
mkfx_e_bodyblock(){ mkexp e_bodyblock Fixed '# Fixed\n\nbody\n'; other_twin e_bodyblock Fixed '# Other Doc\n\nbody\n\nFixed\n' pdf; }
mkfx_e_bodyfirst(){ mkexp e_bodyfirst Fixed '# Fixed\n\nbody\n'; other_twin e_bodyfirst Fixed 'Fixed\n\n# Other Doc\n\nbody\n' pdf; }
mkfx_e_laterh1_pdf(){ mkexp e_laterh1_pdf Fixed '# Fixed\n\nbody\n'; other_twin e_laterh1_pdf Fixed '# Release Notes\n\nOne.\n\nTwo.\n\nThree.\n\nFour.\n\nFive.\n\nSix.\n\n# Fixed\n\nbody\n' pdf; }
mkfx_e_laterh1_html(){ mkexp e_laterh1_html Fixed '# Fixed\n\nbody\n'; other_twin e_laterh1_html Fixed '# Release Notes\n\nOne.\n\nTwo.\n\nThree.\n\nFour.\n\nFive.\n\nSix.\n\n# Fixed\n\nbody\n' html; }
mkfx_e_h2only(){ mkexp e_h2only Status '# Status\n\nbody\n'; other_twin e_h2only Status '## Status\n\nbody\n' pdf; }
mkfx_e_paronly(){ mkexp e_paronly Notes '# Plan\n\nbody\n'; other_twin e_paronly Notes 'Plan\n\nbody text here\n' pdf; }
filler() { local i; for i in $(seq 1 "$1"); do printf 'Filler paragraph number %s of the document.\\n\\n' "$i"; done; }
mkfx_e_lateh1(){ mkexp e_lateh1 Status '# Status\n\nbody\n'; other_twin e_lateh1 Status "## Status\\n\\n$(filler 170)# Status\\n" pdf; }
mkfx_e_page2(){ mkexp e_page2 doc "$(filler 30)# Alpha Report\\n\\nbody\\n"; }
mkfx_e_cjkstem(){ mkexp e_cjkstem 文档 '# Alpha Report\n\nbody\n'; }
mkfx_e_multistem(){ mkexp e_multistem 'Feature Status' '# Feature Status\n\nbody\n'; other_twin e_multistem 'Feature Status' '## Feature Status\n\nbody of the other document\n' pdf; }
mkfx_v_ok_comment_h1(){ mkexp v_ok_comment_h1 doc '<!-- <h1>Old Title</h1> -->\n\n# Alpha Report\n\nbody\n'; }
mkfx_v_comment_other(){ mkexp v_comment_other doc '# Alpha Report\n\nbody\n'; other_twin v_comment_other doc '<!-- <h1>Alpha Report</h1> -->\n\n# Beta Memo\n\nbody\n' html; }
mkfx_f_titleid(){ mkdir -p "$FX/f_titleid/a"; printf '# Alpha Report\n\nbody\n' > "$FX/f_titleid/a/doc.md"
    { printf '<html><body><!--'; head -c 2000 /dev/zero | tr '\0' x; printf -- '--><h1 class="title">doc</h1>\n<h1 id="title-case">Alpha Report</h1></body></html>\n'; } > "$FX/f_titleid/a/doc.html"; }
mkfx_f_unterm(){ mkdir -p "$FX/f_unterm/a"; printf '# Alpha Report\n\nbody\n' > "$FX/f_unterm/a/doc.md"
    { printf '<html><body><!--'; head -c 2000 /dev/zero | tr '\0' x; printf -- '--><h1 class="title">Alpha Report\n'; } > "$FX/f_unterm/a/doc.html"; }
mkfx_f_fenceind(){ mkdoc f_fenceind '  ```\n# Code Line\n  ```\n# Alpha Report\n\nbody\n'; }
mkfx_f_fmanywhere(){ mkdoc f_fmanywhere 'An introduction paragraph.\n\n---\n\n# Alpha Report\n\nbody\n'; }
for _p in f_fenceind f_fmanywhere f_titleid f_unterm f_setext f_fm f_fmdots f_fence f_fencemix f_tab f_indent f_h1case f_nument f_second f_crlf shift2 sigpipe entity code digit htmlfloor pdffloor walkfail qareports github h2first scratchdefect more20 pdfchecked pdftrust otherdoc nonascii pdfsub emptyfloor one otherdir; do mk_once "$_p"; done
unset _p
if [ "$have_exp" -eq 1 ]; then for _p in e_ok e_fm e_notice e_long e_wrapsib e_samename_html e_samename_pdf e_bodyblock e_bodyfirst e_laterh1_pdf e_laterh1_html e_h2only e_paronly e_lateh1 e_page2 e_cjkstem e_multistem v_ok_comment_h1 v_comment_other; do mk_once "$_p"; done; fi
unset _p

# a bash gate copy that sends TERM to itself just before the statement matching $2 (a deterministic signal injection)
inject_copy() { local g="$1" pat="$2" out="$3"
    { head -n 1 "$g"; printf '%s\n' "trap 'if [[ \$BASH_COMMAND == *\"${pat}\"* ]]; then trap - DEBUG; kill -TERM \$\$; fi; :' DEBUG"; tail -n +2 "$g"; } > "$out"; }

probe() { # <probe> <gate> -> prints the outcome line
    local p="$1" g="$2" extra=""
    case "$p" in
        entity|code|h2first|htmlfloor|otherdoc|digit) run "$g" --root "$FX/$p" --no-pdf --quiet; res ;;
        nonascii) run "$g" --root "$FX/nonascii/a" --no-pdf --quiet; local a; a="$(res)"; run "$g" --root "$FX/nonascii/b" --no-pdf --quiet; echo "ok-doc: $a | other-doc: $(res)"; return ;;
        pdffloor) if [ -e "$FX/pdffloor/a/NOT1024" ]; then echo "PDF fixture is not 1024 bytes"; return; fi; run "$g" --root "$FX/pdffloor" --quiet; res ;;
        pdfchecked) run "$g" --root "$FX/pdfchecked"; extra=" $(printf '%s\n' "$OUT" | grep -m1 -o 'PDF-CHECKED=[0-9]*')"; res "$extra" ;;
        pdftrust) run "$g" --root "$FX/pdftrust" --quiet; res ;;
        pdfsub) run "$g" --root "$FX/pdfsub" --quiet; res ;;
        walkfail) run "$g" --root "$FX/walkfail" --no-pdf --quiet; res ;;
        qareports) run "$g" --root "$FX/qareports" --no-pdf --quiet; res ;;
        github) run "$g" --root "$FX/github" --no-pdf --quiet; res ;;
        emptyfloor) run "$g" --root "$FX/emptyfloor" --no-pdf --min-bytes '' --quiet; res ;;
        more20) run "$g" --root "$FX/more20" --no-pdf --quiet; extra=" more-line=$(printf '%s\n' "$OUT" | grep -c '^   \.\.\. and ')"; res "$extra" ;;
        scratchdefect) PATH="$FX/scratchdefect/shim:$PATH" run "$g" --root "$FX/scratchdefect" --quiet; res ;;
        shift) RUN_TO=8 run "$g" --no-pdf --root; res ;;
        shift2) RUN_TO=8 run "$g" --no-pdf --min-bytes; res ;;
        f_setext|f_fenceind|f_fmanywhere|f_titleid|f_unterm|f_fm|f_fmdots|f_fence|f_fencemix|f_tab|f_indent|f_h1case|f_nument|f_second) run "$g" --root "$FX/$p" --no-pdf --quiet; res ;;
        f_crlf) run "$g" --root "$FX/f_crlf" --no-pdf --quiet; res ;;
        e_ok|e_fm|e_notice|e_long|e_wrapsib|e_samename_pdf|e_bodyblock|e_bodyfirst|e_laterh1_pdf|e_laterh1_html|e_h2only|e_paronly|e_lateh1|e_page2|e_cjkstem|e_multistem) run "$g" --root "$FX/$p" --quiet; res ;;
        e_samename_html|v_ok_comment_h1|v_comment_other) run "$g" --root "$FX/$p" --no-pdf --quiet; res ;;
        sigpipe) local i npass=0; for i in $(seq 1 20); do run "$g" --root "$FX/sigpipe" --no-pdf --quiet; [ "$TOK" = PASS ] && npass=$((npass + 1)); done; echo "pass-of-20=$npass" ;;
        termwalk) inject_copy "$g" "mapfile" "$WORK/inj_walk.sh"; run "$WORK/inj_walk.sh" --root "$FX/one" --quiet --no-pdf; res " left=[$LEFT]" ;;
        termtrap) inject_copy "$g" "trap cleanup EXIT" "$WORK/inj_trap.sh"; run "$WORK/inj_trap.sh" --root "$FX/one" --quiet --no-pdf; res " left=[$LEFT]" ;;
        termcreate) inject_copy "$g" "cmxdvv_needle" "$WORK/inj_create.sh"; run "$WORK/inj_create.sh" --root "$FX/one" --quiet --no-pdf; res " left=[$LEFT]" ;;
        otherdir)
            local d="$WORK/od.$RANDOM" t="$WORK/tod.$RANDOM"; mkdir -p "$d/shim" "$t"
            printf '#!/bin/sh\nfor a; do last="$a"; done\ncase "$last" in *cmxdvv_needle*) /bin/mkdir -p "$last"; : > "$last/other_party_file"; exit 1 ;; esac\nexec /bin/mkdir "$@"\n' > "$d/shim/mkdir"; chmod +x "$d/shim/mkdir"
            RC=0; PATH="$d/shim:$PATH" TMPDIR="$t" timeout 60 bash "$g" --root "$FX/otherdir" --quiet --no-pdf </dev/null >"$d/out" 2>&1 || RC=$?
            TOK="$(grep -m1 -oE '^(PASS|FAIL|BLIND|SKIP) CM-' "$d/out" | cut -d' ' -f1)"
            local kept; kept="$(find "$t" -name other_party_file 2>/dev/null | wc -l)"
            res " other-party-file-kept=$kept"; rm -rf -- "${d:?}" "${t:?}" ;;
        groupterm)
            local d="$WORK/gt.$RANDOM" t="$WORK/tgt.$RANDOM"; mkdir -p "$d/shim" "$t"
            printf '#!/bin/sh\nfor a; do last="$a"; done\n/bin/mkdir "$@"; rc=$?\ncase "$last" in *cmxdvv_needle*) kill -TERM 0 ;; esac\nexit $rc\n' > "$d/shim/mkdir"; chmod +x "$d/shim/mkdir"
            RC=0; PATH="$d/shim:$PATH" TMPDIR="$t" timeout 60 setsid -w bash "$g" --root "$FX/one" --quiet --no-pdf </dev/null >"$d/out" 2>&1 || RC=$?
            sleep 0.5; res " left=[$(ls -A "$t" | tr '\n' ' ')]"; rm -rf -- "${d:?}" "${t:?}" ;;
        *) echo "unknown probe $p" ;;
    esac
}
# the documented outcome of each probe on the INTACT gate
expect() { case "$1" in
    entity|code|h2first|htmlfloor|pdffloor|pdftrust_unused|f_setext|f_fm|f_fmdots|f_fence|f_fencemix|f_tab|f_indent|f_h1case|f_nument|f_crlf|f_fenceind|f_fmanywhere|f_titleid|e_page2|e_ok|e_fm|e_notice|e_long|e_cjkstem|v_ok_comment_h1) echo 'rc=0 tok=PASS' ;;
    f_second|f_unterm|e_wrapsib|e_samename_html|e_samename_pdf|e_bodyblock|e_bodyfirst|e_laterh1_pdf|e_laterh1_html|e_h2only|e_paronly|e_lateh1|e_multistem|v_comment_other) echo 'rc=1 tok=FAIL' ;;
    shift2) echo 'rc=2 tok=BLIND' ;;
    sigpipe) echo 'pass-of-20=20' ;;
    digit|otherdoc|qareports|github|pdfsub|pdftrust) echo 'rc=1 tok=FAIL' ;;
    nonascii) echo 'ok-doc: rc=0 tok=PASS | other-doc: rc=1 tok=FAIL' ;;
    pdfchecked) echo 'rc=0 tok=PASS PDF-CHECKED=1' ;;
    walkfail) echo 'rc=2 tok=BLIND' ;;
    emptyfloor) echo 'rc=2 tok=BLIND' ;;
    more20) echo 'rc=1 tok=FAIL more-line=0' ;;
    scratchdefect) echo 'rc=1 tok=FAIL' ;;
    shift) echo 'rc=2 tok=BLIND' ;;
    termwalk) echo 'rc=143 tok=none left=[]' ;;
    termcreate) echo 'rc=143 tok=none left=[]' ;;
    termtrap) echo 'rc=143 tok=none left=[]' ;;
    otherdir) echo 'rc=2 tok=BLIND other-party-file-kept=1' ;;
    groupterm) echo 'rc=143 tok=none left=[]' ;;
esac; }
needs() { # <probe> -> prints a reason when this host cannot run it
    case "$1" in
        e_samename_html|e_laterh1_html|v_ok_comment_h1|v_comment_other) [ "$have_exp" -eq 1 ] || echo "pandoc, weasyprint or python3 is absent" ;;
        pdffloor|pdfchecked|pdftrust|pdfsub|scratchdefect) [ "$have_pdf" -eq 1 ] || echo "pdftotext (poppler) is absent" ;;
        e_*) { [ "$have_pdf" -eq 1 ] && [ "$have_exp" -eq 1 ]; } || echo "pdftotext, pandoc, weasyprint or python3 is absent (the exporter probes need all four)" ;;
        walkfail) [ "$is_root" -eq 0 ] || echo "running as root: chmod 000 does not make a directory unreadable" ;;
        groupterm) command -v setsid >/dev/null 2>&1 || echo "setsid is absent" ;;
    esac; }

# ── 1. the intact gate gives the documented outcome on every probe ───────────────────────────────────────────────
echo "── intact gate: every probe has its documented outcome ──"
probes="$(grep -v '^#' "$MDIR/index.tsv" | cut -f2 | sort -u)"
# a fixture that is built but named in no index.tsv row never runs (G6V2-D-1): the class is closed here, not instance by instance
for _fn in $(declare -F | awk '{print $3}' | grep '^mkfx_'); do
    _fx="${_fn#mkfx_}"
    # `one` is the shared root of the signal probes (termwalk, termtrap, termcreate, groupterm), indexed through them, not a probe of its own
    [ "$_fx" = one ] && continue
    if printf '%s\n' "$probes" | grep -Fxq -- "$_fx"; then ok "fixture $_fx is named by an index.tsv row"; else bad "fixture $_fx is built (function $_fn) but no index.tsv row names it, so it never runs"; fi
done
unset _fn _fx
for p in $probes; do
    [ -z "$ONLY" ] || continue
    why="$(needs "$p")"; [ -z "$why" ] || { skp "probe $p on the intact gate: $why"; continue; }
    got="$(probe "$p" "$GATE")"; want="$(expect "$p")"
    if [ "$got" = "$want" ]; then ok "intact $p: $got"; else bad "intact $p: got [$got], documented [$want]"; fi
done

# ── 2. every mutant is built and killed ─────────────────────────────────────────────────────────────────────────
echo "── mutants: each differs from the gate and changes its probe's outcome ──"
while IFS=$'\t' read -r name p desc; do
    case "$name" in ''|'#'*) continue ;; esac
    [ -z "$ONLY" ] || [ "$ONLY" = "$name" ] || continue
    why="$(needs "$p")"; [ -z "$why" ] || { skp "$name ($p): $why"; continue; }
    if ! python3 - "$GATE" "$MDIR/$name.old" "$MDIR/$name.new" "$MUT/$name.sh" <<'PY'
import sys
g, o, n, out = sys.argv[1:5]
s = open(g, encoding="utf-8").read(); old = open(o, encoding="utf-8").read(); new = open(n, encoding="utf-8").read()
if s.count(old) != 1 or old == new: sys.exit(1)
open(out, "w", encoding="utf-8").write(s.replace(old, new))
PY
    then bad "$name: could not be built (the old text must occur exactly once in the gate and differ from the new)"; continue; fi
    chmod +x "$MUT/$name.sh"
    want="$(expect "$p")"; got="$(probe "$p" "$MUT/$name.sh")"
    if [ "$got" != "$want" ]; then ok "$name killed by probe $p ($desc): [$got] differs from [$want]"
    else bad "$name SURVIVED probe $p ($desc): [$got]"; fi
done < "$MDIR/index.tsv"

# ── 3b. the cross-pair matrix over the REAL documents (G6V2-R1-2): the correct HTML of document i with the PDF of document j ─────────
# i = j must PASS, every i != j must FAIL: no PDF may be accepted as the twin of another document. Real gate, real pdftotext, no copy of the logic.
if [ -z "$ONLY" ]; then
echo "── cross-pair matrix: real documents, real PDFs, the real gate ──"
REPO="$(cd "$HERE/../.." && pwd)"
if [ "$have_pdf" -eq 0 ]; then skp "cross-pair matrix: pdftotext (poppler) is absent"
else
    mapfile -t RP < <(cd "$REPO" && find . -name '*.md' -type f -not -path './.git/*' -not -path '*/submodules/*' -not -path '*/docs/qa/*' -not -path '*/node_modules/*' -not -path '*/third_party/*' -not -path '*/.codegraph/*' -not -path '*/.fc_worktrees/*' | while read -r f; do [ -f "${f%.md}.html" ] && [ -f "${f%.md}.pdf" ] && echo "${f%.md}"; done | LC_ALL=C sort)
    if [ "${#RP[@]}" -lt 5 ]; then skp "cross-pair matrix: only ${#RP[@]} real md+html+pdf documents in $REPO (need 5)"
    else
        n_self_bad=0; n_cross_bad=0; n_cross=0; x=0
        for a in "${RP[@]}"; do for b in "${RP[@]}"; do
            x=$((x + 1)); d="$WORK/cx/$x"; mkdir -p "$d"
            sa="$(basename -- "$a")"; cp -- "$REPO/$a.md" "$d/$sa.md"; cp -- "$REPO/$a.html" "$d/$sa.html"; cp -- "$REPO/$b.pdf" "$d/$sa.pdf"
            run "$GATE" --root "$d" --quiet
            if [ "$a" = "$b" ]; then [ "$TOK" = PASS ] || { n_self_bad=$((n_self_bad + 1)); echo "     self pair $a: $(res)"; }
            else n_cross=$((n_cross + 1)); [ "$TOK" = FAIL ] || { n_cross_bad=$((n_cross_bad + 1)); echo "     ACCEPTED: source+html of $a with the PDF of $b: $(res)"; }; fi
            rm -rf -- "${d:?}"
        done; done
        if [ "$n_self_bad" -eq 0 ] && [ "$n_cross_bad" -eq 0 ]; then ok "cross-pair matrix over ${#RP[@]} real documents: ${#RP[@]} self pairs PASS, $n_cross cross pairs all FAIL (0 accepted)"
        else bad "cross-pair matrix: $n_self_bad self pairs not PASS, $n_cross_bad of $n_cross cross pairs accepted"; fi
    fi
fi
fi

# ── 3. single source of the fence (G6S-R5-17): the printed list equals the applied case list ───────────────────
fence_printed="$(grep -m1 "^EXCLUDE_GLOBS=" "$GATE" | sed -e "s/^EXCLUDE_GLOBS='//" -e "s/'.*$//")"
fence_applied="$(grep -m1 '^        \*/\.git/\*|' "$GATE" | sed -e 's/^ *//' -e 's/) ;;.*$//')"
if [ -n "$fence_printed" ] && [ "$fence_printed" = "$fence_applied" ]; then ok "the printed fence list equals the applied one"; else bad "the printed fence list [$fence_printed] differs from the applied one [$fence_applied]"; fi

echo "reviewer-mutants test: $PASSN passed, $FAILN failed, $SKIPN skipped"
[ "$FAILN" -eq 0 ]
