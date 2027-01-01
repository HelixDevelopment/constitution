#!/usr/bin/env bash
# test_pdf_no_file_links.sh -- CON-PENDING-PDF-FILE-LINKS: a generated PDF must carry no file:// link target.
# Test-first record: legs 3 and 5 were observed RED (file:// present) before scripts/render/rebase_pdf_links.py
# was wired into the two PDF producers.  Real pandoc + weasyprint, no mocks; legs needing them SKIP loudly.
# Legs: 1 rebaser unit cases | 2 reader control needles | 3 raw render = RED, rebased = GREEN |
#       4 gate exit codes (1 FAIL / 0 PASS / 2 BLIND) | 5 real export_docs_formats.sh on a fixture repo.
# Exit: 0 all pass | 1 a check failed.  Side effects: one temp dir, trap-removed.
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export PATH="/home/milosvasic/.local/bin:$PATH"
R="$root/scripts/render"; G="$root/scripts/gates/cm_pdf_no_file_links.sh"
fails=0
pass() { echo "TEST PASS: $1"; }
bad() { echo "TEST FAIL: $1"; fails=$((fails + 1)); }
skip() { echo "TEST SKIP: $1"; }
tmp="$(mktemp -d "${TMPDIR:-/tmp}/pdflinks-test.XXXXXX")" || exit 1
trap 'rm -rf "${tmp:?}"' EXIT
B=https://github.com/Org/Repo/blob/main

# --- 1. rebaser unit cases -------------------------------------------------
cat >"$tmp/in.html" <<'H'
<a href="docs/x.md#s">a</a> <a class="q" href="../y.md">b</a> <a href="../../z.md">c</a> <a href="https://e.org/p">d</a> <a href="#f">e</a> <a href="file:///tmp/q">f</a> <a href="/abs.md">g</a> <a href="./">h</a>
H
out="$(python3 -I "$R/rebase_pdf_links.py" --dir docs/guides --base "$B" "$tmp/in.html")"
chk() { case "$out" in *"$2"*) pass "$1";; *) bad "$1 (want: $2)"; echo "    got: $out";; esac; }
chk "relative link + fragment resolved against --dir" "href=\"$B/docs/guides/docs/x.md#s\""
chk "../ resolved inside the repository" "href=\"$B/docs/y.md\""
chk "https kept" 'href="https://e.org/p"'
chk "fragment-only kept" 'href="#f"'
chk "./ resolves to the directory" "href=\"$B/docs/guides\""
case "$out" in *'../../z.md'*|*file:*|*'/abs.md'*) bad "escaping / file: / absolute href survived: $out";; *) pass "escaping, file: and absolute hrefs lose their href";; esac
out="$(python3 -I "$R/rebase_pdf_links.py" --dir . --root "$tmp" "$tmp/in.html" 2>&1)"   # no git remote: no base
case "$out" in *'href="docs/'*) bad "no base: relative href kept";; *) pass "no derivable base: relative hrefs dropped, never emitted raw";; esac

# --- 1b. credential-bearing remotes never reach the link base ----------------
FAKE=FAKE-PLACEHOLDER-NOT-A-TOKEN
mkdir -p "$tmp/cr" && ( cd "$tmp/cr" && git init -q . && git remote add origin "https://$FAKE@github.com/Org/Repo.git" )
cred_run() { python3 -I "$1" --dir . --root "$tmp/cr" "$tmp/in.html" 2>&1; }
out="$(cred_run "$R/rebase_pdf_links.py")"
case "$out" in *"$FAKE"*) bad "credential from the remote leaked into the output";; *) pass "userinfo remote: the placeholder credential is absent from the output";; esac
case "$out" in *blob/main*) bad "userinfo remote still produced a base";; *) pass "userinfo remote yields no base (relative links dropped)";; esac
( cd "$tmp/cr" && git remote set-url origin "https://github.com/Org/Repo.git" )
case "$(cred_run "$R/rebase_pdf_links.py")" in *"$B/docs/x.md"*) pass "control: the same remote without userinfo still yields its base";; *) bad "control: plain https remote yields no base";; esac
# paired mutant: the pre-fix regex (accepts userinfo in the host) must be caught by the credential check
python3 -I - "$R/rebase_pdf_links.py" "$tmp/mut.py" <<'PY'
import sys
s = open(sys.argv[1]).read()
i = s.index("def base_from_remote"); j = s.index("def derive_base")
old = ["def base_from_remote(url):",
       "    m = re.match(r'^(?:git@|ssh://git@|https?://)([^/:]+)[:/]([^/]+/[^/]+?)(?:\\.git)?/?$', url)",
       "    return f'https://{m.group(1)}/{m.group(2)}/blob/main' if m else None", "", "", ""]
open(sys.argv[2], "w").write(s[:i] + "\n".join(old) + s[j:])
PY
( cd "$tmp/cr" && git remote set-url origin "https://$FAKE@github.com/Org/Repo.git" )
case "$(cred_run "$tmp/mut.py")" in *"$FAKE"*|*blob/main*) pass "mutant (old regex) is caught: it leaks or builds a base for a userinfo remote";; *) bad "mutant (old regex) survived the credential check";; esac

# --- 2. reader control needles ----------------------------------------------
if ! command -v pandoc >/dev/null 2>&1 || ! command -v weasyprint >/dev/null 2>&1; then
    skip "pandoc/weasyprint absent: legs 2-5 NOT run (UNVERIFIED, not a pass)"; echo "fails=$fails"; [ "$fails" -eq 0 ]; exit $?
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
bash "$G" "$tmp/fix.pdf" >/dev/null 2>&1; rc=$?; [ "$rc" -eq 0 ] && pass "gate PASSes (0) on the rebased PDF (which still has an https link)" || bad "gate on clean PDF: rc=$rc (want 0)"
printf 'not a pdf' >"$tmp/np.pdf"; bash "$G" "$tmp/np.pdf" >/dev/null 2>&1; rc=$?; [ "$rc" -eq 2 ] && pass "gate is BLIND (2) on a non-PDF, never a pass" || bad "gate on non-PDF: rc=$rc (want 2)"
bash "$G" "$tmp/fix.pdf" "$tmp/raw.pdf" >/dev/null 2>&1; rc=$?; [ "$rc" -eq 1 ] && pass "gate FAIL dominates a clean PDF in the same run" || bad "mixed run: rc=$rc (want 1)"

# --- 5. the real producer ------------------------------------------------------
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
echo "fails=$fails"; [ "$fails" -eq 0 ]
