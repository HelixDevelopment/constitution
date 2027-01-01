#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
# test_pdf_no_file_links_mutations.sh -- paired mutants of the PDF file-link tools (CON-PENDING-PDF-FILE-LINKS).
# Purpose:  every mutant below breaks one property of scripts/render/{rebase_pdf_links,pdf_link_targets}.py,
#           scripts/gates/cm_pdf_no_file_links.sh, scripts/render/render-governance-twins.sh or
#           scripts/testing/export_docs_formats.sh in a SCRATCH copy and re-runs tests/test_pdf_no_file_links.sh
#           from that copy; the test MUST FAIL for each (a surviving mutant = a leg that guards nothing).
#           A control run of the unmutated copy must PASS first, so a broken scratch tree cannot fake a kill.
# Usage:    bash tests/test_pdf_no_file_links_mutations.sh      (about 65 runs of the test; heavy tier)
# Exit:     0 every mutant killed, control green | 1 a mutant survived, a mutation did not apply, or control failed.
# Side effects: one temp dir (removed on exit); the repository is never modified.  Needs pandoc + weasyprint on PATH
#           (absent => SKIP, exit 0, printed loudly: nothing was verified).
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if ! command -v pandoc >/dev/null 2>&1 || ! command -v weasyprint >/dev/null 2>&1; then
    echo "SKIP: pandoc/weasyprint absent from PATH -- mutants NOT run (UNVERIFIED, not a pass)"; exit 0
fi
work="$(mktemp -d "${TMPDIR:-/tmp}/pdflinks-mut.XXXXXX")" || exit 1
trap 'rm -rf "${work:?}"' EXIT
survived=0; killed=0; broken=0
files="scripts/render scripts/gates/cm_pdf_no_file_links.sh scripts/gates/lib/carrier_body.sh scripts/formats_export_lib.sh scripts/lib/doc_class_set.sh config/formats_export.conf scripts/testing/export_docs_formats.sh scripts/testing/escape_unknown_html_tags.py tests/test_pdf_no_file_links.sh"
fresh() { # <dir>: a scratch copy of the tool tree
    local d="$1" f; mkdir -p "$d"
    for f in $files; do mkdir -p "$d/$(dirname "$f")"; cp -r "$root/$f" "$d/$f"; done
    ( cd "$d" && git init -q . )
}
run_test() { ( cd "$1" && nice -n 15 bash tests/test_pdf_no_file_links.sh >"$1/run.log" 2>&1 ); }

fresh "$work/control"
if run_test "$work/control"; then echo "control: unmutated scratch copy PASSES"; else echo "FAIL: control run of the unmutated scratch copy failed"; tail -5 "$work/control/run.log"; exit 1; fi

mutate() { # <id> <file> <old> <new> <why> [<old2> <new2>]
    local id="$1" f="$2" old="$3" new="$4" why="$5" old2="${6:-}" new2="${7:-}" d="$work/$1"
    fresh "$d"
    if ! OLD="$old" NEW="$new" OLD2="$old2" NEW2="$new2" python3 -I - "$d/$f" <<'PY'
import os, sys
p = sys.argv[1]; s = open(p).read()
for o, n in ((os.environ["OLD"], os.environ["NEW"]), (os.environ["OLD2"], os.environ["NEW2"])):
    if not o:
        continue
    if s.count(o) != 1:
        sys.exit(3)
    s = s.replace(o, n)
open(p, "w").write(s)
PY
    then echo "BROKEN: $id did not apply exactly once in $f"; broken=$((broken + 1)); return; fi
    if run_test "$d"; then echo "SURVIVED: $id ($why)"; survived=$((survived + 1))
    else echo "killed:   $id ($why): $(grep -m1 'TEST FAIL' "$d/run.log" | cut -c1-110)"; killed=$((killed + 1)); fi
    rm -rf "${d:?}"
}
RB=scripts/render/rebase_pdf_links.py; RD=scripts/render/pdf_link_targets.py; GT=scripts/gates/cm_pdf_no_file_links.sh
TW=scripts/render/render-governance-twins.sh; EX=scripts/testing/export_docs_formats.sh
mutate M01 $RB 'for remote in ("github", "origin"):' 'for remote in ("origin", "github"):' "github/origin precedence swapped"
mutate M02 $RB '("?" + query if query else "")' '""' "query dropped"
mutate M03 $RB 'if joined == ".." or joined.startswith("../"):' 'if False:' "../ escape check removed"
mutate M04 $GT 'echo "BLIND: no PDF to inspect"; exit 2' 'exit 0' "gate exits 0 with no PDF"
mutate M05 $RB '_SSHURL = re.compile(r"^ssh://git@' '_SSHURL = re.compile(r"^ssh://[^/@]+@' "ssh userinfo regex widened"
mutate M06 $RB 'os.environ.get("PDF_LINK_BASE") or None' 'None' "PDF_LINK_BASE ignored"
mutate M07 $RD 'for m in _HEX.finditer(blob):' 'for m in []:' "hex URI strings not decoded"
mutate M08 $RB '    _ge_os.environ.pop(_ge_v, None)' '    pass' "git-env scrub removed from the rebaser"
mutate M09 $TW '"$ROOT/scripts/render/rebase_pdf_links.py" --dir . --root "$ROOT" "$d.html" >"$pdfsrc"' '"$ROOT/scripts/render/rebase_pdf_links.py" --dir . --root "$ROOT" /dev/null >/dev/null; cat "$d.html" >"$pdfsrc"' "twins renders the un-rebased HTML (fail-closed check still on)"
mutate M10 $EX 'python3 -I "${REBASER}" --dir "$mdrel" --root "$ROOT" "${tmpd}/out.html" >"${tmpd}/pdf_in.html"' 'cat "${tmpd}/out.html" >"${tmpd}/pdf_in.html"' "export producer renders the un-rebased HTML"
mutate M11 $RD 'if re.search(rb"/Encrypt\b", data):' 'if False:' "encrypted PDF no longer blind"
mutate M12 $RD 'if b"startxref" not in data[-2048:] or b"%%EOF" not in tail:' 'if False:' "truncated / header-only PDF no longer blind"
mutate M13 $RD 'if pages == 0:' 'if False:' "page-less PDF no longer blind"
mutate M14 $GT 'blind="${missing:-0}"' 'blind=0' "a missing default PDF no longer blinds the gate"
mutate M15 $RB 'or "@" in u.netloc or u.username is not None or u.password is not None:' ':' "validator accepts userinfo"
mutate M16 $RB 'if not url.startswith("https://"):
        return None
    try:' 'if not url.startswith("http"):
        return None
    try:' "validator accepts http://"
mutate M17 $RB 'if good is None:' 'if False:' "invalid --base no longer exit 2"
mutate M18 $RB 'if base is None:
        print(f"rebase_pdf_links: WARNING' 'if False:
        print(f"rebase_pdf_links: WARNING' "no-base warning removed"
mutate M19 $RB '_LINK_ATTRS = ("href", "data-href")' '_LINK_ATTRS = ("href",)' "data-href no longer rewritten"
mutate M20 $RB '_SSHURL = re.compile(r"^ssh://git@([A-Za-z0-9.-]+)/' '_SSHURL = re.compile(r"^ssh://git@([A-Za-z0-9.-]+)[:/]' "ssh:// port read as an org (2222)"
mutate M21 $EX '    if ! fl="$(python3 -I "${SCRIPT_DIR}/../render/pdf_link_targets.py" --scheme file "${tmpd}/out.pdf" 2>&1)" || [ -n "$fl" ]; then' '    if false; then' "export fail-closed post-render check removed"
mutate M22 $RD 'if len(argv) < 2:' 'if False:' "--scheme without value raises instead of exit 2"
# M23 (remote-side userinfo check alone) is an EQUIVALENT mutant: validate_base rejects the same input one layer later; M25 removes both layers.
mutate M25 $RB 'or "@" in u.netloc or u.username is not None or u.password is not None:' ':' "both userinfo layers removed (M15+M23 together: a credential remote must leak)" 'if "@" in netloc or not m:' 'if not m:'
mutate M26 $RD 'if b"startxref" not in data[-2048:] or b"%%EOF" not in tail:' 'if b"startxref" not in data[-2048:]:' "a PDF without %%EOF no longer blind"
mutate M24 $TW 'if fl="$(python3 -I "$ROOT/scripts/render/pdf_link_targets.py" --scheme file "$pdfout" 2>&1)" && [ -z "$fl" ]; then' 'if true; then' "twins fail-closed post-render check removed"
# --- round 3 (PR 196): reviewer mutants V04/V11/V13/V14/V17 and the fail-closed reader (R2-2, R2-3, R2-5, R2-6)
mutate M27 $RB 'return None if h.lower().startswith("file:") else href' 'return None if h.startswith("file:") else href' "uppercase FILE: href kept (V04)"
mutate M28 $RD '.lower().startswith(scheme + ":")' '.startswith(scheme + ":")' "scheme match case-sensitive (V11)"
mutate M29 $TW 'weasyprint -u "$ROOT/" "$pdfsrc" "$pdfout"' 'weasyprint "$pdfsrc" "$pdfout"' "twins resource base -u dropped (V13)"
mutate M30 $RB 'f'"'"'{k}="{html.escape(v, quote=True)}"'"'"'' 'f'"'"'{k}="{v}"'"'"'' "attribute values not escaped on output (V14)"
mutate M31 $RD '        pages += len(_PAGE.findall(blob))' '        pages += 1' "any decoded stream counts as a page (V17)"
mutate M32 $RB 'new = resolve(v or "", rel_dir, base)' 'new = resolve(html.unescape(v or ""), rel_dir, base)' "second html.unescape of href (R2-2)"
mutate M33 $RD 'if not d.eof or d.unused_data.strip(b"\r\n \t\x00"):' 'if False:' "a truncated Flate stream is accepted"
mutate M34 $RD '    raise Blind("unreadable: unsupported stream filter (" + "+".join(names) + "); only one FlateDecode is read")' '    return None' "unsupported stream filters are skipped"
mutate M35 $RD 'if len(_KEYWORD.findall(data)) != len(streams):' 'if False:' "stream keyword / stream match count not compared"
mutate M36 $RD 'if m:
        raise Blind("unreadable: action' 'if False:
        raise Blind("unreadable: action' "/Launch /GoToR /JS ... not refused"
mutate M37 $RD 'if _URI_REF.search(bare):' 'if False:' "indirect /URI n n R not refused"
mutate M38 $RD '    norm = _norm(blob)
    bare' '    norm = blob
    bare' "#xx name escapes not decoded"
mutate M39 $RD 'if len(list(_targets(norm))) != len(list(_targets(blob))):' 'if False:' "/URI hidden by a name escape not refused"
mutate M40 $RD 't.lstrip(_SCHEME_SKIP)' 't' "leading space before the scheme not skipped"
mutate M41 $TW 'echo "FATAL: rebase_pdf_links.py failed for $d; $d.pdf not installed" >&2' 'echo "[twins] weasyprint failed for $d (pdf skipped)" >&2' "a failing rebaser is reported as weasyprint (R2-6)"
mutate M42 $RD ' and re.search(rb"/Subtype\s*/Image\b", hdr):' ':' "an image filter is accepted on a non-image stream"
mutate M43 $RD 'bare = _STR.sub(b"", norm)' 'bare = norm' "action words inside a URL string are refused"
mutate M44 $RD '        d = zlib.decompressobj()
        try:
            out = d.decompress(m.group(1))
        except zlib.error as e:
            raise Blind(f"unreadable: a FlateDecode stream does not decode ({e})")' '        d = zlib.decompressobj()
        try:
            out = d.decompress(m.group(1))
        except zlib.error as e:
            return None' "an undecodable Flate stream is skipped (the round-2 defect)"
# --- round 4 (PR 196): R3-1 stream-stripped scan, plain bodies scanned, R3-3 legs, R3-5 whitespace in href
mutate M45 $RD 'if not data.startswith(b"%PDF-"):' 'if False:' "the %PDF- header check removed (R3-3)"
mutate M46 $RD '        if len(h) % 2:
            h += b"0"' '        if False:
            h += b"0"' "odd-length hex URI no longer padded (R3-3)"
mutate M47 $RD 'if not d.eof or d.unused_data.strip(b"\r\n \t\x00"):' 'if not d.eof:' "trailing bytes after a Flate stream accepted (R3-3)"
mutate M48 $RD '_check_blob(_STREAM.sub(b">> stream endstream", data))' '_check_blob(data)' "compressed stream bytes scanned for action words: false BLIND (R3-1)"
mutate M49 $RD '        return m.group(1), False' '        return None, False' "an unfiltered stream body is not scanned for actions (R3-1)"
mutate M50 $RB 'h = re.sub(r"[\t\r\n]", "", href).strip()' 'h = href.strip()' "tab/CR/LF inside an href not ignored: dead https link (R3-5)"
mutate M51 $RD 'if _BINARY.search(hdr_nc) and not objstm:' 'if False:' "decoded image/font payload scanned for action words: false BLIND (stress finding)"
mutate M52 $RD 'if _BINARY.search(hdr_nc) and not objstm:' 'if _BINARY.search(hdr_nc):' "an /ObjStm that also claims /Subtype /Image is skipped (hides actions)"
# --- round 5 (PR 196): R4-1 hostile stream forms, R4-3 reviewer mutants RV2/RV4/RV5/RV8/RV9/RV10 replayed
mutate M53 $RD '|OpenType)\b|/Length[123]\b|/Alternate\b")' '|OpenType|XML)\b|/Length[123]\b|/Alternate\b")' "skip list widened to /Subtype /XML (RV2)"
mutate M54 $RD '|OpenType)\b|/Length[123]\b|/Alternate\b")' '|OpenType)\b|/Length[123]\b")' "/Alternate payloads (ICC) no longer skipped: false BLIND (RV4)"
mutate M55 $RD '        if decoded:  # a plain body' '        if True:  # a plain body' "plain-body targets counted twice (RV5)"
mutate M56 $RD 'hdr = _norm(data[max(start, 0):m.start() + 2])' 'hdr = _norm(data[max(start - 400, 0):m.start() + 2])' "stream header window leaks into the previous object (RV8)"
mutate M57 $RB 'h = re.sub(r"[\t\r\n]", "", href).strip()' 'h = re.sub(r"[\t\n]", "", href).strip()' "a CR inside an href is not stripped (RV9)"
mutate M58 $RD '|Image|Type1C|CIDFontType0C|OpenType)\b|/Length[123]\b|/Alternate\b")' '|Image)\b|/Length[123]\b|/Alternate\b")' "font subtypes no longer skipped: false BLIND (RV10)"
mutate M59 $RD 'objstm = _OBJSTM.search(hdr) or _OBJSTM.search(hdr_nc) or re.search(rb"/First\b", hdr)' 'objstm = _OBJSTM.search(hdr)' "ObjStm marker only read from the raw header, /First ignored (R4-1)"
mutate M60 $RD 'if _BINARY.search(hdr_nc) and not objstm:' 'if _BINARY.search(hdr) and not objstm:' "binary marker read from a comment skips the stream (R4-1 comment_marker)"
mutate M61 $RD '            _check_skipped(out)
            return None, True' '            return None, True' "a skipped Flate body is not checked for hidden actions (R4-1)"
mutate M62 $RD '        _check_skipped(m.group(1))
        return None, False' '        return None, False' "a fake image-filter body is not checked for hidden objects (R4-1 wrap_*)"
mutate M63 $RD 'if _HIDDEN_OBJ.search(body) or _HIDDEN_ACT.search(_norm(body)):' 'if _HIDDEN_ACT.search(_norm(body)):' "the endobj / N G obj marker is not refused in a skipped body (R4-1 wrap_jsonly)"
mutate M64 $RD 'if _HIDDEN_OBJ.search(body) or _HIDDEN_ACT.search(_norm(body)):' 'if _HIDDEN_OBJ.search(body):' "the action-word check on a skipped body is gone (R4-1 bad_flate_font_hidden)"
echo "killed=$killed survived=$survived broken=$broken"
[ "$survived" -eq 0 ] && [ "$broken" -eq 0 ]
