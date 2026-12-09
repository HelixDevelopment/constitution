#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
# cm_dir_index_lists_every_doc_mutation_test.sh — §1.1 paired mutation test for
# cm_dir_index_lists_every_doc.sh (§11.4.212).
#
# Two halves, both mandatory:
#
#  1. CONDITION cases. Each builds a scratch doc tree and checks the gate's exit
#     code AND its verdict line (`DIRINDEX-VERDICT<TAB>V<TAB>indexes<TAB>orphans`)
#     AND, where it matters, the exact set of named orphans. The cases cover
#     every link form and member class the gate claims to handle: M1..M5 (the
#     original cases), R0..R12 (the round-1 review witnesses, adopted in shape),
#     X1..X12 (forms added for the round-2 fixes), Y1..Y10 (the round-2
#     review witnesses W1..W11: link cycle, nested fence, .markdown sub-index,
#     --quiet with BLIND, code spans across blank lines, unused and footnote
#     definitions, data-href) and Z1..Z9 (the round-3 review witnesses of
#     V1, V2, V5, V6, V8, V10, V12, W9a, W9b). Case D1 runs the static half of
#     scripts/lib/test_md_links_differential.py (81 reader cases with the
#     target sets of pandoc -f gfm and markdown-it) against the reader beside
#     the gate under test.
#
#  2. CODE mutants. The gate and its link parser (scripts/lib/md_links.py) are
#     copied into a scratch layout, one line is changed per mutant, and the
#     whole condition suite is re-run against the copy. Every mutant MUST make at
#     least one case fail (killed). CM1..CM7 are the round-1 reviewer mutants
#     re-expressed against the new code; CM8..CM16 cover the round-2 additions,
#     and the CMnb variants repeat a parser mutant with the reader's self-test
#     neutralised, so a condition case (not only the BLIND needle) must kill it.
#     CM17..CM33 cover the round-4 single-pass reader. RM1..RM18 (round-2
#     review) and V1..V12 (round-3 review) are the reviewer mutants, applied as
#     exact-text replacements (§11.4.276(D)): verbatim where their target text
#     still exists, re-expressed with the same change where it targeted the
#     reader that round 4 replaced. A surviving mutant means a case is
#     missing: the test then FAILS.
#
# Usage: bash scripts/gates/cm_dir_index_lists_every_doc_mutation_test.sh
#        [--cases-only] [--gate <path>]
#   --cases-only  run half 1 only (half 2 calls the test this way)
#   --gate <path> the gate copy to test (default: the gate beside this file)
# Exit: 0 every case behaved and every code mutant was killed; 1 otherwise;
#       2 the test could not run (gate or library missing, bad arguments).
# Side effects: scratch directories under mktemp, removed on exit through a
# guarded path. Never touches the repository tree. Deps: bash, python3, timeout.
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
cases_only=0
gate="$here/cm_dir_index_lists_every_doc.sh"
while [ $# -gt 0 ]; do
  case "$1" in
    --cases-only) cases_only=1; shift ;;
    --gate) [ $# -ge 2 ] && [ -n "$2" ] || { echo "usage: --gate <path>" >&2; exit 2; }; gate="$2"; shift 2 ;;
    *) echo "unknown arg '$1'" >&2; exit 2 ;;
  esac
done
[ -f "$gate" ] || { echo "BLIND: gate missing: $gate"; exit 2; }

tmp="$(mktemp -d)" || exit 2
[ -n "${tmp:-}" ] && [ -d "$tmp" ] || exit 2
trap 'rm -rf "${tmp:?}"' EXIT
fail=0
TAB="$(printf '\t')"

# run_gate <root> [args...] -> sets rc, writes $tmp/out and $tmp/err
run_gate(){ local r="$1"; shift; timeout 20 bash "$gate" --root "$r" "$@" >"$tmp/out" 2>"$tmp/err"; rc=$?; }
verdict(){ grep "^DIRINDEX-VERDICT${TAB}" "$tmp/out" | tail -1; }
orphans(){ grep "^DIRINDEX-ORPHAN${TAB}" "$tmp/out" | cut -f3 | sort -u | tr '\n' ' ' | sed 's/ $//'; }
bad(){ echo "FAIL $1"; sed 's/^/    | /' "$tmp/out" "$tmp/err"; fail=1; }

# expect <name> <rc> <verdict tail "V<TAB>n<TAB>m" or "-"> <orphan set or "-">
expect(){
  local name="$1" want_rc="$2" want_v="$3" want_o="$4"
  if [ "$rc" != "$want_rc" ]; then bad "$name: rc want=$want_rc got=$rc"; return; fi
  if [ "$want_v" != "-" ]; then
    local got_v; got_v="$(verdict)"
    [ "$got_v" = "DIRINDEX-VERDICT${TAB}${want_v}" ] || { bad "$name: verdict want='$want_v' got='$got_v'"; return; }
  fi
  if [ "$want_o" != "-" ]; then
    local got_o; got_o="$(orphans)"
    [ "$got_o" = "$want_o" ] || { bad "$name: orphans want='$want_o' got='$got_o'"; return; }
  fi
  echo "PASS $name"
}

n=0
fresh(){ n=$((n+1)); R="$tmp/c$n"; mkdir -p "$R/docs/x"; }
idx(){ # idx <dir-rel> <claim-dir> <body lines...>
  local d="$1" c="$2"; shift 2
  mkdir -p "$R/$d"
  { printf '# Index\n\nIndex of every Markdown document under `%s/`.\n\n' "$c"; printf '%s\n' "$@"; } > "$R/$d/README.md"
}
doc(){ mkdir -p "$(dirname "$R/$1")"; printf '# %s\n' "$(basename "$1")" > "$R/$1"; }
V(){ printf '%s\t%s\t%s' "$1" "$2" "$3"; }

# ---------------- M: original cases, now asserting the verdict line ----------
fresh; idx docs/x docs/x '- [A](a.md)' '- [B](b.md)'; doc docs/x/a.md; doc docs/x/b.md
run_gate "$R"; expect "M1 clean" 0 "$(V PASS 1 0)" ""
doc docs/x/c.md
run_gate "$R"; expect "M2 orphan added" 1 "$(V FAIL 1 1)" "docs/x/c.md"
printf -- '- [C](c.md)\n' >> "$R/docs/x/README.md"
run_gate "$R"; expect "M3 relinked" 0 "$(V PASS 1 0)" ""
printf '# X\n\nNo claim here.\n' > "$R/docs/x/README.md"
run_gate "$R"; expect "M4 no claim -> SKIP" 3 "$(V SKIP 0 0)" ""
idx docs/x docs/x
run_gate "$R"; expect "M5 links nothing -> BLIND" 2 "$(V BLIND 1 3)" -
grep -q "^DIRINDEX-BLIND${TAB}docs/x/README.md${TAB}" "$tmp/out" || bad "M5 BLIND line does not name the index"

# ---------------- R: round-1 reviewer witnesses -------------------------------
fresh; idx docs/x docs/x '- [A](a.md)'; doc docs/x/a.md
run_gate "$R"; expect "R0 control" 0 "$(V PASS 1 0)" ""

fresh; idx docs/x docs/x '- [A](a.md)' '- [Y](y/)'; doc docs/x/a.md
idx docs/x/y docs/x/y '- [P](p.md)'; doc docs/x/y/p.md; doc docs/x/y/q.md
run_gate "$R"; expect "R1 nested claiming index, orphan in it" 1 "$(V FAIL 2 2)" "docs/x/y/q.md"

fresh; idx docs/x docs/x '- [A](a.md)' '- [B](b.md "a title")' "- [C](c.md 'single')" '- [D](d.md (paren))'
doc docs/x/a.md; doc docs/x/b.md; doc docs/x/c.md; doc docs/x/d.md
run_gate "$R"; expect "R2 links with titles" 0 "$(V PASS 1 0)" ""

fresh; idx docs/x docs/x '- [A](a.md)' '' '[B]: b.md' '  [c-ref]: <c.md> "t"' 'See [B] and [c-ref].'
doc docs/x/a.md; doc docs/x/b.md; doc docs/x/c.md
run_gate "$R"; expect "R3 reference-style links" 0 "$(V PASS 1 0)" ""

fresh; idx docs/x docs/x '- [A](a.md)' '- [B](<b c.md>)'; doc docs/x/a.md; doc "docs/x/b c.md"
run_gate "$R"; expect "R4 angle-bracket link with a space" 0 "$(V PASS 1 0)" ""

fresh; idx docs/x docs/x '- [A](a.md)' '' '```' '- [B](b.md)' '```' '<!-- [C](c.md) -->' '<!--' '[D](d.md)' '-->' '~~~~' '[E](e.md)' '~~~~' 'Inline `[F](f.md)` code.'
for f in a b c d e f; do doc "docs/x/$f.md"; done
run_gate "$R"; expect "R5 fence / comment / code-span links are not links" 1 "$(V FAIL 1 5)" "docs/x/b.md docs/x/c.md docs/x/d.md docs/x/e.md docs/x/f.md"

fresh; idx docs/x docs/x '- [A](a.md)'; doc docs/x/a.md; doc docs/x/B.MD
run_gate "$R"; expect "R6 upper-case .MD member" 1 "$(V FAIL 1 1)" "docs/x/B.MD"
printf -- '- [B](B.MD)\n' >> "$R/docs/x/README.md"
run_gate "$R"; expect "R6b .MD member linked" 0 "$(V PASS 1 0)" ""

fresh; idx docs/x docs/x '- [A](a.md)'; doc docs/x/a.md; ln -s /nonexistent/z.md "$R/docs/x/z.md"
run_gate "$R"; expect "R7 dangling symlink member" 1 "$(V FAIL 1 1)" "docs/x/z.md"
grep -q "^DIRINDEX-DANGLING${TAB}docs/x/README.md${TAB}docs/x/z.md" "$tmp/out" || bad "R7 dangling not named as dangling"

fresh; idx docs/x docs/x '- [A](a.md)' '- [B](b%20c.md)'; doc docs/x/a.md; doc "docs/x/b c.md"
run_gate "$R"; expect "R8 percent-encoded link" 0 "$(V PASS 1 0)" ""

fresh; idx docs/x docs/x '- [A](a.md)' '- [M](missing.md)'; doc docs/x/a.md
run_gate "$R"; expect "R9 link to a missing file (out of scope)" 0 "$(V PASS 1 0)" ""

fresh; idx docs/x docs/x '- [A](a.md)'; doc docs/x/a.md
timeout 5 bash "$gate" --root >"$tmp/out" 2>"$tmp/err"; rc=$?
expect "R10 --root with no value -> usage" 64 - -
timeout 5 bash "$gate" --root "" >"$tmp/out" 2>"$tmp/err"; rc=$?
expect "R10b --root with an empty value -> usage" 64 - -
timeout 5 bash "$gate" --bogus >"$tmp/out" 2>"$tmp/err"; rc=$?
expect "R10c unknown option -> usage" 64 - -
timeout 5 bash "$gate" --root "$R" stray >"$tmp/out" 2>"$tmp/err"; rc=$?
expect "R10d stray operand -> usage" 64 - -

fresh; idx docs/x docs/x '- [A](a.md)' '- <a href="b.md">B</a>' "- <A HREF='c.md'>C</A>"; doc docs/x/a.md; doc docs/x/b.md; doc docs/x/c.md
run_gate "$R"; expect "R11 HTML <a href>" 0 "$(V PASS 1 0)" ""

fresh; idx docs/x docs/x '- [A](a.md)' '- [B](./b.md)'; doc docs/x/a.md; doc docs/x/b.md
run_gate "$R"; expect "R12 ./ link" 0 "$(V PASS 1 0)" ""

# ---------------- X: forms added in round 2 -----------------------------------
fresh; idx docs/x docs/x '- [A](a.md)' '- [Y](y/)'; doc docs/x/a.md
mkdir -p "$R/docs/x/y"; printf '# Y\n\n- [P](p.md)\n' > "$R/docs/x/y/README.md"; doc docs/x/y/p.md; doc docs/x/y/q.md
run_gate "$R"; expect "X1 subtree doc unreached through a non-claiming sub-index" 1 "$(V FAIL 1 1)" "docs/x/y/q.md"
printf -- '- [Q](q.md)\n' >> "$R/docs/x/y/README.md"
run_gate "$R"; expect "X2 subtree doc reached through the sub-index" 0 "$(V PASS 1 0)" ""

fresh; idx docs/x docs/x '- [A](/docs/x/a.md)' '- [B](b.md#frag)' '- [C](c.md?x=1)'; doc docs/x/a.md; doc docs/x/b.md; doc docs/x/c.md
run_gate "$R"; expect "X3 root-relative, fragment, query" 0 "$(V PASS 1 0)" ""

fresh; idx docs/x docs/x '- [A](a.md)'; doc docs/x/a.md; doc docs/x/m.md; doc docs/x/mm.md
run_gate "$R"; expect "X4 m-prefixed orphans are named" 1 "$(V FAIL 1 2)" "docs/x/m.md docs/x/mm.md"

fresh; idx docs/a/b/c docs/a/b/c '- [A](a.md)'; doc docs/a/b/c/a.md; doc docs/a/b/c/z.md
run_gate "$R"; expect "X5 deep claiming index found" 1 "$(V FAIL 1 1)" "docs/a/b/c/z.md"

fresh; idx docs/x docs/x '- [A](a.md)'; doc docs/x/a.md; doc docs/x/o.md
run_gate "$R" --quiet
expect "X6 --quiet keeps the verdict line, drops orphan lines" 1 "$(V FAIL 1 1)" ""

fresh; idx docs/x docs/x '- [A](a.md)' '- [H](../hub.md)'; doc docs/x/a.md; doc docs/x/deep.md
printf '# hub\n\n- [D](x/deep.md)\n' > "$R/docs/hub.md"
run_gate "$R"; expect "X7 walk stays inside the claimed subtree" 1 "$(V FAIL 1 1)" "docs/x/deep.md"

fresh; idx docs/x docs/x '- [A](a.md)' '- [B](b.markdown)'; doc docs/x/a.md; doc docs/x/b.markdown; doc docs/x/c.Markdown
run_gate "$R"; expect "X8 .markdown members" 1 "$(V FAIL 1 1)" "docs/x/c.Markdown"

fresh; idx docs/x docs/x '- [A](a.md)' '- [B](sub)'; doc docs/x/a.md
mkdir -p "$R/docs/x/sub"; printf '# S\n\n- [S1](s1.md)\n' > "$R/docs/x/sub/readme.md"; doc docs/x/sub/s1.md
run_gate "$R"; expect "X9 directory link to a lower-case readme.md" 0 "$(V PASS 1 0)" ""

fresh; printf '# X\n\nIndex of every Markdown document under `docs/x/`.\n\n- [A](a.md)\n' > "$R/docs/x/readme.md"; doc docs/x/a.md; doc docs/x/b.md
run_gate "$R"; expect "X10 lower-case claiming readme.md" 1 "$(V FAIL 1 1)" "docs/x/b.md"

fresh; mkdir -p "$R/docs/x"; printf '# X\n\n| [g](g.md) | Index of every Markdown document under `docs/x/` is quoted here |\n' > "$R/docs/x/README.md"; doc docs/x/g.md; doc docs/x/h.md
run_gate "$R"; expect "X11 claim phrase quoted mid-line is not a claim" 3 "$(V SKIP 0 0)" ""

fresh; mkdir -p "$R/docs/x"; printf '# X\n\n```\nIndex of every Markdown document under `docs/x/`.\n```\n\n- [A](a.md)\n' > "$R/docs/x/README.md"; doc docs/x/a.md; doc docs/x/h.md
run_gate "$R"; expect "X12 claim phrase inside a fence is not a claim" 3 "$(V SKIP 0 0)" ""

# ---------------- Y: round-3 cases (review round 2, witnesses W1..W11) ---------
# Y1 (W1, kills RM2): a link cycle (a <-> b, a -> back to the index). Without the
# visited set the walk never ends; run_gate's timeout 20 turns a hang into rc 124.
fresh; idx docs/x docs/x '- [A](a.md)'
printf '# a\n[back](README.md) [b](b.md)\n' > "$R/docs/x/a.md"; printf '# b\n[a](a.md)\n' > "$R/docs/x/b.md"
run_gate "$R"; expect "Y1 link cycle terminates" 0 "$(V PASS 1 0)" ""
# Y2 (W10, kills RM10): a shorter inner fence does not close a longer outer one
fresh; idx docs/x docs/x '- [A](a.md)' '' '````' '```' '- [B](b.md)' '```' '````'; doc docs/x/a.md; doc docs/x/b.md
run_gate "$R"; expect "Y2 nested fence hides its link" 1 "$(V FAIL 1 1)" "docs/x/b.md"
# Y3 (W9, kills RM9): a .markdown sub-index is walked
fresh; idx docs/x docs/x '- [A](a.md)' '- [Y](y/sub.markdown)'; doc docs/x/a.md; doc docs/x/y/q.md
printf '# sub\n- [q](q.md)\n' > "$R/docs/x/y/sub.markdown"
run_gate "$R"; expect "Y3 walk continues through a .markdown sub-index" 0 "$(V PASS 1 0)" ""
# Y4 (N10, kills RM13): --quiet does not hide the evidence of a BLIND verdict
fresh; idx docs/x docs/x; doc docs/x/a.md; doc docs/x/b.md
run_gate "$R" --quiet; expect "Y4 --quiet with BLIND keeps orphan lines" 2 "$(V BLIND 1 2)" "docs/x/a.md docs/x/b.md"
# Y5 (W2, N4a): a lone backtick in an earlier paragraph does not hide the claim
fresh; mkdir -p "$R/docs/x"; printf '# X\n\nUse a lone ` backtick here.\n\nIndex of every Markdown document under `docs/x/`.\n\n- [A](a.md)\n' > "$R/docs/x/README.md"; doc docs/x/a.md; doc docs/x/b.md
run_gate "$R"; expect "Y5 code span does not cross a blank line (claim)" 1 "$(V FAIL 1 1)" "docs/x/b.md"
# Y6 (W11, N4b): a code span does not swallow a link in a later paragraph
fresh; idx docs/x docs/x '- [A](a.md) uses `x' '' '- [B](b.md)' '' 'and later y` here'; doc docs/x/a.md; doc docs/x/b.md
run_gate "$R"; expect "Y6 code span does not cross a blank line (link)" 0 "$(V PASS 1 0)" ""
# Y7 (W3, N5): an unused reference definition renders no link
fresh; idx docs/x docs/x '- [A](a.md)' '' '[unused]: b.md'; doc docs/x/a.md; doc docs/x/b.md
run_gate "$R"; expect "Y7 unused reference definition is not a link" 1 "$(V FAIL 1 1)" "docs/x/b.md"
# Y8 (W8, N5): a footnote definition is not a link
fresh; idx docs/x docs/x '- [A](a.md)[^1]' '' '[^1]: b.md'; doc docs/x/a.md; doc docs/x/b.md
run_gate "$R"; expect "Y8 footnote definition is not a link" 1 "$(V FAIL 1 1)" "docs/x/b.md"
# Y9 (W5, N5): data-href is not href
fresh; idx docs/x docs/x '- [A](a.md)' '<a data-href="b.md">not a link</a>'; doc docs/x/a.md; doc docs/x/b.md
run_gate "$R"; expect "Y9 data-href is not a link" 1 "$(V FAIL 1 1)" "docs/x/b.md"
# Y10: a full and a collapsed reference use their definitions (labels case-insensitive)
fresh; idx docs/x docs/x '- [A](a.md)' '- [the b][B-Ref] and [c][]' '' '[b-ref]: b.md' '[C]: c.md'; doc docs/x/a.md; doc docs/x/b.md; doc docs/x/c.md
run_gate "$R"; expect "Y10 full and collapsed references" 0 "$(V PASS 1 0)" ""

# ---------------- Z: round-4 cases (review round 3, witnesses V5..V12, W9a/W9b) ---
# Z1 (V5): the subtree test needs the separator: docs/xy is not inside docs/x
fresh; idx docs/x docs/x '- [A](a.md)' '- [H](../xy/hub.md)'; doc docs/x/a.md; doc docs/x/deep.md
mkdir -p "$R/docs/xy"; printf '# hub\n\n[D](../x/deep.md)\n' > "$R/docs/xy/hub.md"
run_gate "$R"; expect "Z1 a sibling with the same prefix is outside the subtree" 1 "$(V FAIL 1 1)" "docs/x/deep.md"
# Z2 (V6): an index alone in its directory has nothing to reach and is not BLIND
fresh; idx docs/x docs/x '- [ext](https://x.invalid/)'
run_gate "$R"; expect "Z2 lone index is PASS, not BLIND" 0 "$(V PASS 1 0)" ""
# Z3 (V8): a directory symlink in the subtree is not descended (documented limit)
fresh; idx docs/x docs/x '- [A](a.md)'; doc docs/x/a.md; doc docs/other/o.md; ln -s ../other "$R/docs/x/lnk"
run_gate "$R"; expect "Z3 directory symlink not descended" 0 "$(V PASS 1 0)" ""
# Z4 (V10): a claim inside an HTML comment is not a claim
fresh; mkdir -p "$R/docs/x"; printf '# I\n\n<!--\nIndex of every Markdown document under `docs/x/`.\n-->\n\n- [A](a.md)\n' > "$R/docs/x/README.md"; doc docs/x/a.md; doc docs/x/b.md
run_gate "$R"; expect "Z4 claim inside an HTML comment is not a claim" 3 "$(V SKIP 0 0)" ""
# Z5 (V12): a dangling symlink member stays an orphan even when it is linked
fresh; idx docs/x docs/x '- [A](a.md)' '- [Z](z.md)'; doc docs/x/a.md; ln -s /nonexistent/z.md "$R/docs/x/z.md"
run_gate "$R"; expect "Z5 linked dangling symlink is still reported" 1 "$(V FAIL 1 1)" "docs/x/z.md"
# Z6 (F3, W9a): a fence opener inside an HTML comment does not hide the link after it
fresh; idx docs/x docs/x '- [A](a.md)' '' '<!--' '```' '-->' '- [B](b.md)' '' '```'; doc docs/x/a.md; doc docs/x/b.md
run_gate "$R"; expect "Z6 fence inside a comment, link after the comment" 0 "$(V PASS 1 0)" ""
# Z7 (W9b): a fence after an unclosed inline comment opener still hides its content
fresh; idx docs/x docs/x '- [A](a.md)' '' 'x <!--' '```' '-->' '[B](b.md)' '```'; doc docs/x/a.md; doc docs/x/b.md
run_gate "$R"; expect "Z7 fence after an inline comment opener hides its link" 1 "$(V FAIL 1 1)" "docs/x/b.md"
# Z8 (F1, V1): a fence line with an info string does not close the fence
fresh; idx docs/x docs/x '- [A](a.md)' '' '```bash' 'x' '```bash' '[B](b.md)' '```'; doc docs/x/a.md; doc docs/x/b.md
run_gate "$R"; expect "Z8 info-string line does not close a fence" 1 "$(V FAIL 1 1)" "docs/x/b.md"
# Z9 (F1, V2b): a fence indented 2 spaces, with blank lines inside, still hides its link
fresh; idx docs/x docs/x '- [A](a.md)' '' '  ```' '' '  [B](b.md)' '' '  ```'; doc docs/x/a.md; doc docs/x/b.md
run_gate "$R"; expect "Z9 indented fence with blank lines hides its link" 1 "$(V FAIL 1 1)" "docs/x/b.md"
# D1: the reader's differential case set (scripts/lib/test_md_links_differential.py),
# static half, against the reader that sits beside the gate under test. It holds the
# reference-renderer oracle for every form (§11.4.245 DERIVED).
gate_lib="$(cd "$(dirname "$gate")" && pwd)/../lib/md_links.py"
difft="$here/../lib/test_md_links_differential.py"
if [ ! -f "$difft" ]; then echo "FAIL D1 differential test missing: $difft"; fail=1
else
  timeout 120 python3 -I "$difft" --lib "$gate_lib" --static-only >"$tmp/out" 2>"$tmp/err"; rc=$?
  if [ "$rc" = 0 ] && grep -q '^DIFFERENTIAL PASS$' "$tmp/out"; then echo "PASS D1 differential static"
  else bad "D1 differential static: rc=$rc $(grep '^FAIL' "$tmp/out" | head -3 | tr '\n' ';')"; fi
fi

if [ "$cases_only" = 1 ]; then
  [ "$fail" = 0 ] && echo "CASES ALL PASS" || echo "CASES SOME FAILED"
  exit "$fail"
fi

# ---------------- half 2: code mutants must be killed -------------------------
lib="$here/../lib/md_links.py"
[ -f "$lib" ] || { echo "BLIND: parser library missing: $lib"; exit 2; }
# mutate <id> <gate|lib> <python-regex> <replacement>: the pattern must match
# exactly one line (a mutant that applies nowhere is itself a FAIL).
mutate(){
  local id="$1" which="$2" pat="$3" rep="$4" m="$tmp/mut_$1" extra="${5:-}"
  mkdir -p "$m/scripts/gates" "$m/scripts/lib"
  cp "$gate" "$m/scripts/gates/cm_dir_index_lists_every_doc.sh"
  cp "$lib" "$m/scripts/lib/md_links.py"
  local tgt="$m/scripts/gates/cm_dir_index_lists_every_doc.sh"
  [ "$which" = lib ] && tgt="$m/scripts/lib/md_links.py"
  if ! python3 -I - "$tgt" "$pat" "$rep" <<'PY'
import re, sys
p, pat, rep = sys.argv[1], sys.argv[2], sys.argv[3]
lines = open(p, encoding="utf-8").read().split("\n")
hits = [i for i, l in enumerate(lines) if re.search(pat, l)]
if len(hits) != 1:
    print("mutant pattern matched %d lines" % len(hits)); sys.exit(1)
i = hits[0]
indent = re.match(r"\s*", lines[i]).group(0)
lines[i] = indent + rep
open(p, "w", encoding="utf-8").write("\n".join(lines))
PY
  then echo "FAIL $id: mutant could not be applied"; fail=1; return; fi
  # optional second edit: neutralise the reader's self-test, so the mutant must
  # be killed by a condition case and not only by the BLIND control needle
  if [ "$extra" = noselftest ] && ! sed -i 's/^    problems = \[\]  # MUT:selftest$/    return []  # MUT:selftest/' "$m/scripts/lib/md_links.py"; then
    echo "FAIL $id: self-test neutraliser could not be applied"; fail=1; return; fi
  if [ "$extra" = noselftest ] && ! grep -q '^    return \[\]  # MUT:selftest$' "$m/scripts/lib/md_links.py"; then
    echo "FAIL $id: self-test neutraliser did not apply"; fail=1; return; fi
  if bash "$here/cm_dir_index_lists_every_doc_mutation_test.sh" --cases-only --gate "$m/scripts/gates/cm_dir_index_lists_every_doc.sh" >"$m/log" 2>&1; then
    echo "FAIL $id SURVIVED"; fail=1
  else
    echo "PASS $id killed ($(grep -c '^FAIL' "$m/log") case(s) failed: $(grep '^FAIL' "$m/log" | head -2 | cut -c6-60 | tr '\n' ';'))"
  fi
}
mutate CM1  lib  'MUT:dirlink'        'pass  # MUT:dirlink disabled'
mutate CM2  gate 'MUT:members-filter' "if name.lower().startswith('m'): continue  # MUT:members-filter"
mutate CM3  gate 'MUT:blind-cond'     'if False:  # MUT:blind-cond'
mutate CM4  lib  'MUT:dotslash'       'mine.append((op["pos"], dest)) if not dest.startswith("./") else None  # MUT:dotslash'
mutate CM5  gate 'MUT:claim-discovery' 'dirnames[:] = dirnames if dp == docs else []  # MUT:claim-discovery'
mutate CM6  gate 'MUT:verdict-label'  'v = "PASS"  # MUT:verdict-label'
mutate CM7  gate 'MUT:exit-code'      'code = 0  # MUT:exit-code'
mutate CM8  lib  'MUT:fence$'         'if False:  # MUT:fence'
mutate CM9  lib  'MUT:comment'        'r"<!--(?!)"  # MUT:comment'
mutate CM10 lib  'MUT:pct'            't = t  # MUT:pct'
mutate CM11 gate 'MUT:recursive'      'dirnames[:] = []  # MUT:recursive'
mutate CM12 gate 'MUT:arity'          ':  # MUT:arity'
mutate CM13 lib  'MUT:refdef-first'   'pass  # MUT:refdef-first'
mutate CM14 gate 'MUT:subtree-walk'   'pass  # MUT:subtree-walk'
mutate CM15 gate 'MUT:claim-anchor'   'CLAIM = re.compile(r"Index of every Markdown document under")  # MUT:claim-anchor'
mutate CM16 gate 'MUT:claim-carrier'  'if CLAIM.search(text): claiming.append(p)  # MUT:claim-carrier'
# the same parser mutants with the reader's self-test neutralised: each must
# still be killed by a condition case (the self-test is a second line, not the only one)
mutate CM4b  lib 'MUT:dotslash'     'mine.append((op["pos"], dest)) if not dest.startswith("./") else None  # MUT:dotslash' noselftest
mutate CM8b  lib 'MUT:fence$'       'if False:  # MUT:fence' noselftest
mutate CM9b  lib 'MUT:comment'      'r"<!--(?!)"  # MUT:comment' noselftest
mutate CM10b lib 'MUT:pct'          't = t  # MUT:pct' noselftest
mutate CM13b lib 'MUT:refdef-first' 'pass  # MUT:refdef-first' noselftest
# round-4 reader rules (single-pass reader), each with the self-test off so a
# named case must kill it. CM19 now inverts "first definition wins" (the old
# CM19 "used definitions only" rule is structural in the new reader: a
# definition yields a link only through a reference that resolves to it).
mutate CM17 lib 'MUT:codespan'      'if True:  # MUT:codespan' noselftest
mutate CM18 lib 'MUT:footnote'      'if False:  # MUT:footnote' noselftest
mutate CM19 lib 'MUT:refdef-first'  'defs[_label(label)] = _decode(dest)  # MUT:refdef-first' noselftest
mutate CM20 lib 'MUT:href-attr'     'if am.group(1).lower().endswith("href"):  # MUT:href-attr' noselftest
mutate CM21 lib 'MUT:icode'         'if False:  # MUT:icode' noselftest
mutate CM22 lib 'MUT:html-block'    'if False:  # MUT:html-block' noselftest
mutate CM23 lib 'MUT:nested-link'   'for b in []:  # MUT:nested-link' noselftest
mutate CM24 lib 'MUT:image'         'if False:  # MUT:image' noselftest
mutate CM25 lib 'MUT:escape'        'if False:  # MUT:escape' noselftest
mutate CM26 lib 'MUT:entity'        'out.append(m.group(0)); i = m.end(); continue  # MUT:entity' noselftest
mutate CM27 lib 'MUT:dest-paren'    'return None  # MUT:dest-paren' noselftest
mutate CM28 lib 'MUT:refdef-junk'   'if end is None:  # MUT:refdef-junk' noselftest
mutate CM30 lib 'MUT:shortcut'      'pass  # MUT:shortcut' noselftest
mutate CM31 lib 'MUT:rawhtml'       'if False:  # MUT:rawhtml' noselftest
mutate CM32 lib 'MUT:dest-escape'   'if False:  # MUT:dest-escape' noselftest
mutate CM33 lib 'MUT:href$'         'return v  # MUT:href' noselftest

# ---------------- reviewer mutants (§11.4.276(D)) -----------------------------
# Each one is an exact-text replacement that must apply exactly once and change
# the file; the source of each set is named above it.
mutate_exact(){
  local id="$1" which="$2" old="$3" new="$4" x="${5:-}" m="$tmp/rmut_$1"
  mkdir -p "$m/scripts/gates" "$m/scripts/lib"
  cp "$gate" "$m/scripts/gates/cm_dir_index_lists_every_doc.sh"; cp "$lib" "$m/scripts/lib/md_links.py"
  local tgt="$m/scripts/gates/cm_dir_index_lists_every_doc.sh"; [ "$which" = lib ] && tgt="$m/scripts/lib/md_links.py"
  if ! python3 -I -c 'import sys;p,o,n=sys.argv[1:4];t=open(p).read();c=t.count(o)
if c!=1 or o==n: print("APPLY-COUNT",c); sys.exit(1)
open(p,"w").write(t.replace(o,n))' "$tgt" "$old" "$new"; then echo "FAIL $id: mutant could not be applied"; fail=1; return; fi
  if [ "$x" = noselftest ]; then
    sed -i 's/^    problems = \[\]  # MUT:selftest$/    return []  # MUT:selftest/' "$m/scripts/lib/md_links.py"
    grep -q '^    return \[\]  # MUT:selftest$' "$m/scripts/lib/md_links.py" || { echo "FAIL $id: self-test neutraliser did not apply"; fail=1; return; }
  fi
  if timeout 600 bash "$here/cm_dir_index_lists_every_doc_mutation_test.sh" --cases-only --gate "$m/scripts/gates/cm_dir_index_lists_every_doc.sh" >"$m/log" 2>&1; then
    echo "FAIL $id SURVIVED"; fail=1
  else
    echo "PASS $id killed ($(grep -c '^FAIL' "$m/log") case(s) failed: $(grep '^FAIL' "$m/log" | head -2 | cut -c6-60 | tr '\n' ';'))"
  fi
}
# Round-2 reviewer mutants RM1..RM18 (review round 2, tools/rmut.sh, sha256
# 228caf95...). Those on the gate and on resolve()/dir_readme() still apply
# verbatim. The reader they targeted (RM5, RM6, RM10, RM11, RM12, RM16) was
# replaced in round 4 by a single-pass reader; each of those is re-expressed
# against the new code with the same semantic change, named in the comment.
mutate_exact RM1 gate '--root) [ $# -ge 2 ] && [ -n "$2" ] || usage  # MUT:arity' '--root) :  # RM1'
mutate_exact RM2 gate '            if p in seen: continue' '            pass  # RM2'
mutate_exact RM3 gate '            if not (p == d or p.startswith(d + os.sep)): continue' '            pass  # RM3'
mutate_exact RM4 gate '        if os.path.islink(m) and not os.path.exists(m):' '        if False:  # RM4'
# RM5 (code spans are not carriers): only the opening backtick run is skipped
mutate_exact RM5 lib $'            if close < 0:  # MUT:codespan\n                i = j; continue\n            spans.append(("code", i, close))\n            i = close; continue' '            i = j; continue  # RM5' noselftest
# RM6 (<a href> no longer read): inline raw-HTML href dropped
mutate_exact RM6 lib '                    mine.append((i, h))  # MUT:href-inline' '                    pass  # RM6' noselftest
mutate_exact RM7 lib 't = t.split("#", 1)[0].split("?", 1)[0]' 't = t.split("#", 1)[0]  # RM7' noselftest
mutate_exact RM8 lib 'base = os.path.join(root, t.lstrip("/")) if t.startswith("/") else os.path.join(doc_dir, t)' 'base = os.path.join(doc_dir, t)  # RM8' noselftest
mutate_exact RM9 gate '            if is_md(p) and os.path.isfile(p): stack.append(p)  # MUT:subtree-walk' '            if p.endswith(".md") and os.path.isfile(p): stack.append(p)  # RM9'
# RM10 (a shorter inner fence closes a longer outer one)
mutate_exact RM10 lib 'if m and m.group(2)[0] == leaf["ch"] and len(m.group(2)) >= leaf["len"] \' 'if m and m.group(2)[0] == leaf["ch"] \' noselftest
# RM11 (an indented definition is not read): the paragraph keeps its indent
mutate_exact RM11 lib '"lines": [(ln, p + ind)]}  # MUT:para-indent' '"lines": [(ln, p)]}  # RM11' noselftest
# RM12 (a link with a title is not read)
mutate_exact RM12 lib '                        elif k2 > d[1] and k2 < n:  # MUT:title' '                        elif False:  # RM12' noselftest
mutate_exact RM13 gate '    if not quiet or v == "BLIND":' '    if not quiet:  # RM13'
mutate_exact RM14 gate '            out.append("DIRINDEX-DANGLING\t%s\t%s" % (rel(idx), rel(m)))' '            pass  # RM14'
mutate_exact RM15 gate 'CLAIM = re.compile(r"^Index of every Markdown document under", re.M)' 'CLAIM = re.compile(r"^Index of every Markdown document under")'
# RM16 (~~~ fences not recognised)
mutate_exact RM16 lib '(`{3,}|~{3,})(.*)$")' '(`{3,})(.*)$")' noselftest
mutate_exact RM17 lib '        if name.lower() == "readme.md":' '        if name == "README.md":'
mutate_exact RM18 gate '    others = [m for m in members if m != idx]' '    others = members'
# Round-3 reviewer mutants V1..V12 (review round 3, tools/rmut3.sh). V5, V6,
# V8 and V12 apply verbatim to the gate. V1, V2, V3, V4, V7, V9 and V11
# targeted the replaced reader and are re-expressed with the same semantic
# change; V10 called md._strip_fences, which no longer exists, and is
# re-expressed with the kinds= argument. The killing cases are named in the
# differential test header and in the Z cases above.
# V1 (a fence line with an info string closes the fence): Z8, v01_fence_close_info
mutate_exact V1 lib '                            and not m.group(3).strip():  # MUT:fence-close' '                            and True:  # V1' noselftest
# V2 (fences only at column 0): Z9, v02_fence_indent2, v02b_fence_indent2_blank
mutate_exact V2 lib '_FENCE_OPEN = re.compile(r"^( {0,3})(' '_FENCE_OPEN = re.compile(r"^()(' noselftest
# V3 (greedy HTML comment): v03b_two_inline_comments
mutate_exact V3 lib '<!--[\s\S]*?-->"' '<!--[\s\S]*-->"' noselftest
# V4 (labels not whitespace-folded): c29_label_fold, n09_refdef_multiline_label
mutate_exact V4 lib '    return " ".join(s.split()).casefold()  # MUT:label-fold' '    return s.casefold()  # V4' noselftest
# V5 (subtree test without the separator): Z1
mutate_exact V5 gate '            if not (p == d or p.startswith(d + os.sep)): continue' '            if not p.startswith(d): continue'
# V6 (a lone index is BLIND): Z2
mutate_exact V6 gate '    if others and not any(m in seen for m in others):  # MUT:blind-cond' '    if not any(m in seen for m in others):  # V6'
# V7 (unquoted href= not read): v07_href_unquoted
mutate_exact V7 lib $'            if v is None:\n                return None\n            if v[:1]' $'            if v is None or v[:1] not in "\x22\x27":  # V7\n                return None\n            if v[:1]' noselftest
# V8 (member walk follows directory symlinks): Z3
mutate_exact V8 gate '    for dp, dirnames, files in os.walk(d):' '    for dp, dirnames, files in os.walk(d, followlinks=True):'
# V9 (fence wins over an open HTML comment, the old strip order): Z6, v09a_fence_in_comment
mutate_exact V9 lib 'and all_matched:  # MUT:verbatim-first' 'and all_matched and not (leaf["kind"] == "html" and _FENCE_OPEN.match(rest)):  # V9' noselftest
# V10 (a claim in a comment or code span counts): Z4
mutate_exact V10 gate '        if CLAIM.search(md.strip_carriers(text)): claiming.append(p)  # MUT:claim-carrier' '        if CLAIM.search(md.strip_carriers(text, kinds={"fence"})): claiming.append(p)  # V10'
# V11 (angle-bracket destination not read): R4, v11_angle_dest
mutate_exact V11 lib '    if i < n and s[i] == "<":  # MUT:angle' '    if False:  # V11' noselftest
# V12 (a linked dangling symlink passes): Z5
mutate_exact V12 gate '        if os.path.islink(m) and not os.path.exists(m):' '        if os.path.islink(m) and not os.path.exists(m) and m not in seen:'

[ "$fail" = 0 ] && echo "ALL PASS" || echo "SOME FAILED"
exit "$fail"
