#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
# test_pdf_no_file_links.sh -- CON-PENDING-PDF-FILE-LINKS: a generated PDF must carry no file:// link target.
# Purpose:  proves the rebaser, the reader, the gate and both PDF producers (export_docs_formats.sh and
#           render-governance-twins.sh) with real pandoc + weasyprint, no mocks.  Test-first record: the
#           render legs were observed RED (file:// present) before rebase_pdf_links.py was wired in.
# Legs:     1 rebaser unit cases | 1b credential remotes | 1c base validator matrix (F4) | 1d inherited
#           GIT_DIR leg (F2) | 2 reader control needles | 2b reader blind cases + hex/octal URIs (F3) |
#           3 raw render RED / rebased GREEN | 4 gate exit codes incl. missing defaults | 5 export_docs_formats.sh |
#           6 render-governance-twins.sh on a scratch fixture (F5) | 7 fail-closed post-render check of both producers
#           (a deliberately broken pass-through rebaser must make each producer refuse to install a PDF).
# Mutants:  tests/test_pdf_no_file_links_mutations.sh mutates the tools and re-runs this file; every mutant must FAIL it.
# Exit:     0 all pass | 1 a check failed.   Side effects: one temp dir, removed on exit (the committed PDFs are never touched).
# Env:      PDFLINKS_TEST_QUICK=1 runs only the legs that need neither pandoc nor weasyprint (used by leg 1d).
# Needs:    pandoc + weasyprint on PATH for legs 2-6 (absent => loud SKIP, not a pass).
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
R="$root/scripts/render"; G="$root/scripts/gates/cm_pdf_no_file_links.sh"
fails=0
pass() { echo "TEST PASS: $1"; }
bad() { echo "TEST FAIL: $1"; fails=$((fails + 1)); }
skip() { echo "TEST SKIP: $1"; }
tmp="$(mktemp -d "${TMPDIR:-/tmp}/pdflinks-test.XXXXXX")" || exit 1
trap 'rm -rf "${tmp:?}"' EXIT
B=https://github.com/Org/Repo/blob/main
fin() { echo "fails=$fails"; [ "$fails" -eq 0 ]; exit $?; }

# --- 1. rebaser unit cases -------------------------------------------------
cat >"$tmp/in.html" <<'H'
<a href="docs/x.md?v=2#s">a</a> <a class="q" href="../y.md">b</a> <a href="../../z.md">c</a> <a href="../../../esc.md">c2</a> <a href="https://e.org/p">d</a> <a href="#f">e</a> <a href="file:///tmp/q">f</a> <a href="/abs.md">g</a> <a href="./">h</a>
<a href='sq.md'>i</a> <a href=uq.md>j</a> <a
  href = "sp.md" >k</a> <a href="&#102;ile:///ent">l</a> <area href="file:///area"> <a data-href="file:///dh" href="ok.md">m</a>
H
out="$(python3 -I "$R/rebase_pdf_links.py" --dir docs/guides --base "$B" "$tmp/in.html")"
chk() { case "$out" in *"$2"*) pass "$1";; *) bad "$1 (want: $2)"; echo "    got: $out";; esac; }
chk "relative link + query + fragment resolved against --dir (query kept)" "href=\"$B/docs/guides/docs/x.md?v=2#s\""
chk "../ resolved inside the repository" "href=\"$B/docs/y.md\""
chk "../../z.md stays inside the repository root and maps to the root file" "href=\"$B/z.md\""
chk "https kept" 'href="https://e.org/p"'
chk "fragment-only kept" 'href="#f"'
chk "./ resolves to the directory" "href=\"$B/docs/guides\""
chk "single-quoted href is rewritten" "href=\"$B/docs/guides/sq.md\""
chk "unquoted href is rewritten" "href=\"$B/docs/guides/uq.md\""
chk "href split over lines with spaces around = is rewritten" "href=\"$B/docs/guides/sp.md\""
chk "data-href is resolved too" "href=\"$B/docs/guides/ok.md\""
case "$out" in *'../../../esc.md'*|*'/../'*|*file:*|*'/abs.md'*|*'data-href'*) bad "escaping / file: / entity-encoded file: / absolute / data-href survived: $out";; *) pass "escaping (../../../), file:, entity-encoded file:, <area>, data-href and absolute hrefs lose their href";; esac
out="$(python3 -I "$R/rebase_pdf_links.py" --dir . --root "$tmp" "$tmp/in.html" 2>"$tmp/warn.txt")"   # no git remote: no base
case "$out" in *'href="docs/'*) bad "no base: relative href kept";; *) pass "no derivable base: relative hrefs dropped, never emitted raw";; esac
grep -q 'WARNING no usable link base.*[1-9][0-9]* link' "$tmp/warn.txt" && pass "no base: a warning with the stripped-link count goes to stderr (F7)" || bad "no base: no warning ($(cat "$tmp/warn.txt"))"
export PDF_LINK_BASE=https://e.org/x/y
out="$(python3 -I "$R/rebase_pdf_links.py" --dir . --root "$tmp" "$tmp/in.html" 2>&1)"
chk "PDF_LINK_BASE is honoured when no --base is given" 'href="https://e.org/x/y/docs/x.md?v=2#s"'
unset PDF_LINK_BASE
python3 -I "$R/rebase_pdf_links.py" --dir . --base >/dev/null 2>&1; [ $? -eq 2 ] && pass "--base with no value is a usage error (2)" || bad "--base with no value"
python3 -I "$R/pdf_link_targets.py" --scheme >/dev/null 2>&1; [ $? -eq 2 ] && pass "reader: --scheme with no value is exit 2, no traceback" || bad "reader --scheme with no value"

# --- 1b. credential-bearing remotes never reach the link base ----------------
FAKE=FAKE-PLACEHOLDER-NOT-A-TOKEN
mkdir -p "$tmp/cr" && ( cd "$tmp/cr" && git init -q . && git remote add origin "https://$FAKE@github.com/Org/Repo.git" )
cred_run() { python3 -I "$1" --dir . --root "$tmp/cr" "$tmp/in.html" 2>&1; }
out="$(cred_run "$R/rebase_pdf_links.py")"
case "$out" in *"$FAKE"*) bad "credential from the remote leaked into the output";; *) pass "userinfo remote: the placeholder credential is absent from the output";; esac
case "$out" in *blob/main*) bad "userinfo remote still produced a base";; *) pass "userinfo remote yields no base (relative links dropped)";; esac
( cd "$tmp/cr" && git remote set-url origin "https://github.com/Org/Repo.git" )
case "$(cred_run "$R/rebase_pdf_links.py")" in *"$B/docs/x.md"*) pass "control: the same remote without userinfo still yields its base";; *) bad "control: plain https remote yields no base";; esac
( cd "$tmp/cr" && git remote set-url origin "git@github.com:Org/Repo.git" )
case "$(cred_run "$R/rebase_pdf_links.py")" in *"$B/docs/x.md"*) pass "control: a scp-style github remote yields its base";; *) bad "control: scp-style remote yields no base";; esac
( cd "$tmp/cr" && git remote add github "https://github.com/Gh/Primary.git" )
case "$(cred_run "$R/rebase_pdf_links.py")" in *"github.com/Gh/Primary/blob/main/docs/x.md"*) pass "the github remote takes precedence over origin";; *) bad "github/origin precedence";; esac
( cd "$tmp/cr" && git remote remove github )
# remotes that must yield NO base (each leaves the output free of blob/main and of the fake credential)
for rem in "ssh://user:$FAKE@h.example/o/r.git" "ssh://git@h.example:2222/r.git" "http://github.com/Org/Repo.git" \
           "https://github.com/Org/Repo\"x.git" "https://oauth2%3A$FAKE%40github.com/o/r" "file:///home/x/repo.git" "/local/path/repo"; do
    ( cd "$tmp/cr" && git remote set-url origin "$rem" )
    out="$(cred_run "$R/rebase_pdf_links.py")"
    case "$out" in *blob/main*|*"$FAKE"*|*"/2222/"*) bad "remote yields a base or leaks: $rem -> $out";; *) pass "remote rejected, no base: ${rem//$FAKE/FAKE}";; esac
done
( cd "$tmp/cr" && git remote set-url origin "https://h.example:8443/o/r.git" )
case "$(cred_run "$R/rebase_pdf_links.py")" in *"https://h.example:8443/o/r/blob/main/docs/x.md"*) pass "an https remote with a port keeps the port in the base";; *) bad "port dropped from the remote-derived base";; esac

# --- 1c. ONE base validator for --base, PDF_LINK_BASE and remotes (F4) --------
for b in "file:///home/x" "javascript:alert(1)//" 'https://a"><script>1</script>' "https://FAKEUSER:FAKEPASS@h.example/o/r" " " \
         "https://FAKEUSER@h.example/o/r" "rel/path" "https://oauth2%3AFAKE%40github.com/o/r" 'https://github.com/o/r"x.git' "ssh://user:FAKEPASS@h/o/r" \
         "http://h.example/o/r" "https://h.example/o/r?x=1" "https://h.example/o/../r" "https://h.example:99999/o/r" "https://h.example/o/r with space"; do
    python3 -I "$R/rebase_pdf_links.py" --dir . --base "$b" "$tmp/in.html" >"$tmp/o.txt" 2>"$tmp/e.txt"; rc=$?
    PDF_LINK_BASE="$b" python3 -I "$R/rebase_pdf_links.py" --dir . --root "$tmp" "$tmp/in.html" >"$tmp/o2.txt" 2>"$tmp/e2.txt"; rc2=$?
    if [ "$rc" -eq 2 ] && [ "$rc2" -eq 2 ] && [ ! -s "$tmp/o.txt" ] && grep -q 'invalid base' "$tmp/e.txt" && ! grep -q 'FAKEUSER\|FAKEPASS' "$tmp/e.txt"; then
        pass "invalid base rejected (exit 2, message, nothing written): ${b//FAKE/F}"
    else bad "invalid base accepted or mishandled: $b (rc=$rc rc_env=$rc2)"; fi
done
python3 -I "$R/rebase_pdf_links.py" --dir . --base "https://h.example:8443/o/r/" "$tmp/in.html" 2>&1 | grep -q 'href="https://h.example:8443/o/r/docs/x.md?v=2#s"' && pass "a normal https base with a port is accepted and keeps its port" || bad "normal base with port rejected or altered"
python3 -I "$R/rebase_pdf_links.py" --dir . --base "$B" "$tmp/in.html" 2>&1 | grep -q "href=\"$B/docs/x.md?v=2#s\"" && pass "golden-FALSE: the normal github blob base works" || bad "normal base rejected"

# --- 1d. inherited GIT_DIR must not redirect the tool or the test (F2) --------
mkdir -p "$tmp/sentinel" && ( cd "$tmp/sentinel" && git init -q . && git remote add origin "https://github.com/Sentinel/Other.git" )
cfg_before="$(sha256sum "$tmp/sentinel/.git/config" | cut -d' ' -f1)"
out="$(GIT_DIR="$tmp/sentinel/.git" GIT_WORK_TREE="$tmp/sentinel" python3 -I "$R/rebase_pdf_links.py" --dir . --root "$tmp/cr" "$tmp/in.html" 2>&1)"
case "$out" in *"h.example:8443/o/r/blob/main/docs/x.md"*) pass "GIT_DIR pointing elsewhere: the rebaser still reads the --root repository's remote";; *Sentinel*) bad "GIT_DIR redirected the rebaser to the sentinel repository";; *) bad "GIT_DIR leg: unexpected output: $out";; esac
if [ "${PDFLINKS_TEST_QUICK:-0}" != 1 ]; then
    GIT_DIR="$tmp/sentinel/.git" GIT_WORK_TREE="$tmp/sentinel" GIT_INDEX_FILE="$tmp/sentinel/.git/index" PDFLINKS_TEST_QUICK=1 bash "${BASH_SOURCE[0]}" >"$tmp/inner.log" 2>&1; irc=$?
    cfg_after="$(sha256sum "$tmp/sentinel/.git/config" | cut -d' ' -f1)"
    [ "$irc" -eq 0 ] && pass "the test itself run under a foreign GIT_DIR passes (inner quick run)" || { bad "test under foreign GIT_DIR failed (rc=$irc)"; tail -5 "$tmp/inner.log" | sed 's/^/    /'; }
    [ "$cfg_before" = "$cfg_after" ] && [ "$(git -C "$tmp/sentinel" config remote.origin.url)" = "https://github.com/Sentinel/Other.git" ] \
        && pass "the sentinel repository (remote.origin.url and config hash) is untouched" || bad "the sentinel repository was modified by a run under GIT_DIR"
fi
[ "${PDFLINKS_TEST_QUICK:-0}" = 1 ] && fin

# --- 2. reader control needles ----------------------------------------------
if ! command -v pandoc >/dev/null 2>&1 || ! command -v weasyprint >/dev/null 2>&1; then
    skip "pandoc/weasyprint absent from PATH: legs 2-6 NOT run (UNVERIFIED, not a pass)"; fin
fi
mkdir -p "$tmp/r/docs/guides"
cat >"$tmp/r/docs/CONT.md" <<'M'
# Doc

See [guide](guides/g.md#top), [home](../README.md) and [site](https://example.org/page).
M
( cd "$tmp/r" && git init -q . && git remote add origin git@github.com:Org/Repo.git )
pandoc "$tmp/r/docs/CONT.md" -f gfm -s -M title=Doc -o "$tmp/raw.html"
weasyprint "$tmp/raw.html" "$tmp/raw.pdf" 2>/dev/null
python3 -I "$R/pdf_link_targets.py" "$tmp/raw.pdf" >"$tmp/raw.t"
nf="$(grep -c $'\tfile:' "$tmp/raw.t")"; nh="$(grep -c $'\thttps://example.org/page' "$tmp/raw.t")"; nz="$(grep -c 'ZZNEEDLEZZ' "$tmp/raw.t")"
[ "$nh" -ge 1 ] && [ "$nz" -eq 0 ] && pass "reader control: a known https link is seen ($nh), a fabricated needle is not ($nz)" || bad "reader control needles (https=$nh needle=$nz)"
[ "$(grep -c '/URI (file:' "$tmp/raw.pdf")" -eq 0 ] && pass "a raw byte search of the PDF sees nothing (streams are compressed) -- the reader is required" || skip "raw search sees links in this PDF"

# --- 2b. reader blind cases and URI string forms (F3) --------------------------
printf '%%PDF-1.7\n' >"$tmp/hdr.pdf"
python3 -I "$R/pdf_link_targets.py" "$tmp/hdr.pdf" >/dev/null 2>&1; [ $? -eq 2 ] && pass "reader: a header-only PDF is exit 2 (never 'no targets')" || bad "reader on a header-only PDF"
sz="$(stat -c %s "$tmp/raw.pdf")"; head -c $((sz / 2)) "$tmp/raw.pdf" >"$tmp/trunc.pdf"
python3 -I "$R/pdf_link_targets.py" "$tmp/trunc.pdf" >/dev/null 2>&1; [ $? -eq 2 ] && pass "reader: a truncated PDF is exit 2" || bad "reader on a truncated PDF"
{ cat "$tmp/raw.pdf"; printf '%% /Encrypt 5 0 R\n%%%%EOF\n'; } >"$tmp/enc.pdf"
python3 -I "$R/pdf_link_targets.py" "$tmp/enc.pdf" >/dev/null 2>&1; [ $? -eq 2 ] && pass "reader: an encrypted PDF (/Encrypt) is exit 2" || bad "reader on an /Encrypt PDF"
python3 -I - "$tmp/hand.pdf" "$tmp/nopage.pdf" "$tmp/noeof.pdf" "$tmp/nosx.pdf" <<'PY'
import sys
body = (b"%PDF-1.4\n1 0 obj\n<</Type/Catalog/Pages 2 0 R>>\nendobj\n2 0 obj\n<</Type/Pages/Kids[3 0 R]/Count 1>>\nendobj\n"
        b"3 0 obj\n<</Type/Page/Parent 2 0 R/MediaBox[0 0 10 10]/Annots[4 0 R 5 0 R]>>\nendobj\n"
        b"4 0 obj\n<</Type/Annot/Subtype/Link/Rect[0 0 5 5]/A<</S/URI/URI <66696c653a2f2f2f782e6d64>>>>>\nendobj\n"
        b"5 0 obj\n<</Type/Annot/Subtype/Link/Rect[0 0 5 5]/A<</S/URI/URI (fil\\145:///octal.md)>>>>\nendobj\n")
tail = b"trailer\n<</Root 1 0 R>>\nstartxref\n0\n%%EOF\n"
open(sys.argv[1], "wb").write(body + tail)
open(sys.argv[2], "wb").write(b"%PDF-1.4\n1 0 obj\n<</Type/Catalog>>\nendobj\n" + tail)
open(sys.argv[3], "wb").write(body + b"trailer\n<</Root 1 0 R>>\nstartxref\n0\n")
open(sys.argv[4], "wb").write(body + b"trailer\n<</Root 1 0 R>>\n%%EOF\n")
PY
python3 -I "$R/pdf_link_targets.py" --scheme file "$tmp/hand.pdf" >"$tmp/hand.t" 2>&1
grep -q $'\tfile:///x.md$' "$tmp/hand.t" && pass "reader decodes a hex <...> URI string (file:///x.md)" || bad "hex URI not decoded: $(cat "$tmp/hand.t")"
grep -q $'\tfile:///octal.md$' "$tmp/hand.t" && pass "reader decodes an octal-escaped literal URI string" || bad "octal URI not decoded"
python3 -I "$R/pdf_link_targets.py" "$tmp/nopage.pdf" >/dev/null 2>&1; [ $? -eq 2 ] && pass "reader: a PDF with no page object is exit 2" || bad "reader on a page-less PDF"
python3 -I "$R/pdf_link_targets.py" "$tmp/noeof.pdf" >/dev/null 2>&1; [ $? -eq 2 ] && pass "reader: a page-bearing PDF with no %%EOF is exit 2" || bad "reader on a PDF without %%EOF"
python3 -I "$R/pdf_link_targets.py" "$tmp/nosx.pdf" >/dev/null 2>&1; [ $? -eq 2 ] && pass "reader: a page-bearing PDF with no startxref is exit 2" || bad "reader on a PDF without startxref"

# --- 3. RED then GREEN -------------------------------------------------------
[ "$nf" -ge 2 ] && pass "RED: a plain weasyprint render carries $nf file: targets" || bad "RED leg: expected file: targets in the raw render, got $nf"
python3 -I "$R/rebase_pdf_links.py" --dir docs --root "$tmp/r" "$tmp/raw.html" >"$tmp/fix.html"
weasyprint "$tmp/fix.html" "$tmp/fix.pdf" 2>/dev/null
python3 -I "$R/pdf_link_targets.py" "$tmp/fix.pdf" >"$tmp/fix.t"
grep -q $'\tfile:' "$tmp/fix.t" && bad "GREEN leg: file: target remains" || pass "GREEN: rebased render carries no file: target"
grep -q $'\t'"$B/docs/guides/g.md#top" "$tmp/fix.t" && pass "guide link maps to the repository URL (origin derived)" || bad "guide link target missing: $(cat "$tmp/fix.t")"
grep -q $'\t'"$B/README.md" "$tmp/fix.t" && pass "../README.md maps to the repository root file" || bad "../README.md target missing"
grep -q $'\thttps://example.org/page' "$tmp/fix.t" && pass "golden-FALSE: an external https link is kept" || bad "external https link lost"

# --- 4. gate exit codes -------------------------------------------------------
bash "$G" "$tmp/raw.pdf" >/dev/null 2>&1; rc=$?; [ "$rc" -eq 1 ] && pass "gate FAILs (1) on a PDF with file: targets" || bad "gate on raw PDF: rc=$rc (want 1)"
bash "$G" "$tmp/fix.pdf" >/dev/null 2>&1; rc=$?; [ "$rc" -eq 0 ] && pass "golden-FALSE: gate PASSes (0) on a valid PDF with https links" || bad "gate on clean PDF: rc=$rc (want 0)"
printf 'not a pdf' >"$tmp/np.pdf"; bash "$G" "$tmp/np.pdf" >/dev/null 2>&1; rc=$?; [ "$rc" -eq 2 ] && pass "gate is BLIND (2) on a non-PDF, never a pass" || bad "gate on non-PDF: rc=$rc (want 2)"
for f in hdr trunc enc nopage noeof nosx; do
    bash "$G" "$tmp/$f.pdf" >/dev/null 2>&1; rc=$?; [ "$rc" -eq 2 ] && pass "gate is BLIND (2) on the $f fixture (header-only/truncated/encrypted/page-less), never a pass" || bad "gate on $f fixture: rc=$rc (want 2)"
done
bash "$G" "$tmp/fix.pdf" "$tmp/raw.pdf" >/dev/null 2>&1; rc=$?; [ "$rc" -eq 1 ] && pass "gate FAIL dominates a clean PDF in the same run" || bad "mixed run: rc=$rc (want 1)"
# default set: a scratch copy of the gate with the seven PDFs beside it
mkdir -p "$tmp/gt/scripts/gates" "$tmp/gt/scripts/render"
cp "$G" "$tmp/gt/scripts/gates/"; cp "$R/pdf_link_targets.py" "$tmp/gt/scripts/render/"
bash "$tmp/gt/scripts/gates/cm_pdf_no_file_links.sh" >"$tmp/g0.txt" 2>&1; rc=$?; [ "$rc" -eq 2 ] && pass "gate: no default PDF at all is BLIND (2)" || bad "gate with no PDF: rc=$rc (want 2)"
cp "$tmp/fix.pdf" "$tmp/gt/README.pdf"
bash "$tmp/gt/scripts/gates/cm_pdf_no_file_links.sh" >"$tmp/g1.txt" 2>&1; rc=$?
[ "$rc" -eq 2 ] && grep -q 'missing' "$tmp/g1.txt" && pass "gate: 1 of 7 default PDFs present is BLIND (2) and names the missing ones" || bad "gate with 1 of 7 PDFs: rc=$rc (want 2)"
for d in Constitution CLAUDE AGENTS QWEN GEMINI CHANGELOG; do cp "$tmp/fix.pdf" "$tmp/gt/$d.pdf"; done
bash "$tmp/gt/scripts/gates/cm_pdf_no_file_links.sh" >/dev/null 2>&1; rc=$?; [ "$rc" -eq 0 ] && pass "gate: all 7 default PDFs present and clean PASSes (0)" || bad "gate with 7 clean PDFs: rc=$rc (want 0)"
cp "$tmp/raw.pdf" "$tmp/gt/QWEN.pdf"
bash "$tmp/gt/scripts/gates/cm_pdf_no_file_links.sh" >/dev/null 2>&1; rc=$?; [ "$rc" -eq 1 ] && pass "gate: one of the 7 carrying file: targets FAILs (1)" || bad "gate with one dirty default PDF: rc=$rc (want 1)"

# --- 5. the real producer: export_docs_formats.sh -------------------------------
mkdir -p "$tmp/e/docs/context"; printf 'enabled=1\n' >"$tmp/e/docs/context/doc_export.policy"
cp "$tmp/r/docs/CONT.md" "$tmp/e/docs/CONTINUATION.md"
( cd "$tmp/e" && git init -q . && git remote add origin git@github.com:Org/Repo.git )
if "$root/scripts/testing/export_docs_formats.sh" --root "$tmp/e" --quiet >"$tmp/e.log" 2>&1; then
    bash "$G" "$tmp/e/docs/CONTINUATION.pdf" >/dev/null 2>&1 && pass "export_docs_formats.sh PDF has no file: target" || bad "export_docs_formats.sh PDF still carries file: targets"
    python3 -I "$R/pdf_link_targets.py" "$tmp/e/docs/CONTINUATION.pdf" | grep -q $'\t'"$B/docs/guides/g.md#top" && pass "export_docs_formats.sh maps the link to the repository URL" || bad "exported link target not rebased"
    grep -q 'href="guides/g.md#top"' "$tmp/e/docs/CONTINUATION.html" && pass ".html sibling keeps its relative link" || bad ".html sibling link was rewritten"
else
    bad "export_docs_formats.sh failed on the fixture"; sed 's/^/    /' "$tmp/e.log" | head -5
fi

# --- 6. the second producer: render-governance-twins.sh on a scratch copy (F5) ----
tw="$tmp/tw"; mkdir -p "$tw/scripts/gates/lib" "$tw/config"
cp -r "$R" "$tw/scripts/render"; cp "$root/scripts/formats_export_lib.sh" "$tw/scripts/"; cp "$root/scripts/gates/lib/carrier_body.sh" "$tw/scripts/gates/lib/"
cp "$root/config/formats_export.conf" "$tw/config/"
cat >"$tw/Doc.md" <<'M'
# Doc

See [guide](docs/guides/g.md#top), [home](README.md) and [site](https://example.org/page).
M
( cd "$tw" && git init -q . && git remote add origin git@github.com:Org/Repo.git )
if DOCS=Doc DOCS_EXPORT=1 bash "$tw/scripts/render/render-governance-twins.sh" >"$tmp/tw.log" 2>&1 </dev/null; then
    python3 -I "$R/pdf_link_targets.py" "$tw/Doc.pdf" >"$tmp/tw.t" 2>&1
    nfile="$(grep -c $'\tfile:' "$tmp/tw.t")"; nhttps="$(grep -c $'\thttps://' "$tmp/tw.t")"
    [ "$nfile" -eq 0 ] && [ "$nhttps" -gt 0 ] && pass "render-governance-twins.sh PDF: $nfile file: targets, $nhttps https targets" || { bad "twins PDF: file=$nfile https=$nhttps"; head -5 "$tmp/tw.t" | sed 's/^/    /'; }
    grep -q $'\t'"$B/docs/guides/g.md#top" "$tmp/tw.t" && pass "twins: the guide link maps to the repository URL" || bad "twins: guide link not rebased"
    grep -q 'href="docs/guides/g.md#top"' "$tw/Doc.html" && pass "twins: the .html sibling keeps its relative link" || bad "twins: .html sibling rewritten"
    [ ! -e "$tw/Doc.pdf.partial" ] && pass "twins: no .partial file is left behind" || bad "twins: .partial left behind"
else
    bad "render-governance-twins.sh failed on the scratch fixture"; sed 's/^/    /' "$tmp/tw.log" | head -8
fi

# --- 7. fail closed: a producer whose rebaser is broken must refuse, not ship file: targets (F6) -----
fc="$tmp/fc"; mkdir -p "$fc/scripts/gates/lib" "$fc/scripts/testing" "$fc/scripts/lib" "$fc/config"
cp -r "$R" "$fc/scripts/render"; cp "$root/scripts/formats_export_lib.sh" "$fc/scripts/"; cp "$root/scripts/gates/lib/carrier_body.sh" "$fc/scripts/gates/lib/"
cp "$root/config/formats_export.conf" "$fc/config/"; cp "$root/scripts/lib/doc_class_set.sh" "$fc/scripts/lib/"; cp "$root/scripts/testing/export_docs_formats.sh" "$root/scripts/testing/escape_unknown_html_tags.py" "$fc/scripts/testing/"
printf '%s\n' 'import sys' 'sys.stdout.write(open(sys.argv[-1], encoding="utf-8").read())' >"$fc/scripts/render/rebase_pdf_links.py"   # pass-through: leaks file://
cp "$tw/Doc.md" "$fc/Doc.md"; ( cd "$fc" && git init -q . && git remote add origin git@github.com:Org/Repo.git )
DOCS=Doc DOCS_EXPORT=1 bash "$fc/scripts/render/render-governance-twins.sh" >"$tmp/fc1.log" 2>&1 </dev/null; rc=$?
if [ "$rc" -ne 0 ] && [ ! -e "$fc/Doc.pdf" ] && [ ! -e "$fc/Doc.pdf.partial" ] && grep -q "would carry file: link targets" "$tmp/fc1.log"; then pass "twins: a pass-through rebaser is refused (rc=$rc) and no PDF or .partial is installed"; else bad "twins shipped a PDF despite file: targets (rc=$rc)"; fi
mkdir -p "$fc/docs/context"; printf 'enabled=1\n' >"$fc/docs/context/doc_export.policy"; cp "$tmp/r/docs/CONT.md" "$fc/docs/CONTINUATION.md"
"$fc/scripts/testing/export_docs_formats.sh" --root "$fc" --quiet >"$tmp/fc2.log" 2>&1; rc=$?
if [ "$rc" -ne 0 ] && [ ! -e "$fc/docs/CONTINUATION.pdf" ] && grep -q "pdf link check FAILED" "$tmp/fc2.log"; then pass "export_docs_formats.sh: a pass-through rebaser is refused (rc=$rc) and no PDF is installed"; else bad "export_docs_formats.sh shipped a PDF despite file: targets (rc=$rc)"; fi
fin
