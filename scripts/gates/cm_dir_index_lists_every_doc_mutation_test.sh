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
#     original cases), R0..R12 (the round-1 review witnesses, adopted in shape)
#     and X1..X12 (forms added for the round-2 fixes).
#
#  2. CODE mutants. The gate and its link parser (scripts/lib/md_links.py) are
#     copied into a scratch layout, one line is changed per mutant, and the
#     whole condition suite is re-run against the copy. Every mutant MUST make at
#     least one case fail (killed). CM1..CM7 are the round-1 reviewer mutants
#     re-expressed against the new code; CM8..CM16 cover the round-2 additions,
#     and the CMnb variants repeat a parser mutant with the reader's self-test
#     neutralised, so a condition case (not only the BLIND needle) must kill it.
#     A surviving mutant means a case is missing: the test then FAILS.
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
    echo "PASS $id killed ($(grep -c '^FAIL' "$m/log") case(s) failed)"
  fi
}
mutate CM1  lib  'MUT:dirlink'        'pass  # MUT:dirlink disabled'
mutate CM2  gate 'MUT:members-filter' "if name.lower().startswith('m'): continue  # MUT:members-filter"
mutate CM3  gate 'MUT:blind-cond'     'if False:  # MUT:blind-cond'
mutate CM4  lib  'MUT:dotslash'       'found = [m.group(1) for m in _INLINE.finditer(text) if not m.group(1).startswith("./")]  # MUT:dotslash'
mutate CM5  gate 'MUT:claim-discovery' 'dirnames[:] = dirnames if dp == docs else []  # MUT:claim-discovery'
mutate CM6  gate 'MUT:verdict-label'  'v = "PASS"  # MUT:verdict-label'
mutate CM7  gate 'MUT:exit-code'      'code = 0  # MUT:exit-code'
mutate CM8  lib  'MUT:fence'          'if False:  # MUT:fence'
mutate CM9  lib  'MUT:comment'        'pass  # MUT:comment'
mutate CM10 lib  'MUT:pct'            't = t  # MUT:pct'
mutate CM11 gate 'MUT:recursive'      'dirnames[:] = []  # MUT:recursive'
mutate CM12 gate 'MUT:arity'          ':  # MUT:arity'
mutate CM13 lib  'MUT:refdef'         'pass  # MUT:refdef'
mutate CM14 gate 'MUT:subtree-walk'   'pass  # MUT:subtree-walk'
mutate CM15 gate 'MUT:claim-anchor'   'CLAIM = re.compile(r"Index of every Markdown document under")  # MUT:claim-anchor'
mutate CM16 gate 'MUT:claim-carrier'  'if CLAIM.search(text): claiming.append(p)  # MUT:claim-carrier'
# the same parser mutants with the reader's self-test neutralised: each must
# still be killed by a condition case (the self-test is a second line, not the only one)
mutate CM4b  lib 'MUT:dotslash' 'found = [m.group(1) for m in _INLINE.finditer(text) if not m.group(1).startswith("./")]  # MUT:dotslash' noselftest
mutate CM8b  lib 'MUT:fence'    'if False:  # MUT:fence' noselftest
mutate CM9b  lib 'MUT:comment'  'pass  # MUT:comment' noselftest
mutate CM10b lib 'MUT:pct'      't = t  # MUT:pct' noselftest
mutate CM13b lib 'MUT:refdef'   'pass  # MUT:refdef' noselftest

[ "$fail" = 0 ] && echo "ALL PASS" || echo "SOME FAILED"
exit "$fail"
