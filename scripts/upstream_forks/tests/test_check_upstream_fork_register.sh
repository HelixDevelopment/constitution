#!/usr/bin/env bash
# test_check_upstream_fork_register.sh -- hermetic test of scripts/upstream_forks/check_upstream_fork_register.py
#
# Purpose
#   Builds a throw-away git repository with a fixture anchor (a §11.4.305 block whose clause (F) has the
#   same grammar as the real one), a fixture item database, a fixture register with its citation
#   manifest, a licence source and a fixture TSV, then runs the checker with --offline on the golden
#   fixture and on one mutant per defect class. Every mutant must be caught with the right exit code;
#   the golden fixture must give PASS-OFFLINE (exit 3, never 0, because upstream reachability is not
#   checked offline). The cases include the round-1 reviewer's fabricated-row mutant, the round-5 anchor
#   shape, the round-2 reviewer's data mutants D1-D12 and code-mutant targets C1-C12, and the round-3
#   reviewer's code mutants K1-K21 and data mutants N3-N14 (one case per behaviour each mutant removes;
#   see the K- and N-numbered case names). Round 4 adds the whole-token citation class: every
#   ';'-separated Evidence item, every repository path in prose, every relative link and every TSV
#   evidence path must resolve, and every cited file is hashed by the citation manifest.
# Usage
#   bash scripts/upstream_forks/tests/test_check_upstream_fork_register.sh
# Outputs
#   one "ok"/"FAIL" line per case on stdout, then a summary line.
# Exit
#   0 every case passed; 1 at least one case failed; 2 setup failed.
# Side-effects
#   creates a scratch directory under ${TMPDIR:-/tmp} and removes it on exit; no network.
# Dependencies
#   bash, git, python3 (standard library, sqlite3 module)
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd) || exit 2
CHECKER="${CHECKER_UNDER_TEST:-${HERE}/../check_upstream_fork_register.py}"
[ -f "${CHECKER}" ] || { echo "checker not found: ${CHECKER}" >&2; exit 2; }
W=$(mktemp -d "${TMPDIR:-/tmp}/tp_register_test_XXXXXX") || exit 2
trap 'rm -rf -- "${W:?}"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

# ---- golden fixture -------------------------------------------------------------------------------
G="${W:?}/golden"
mkdir -p "${G}" || exit 2
python3 -I - "${G}" <<'PY' || exit 2
import hashlib, os, sqlite3, sys
g = sys.argv[1]
def w(rel, text):
    p = os.path.join(g, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    open(p, "w").write(text)
def h(text):
    return hashlib.sha256(text.encode()).hexdigest()
F = ("**(F) Vocabularies.** Lifecycle state of a fork-register row: `forked` / `fork-pinned` / `upstream-pr-open` "
     "/ `returned-to-mainstream` / `security-private`; every state is reachable; the terminal state is "
     "`returned-to-mainstream` (an `operator-*` note). Contribution channel: `fork-pull-request` (a pull request) / "
     "`review-ref`. Contribution state, as read back: `open` / `merged` / `unreadable` (`unreadable` is never `merged`). "
     "Return trigger: `upstream-main-contains-fix` / `mainstream-release-contains-fix`. Return basis: "
     "`our-change-merged` / `fixed-upstream-differently`. Fork-register row fields, at minimum: dependency name, "
     "upstream URL, contribution channel, tracked item id, upstream issue, pull-request, review or patch URL "
     "(or `prepared`), lifecycle state, contribution state with its read-back time, return trigger, return basis, "
     "and the evidence path with its sha256 for clauses (B)(7) and (D)(3).")
w("Constitution.md", "# Fixture constitution\n\n### §11.4.304 — previous anchor\n\ntext\n\n"
  "### §11.4.305 — fixture anchor\n\n**(A) Rule.** text\n\n" + F + "\n\n**(G) Next.** text\n\n### §11.4.306 — next\n")
ev = "evidence line one\nevidence line two\nevidence line three\n"
tool = "#!/bin/sh\necho tool\n"
note = "# note\n\nline\n"
lic = ("2026-12-07T00:00:00Z\n"
       "example/one\tmeta=false\tfalse\tmain\tMIT\tlicense_file=LICENSE\tabc\tMIT\tfirst_lines=MIT License\n"
       "example/two\tmeta=false\tfalse\tmain\tNOASSERTION\tlicense_file=LICENSE\tdef\tNOASSERTION\t"
       "first_lines=    Apache License   Version 2.0, January 2004\n")
w("docs/qa/fx/ev.txt", ev)
w("docs/qa/fx/tools/t.sh", tool)
w("docs/qa/fx/licences.tsv", lic)
prose = "prose evidence\n"
w("docs/qa/fx/prose.md", prose)
w("docs/qa/fx/SHA256SUMS", h(ev) + "  ev.txt\n" + h(tool) + "  tools/t.sh\n" + h(lic) + "  licences.tsv\n"
  + h(prose) + "  prose.md\n")
w("docs/findings/note.md", note)
w("docs/third_party/register.md",
  "# Register\n\n| Field | Value |\n| --- | --- |\n| Fork pins | 1 |\n| Licence sources | docs/qa/fx/licences.tsv |\n\n"
  "Prose cites `docs/qa/fx/prose.md` in the directory `docs/qa/fx/`; this file is "
  "`docs/third_party/register.md` (see [the note](../findings/note.md)).\n\n"
  "| ID | Item | Reproduction | Investigation | Upstream | Evidence | Licence |\n|---|---|---|---|---|---|---|\n"
  "| TP-01 | FIX-1 | reproduced-live (surface host-only) | root-cause-unconfirmed | github.com/example/one | "
  "docs/qa/fx/ev.txt; docs/findings/note.md:1-2; docs/qa/fx/tools/t.sh | MIT |\n"
  "| TP-02 | FIX-2 | UNSET | UNSET | github.com/example/two | docs/qa/fx/*.txt | Apache-2.0 (API reports NOASSERTION) |\n"
  "| TP-03 | FIX-3 | UNSET | UNSET | github.com/example/one | docs/findings/note.md | MIT |\n")
w("docs/third_party/register.sha256", "".join("%s  %s\n" % kv for kv in sorted([
    (h(ev), "docs/qa/fx/ev.txt"), (h("# note\n\n"), "docs/findings/note.md:1-2"),
    (h(tool), "docs/qa/fx/tools/t.sh"), (h(note), "docs/findings/note.md"),
    (h(lic), "docs/qa/fx/licences.tsv"), (h(prose), "docs/qa/fx/prose.md")], key=lambda kv: kv[1])))
w("docs/dependencies/forks.tsv",
  "# fixture fork register\n"
  "# field dependency = dependency name\n# field upstream_url = upstream URL\n"
  "# field contribution_channel = contribution channel\n# field item_id = tracked item id\n"
  "# field upstream_ref = upstream issue, pull-request, review or patch URL (or `prepared`)\n"
  "# field lifecycle_state = lifecycle state\n# field contribution_state = contribution state\n"
  "# field contribution_state_readback_at = its read-back time\n# field return_trigger = return trigger\n"
  "# field return_basis = return basis\n# field evidence_path = the evidence path\n"
  "# field evidence_sha256 = its sha256 for clauses (B)(7) and (D)(3)\n"
  "dependency\tupstream_url\tcontribution_channel\titem_id\tupstream_ref\tlifecycle_state\tcontribution_state\t"
  "contribution_state_readback_at\treturn_trigger\treturn_basis\tevidence_path\tevidence_sha256\n"
  "one\thttps://github.com/example/one\tfork-pull-request\tFIX-1\tprepared\tforked\t-\t-\t"
  "upstream-main-contains-fix\t-\tdocs/qa/fx/ev.txt\t" + h(ev) + "\n")
os.makedirs(os.path.join(g, "docs"), exist_ok=True)
c = sqlite3.connect(os.path.join(g, "docs/items.db"))
c.execute("create table items (atm_id text primary key, reproduction_state text, reproduction_surface text, "
          "investigation_state text, description text)")
b = "\n**Register row:** %s in `docs/third_party/register.md`\n"
c.executemany("insert into items values (?,?,?,?,?)", [
    ("FIX-1", "reproduced-live", "host-only", "root-cause-unconfirmed", "one" + b % "TP-01"),
    ("FIX-2", "UNSET", "", "UNSET", "two" + b % "TP-02"),
    ("FIX-3", "UNSET", "", "UNSET", "three" + b % "TP-03"),
    ("FIX-4", "UNSET", "", "UNSET", "four, bound to no row")])
c.commit()
PY
git -C "${G}" init -q && git -C "${G}" add -A || exit 2

pass=0; fail=0
run() { # run <dir> -> prints checker output to $W/out.txt, returns its exit code
  python3 -I "${CHECKER}" --repo "$1" --register docs/third_party/register.md --tsv docs/dependencies/forks.tsv \
    --db docs/items.db --offline > "${W:?}/out.txt" 2>&1
}
expect() { # expect <name> <want-exit> <dir> [needle]
  if [ -z "$3" ] || [ ! -d "$3/.git" ]; then # a mutant whose setup failed must never run against another tree
    echo "FAIL    $1 (mutant setup failed: no fixture directory)"; fail=$((fail + 1)); return
  fi
  run "$3"; local rc=$?
  # the needle counts only on a line that is not an "ok" line: a passing check prints the same text
  if [ "${rc}" -eq "$2" ] && { [ -z "${4:-}" ] || grep -v '^ok      ' "${W:?}/out.txt" | grep -qF -- "$4"; }; then
    echo "ok      $1 (exit ${rc})"; pass=$((pass + 1))
  else
    echo "FAIL    $1 (exit ${rc}, want $2${4:+, needle '$4'})"; sed 's/^/        | /' "${W:?}/out.txt"; fail=$((fail + 1))
  fi
}
mutant() { # mutant <name> <python statements on files in cwd> ; copies golden, applies, re-indexes
  local d="${W:?}/m_$1"
  cp -a "${G}" "${d}" || exit 2
  (cd "${d}" && python3 -I -c "$2") || exit 2
  git -C "${d}" add -A || exit 2
  echo "${d}"
}
sub() { printf 'p=%s;s=open(p).read();assert s.count(%s)>=1,"needle";open(p,"w").write(s.replace(%s,%s,1));' "$1" "$2" "$2" "$3"; }
R="'docs/third_party/register.md'"
T="'docs/dependencies/forks.tsv'"
regen() { # regen <dir>: rewrite the citation manifest from the current cited content (the producer's tool)
  python3 -I "${CHECKER}" --repo "$1" --register docs/third_party/register.md --tsv docs/dependencies/forks.tsv \
    --db docs/items.db --offline --print-manifest > "${W:?}/manifest.new" || exit 2
  cp "${W:?}/manifest.new" "$1/docs/third_party/register.sha256" && git -C "$1" add -A || exit 2
}
sql() { printf 'import sqlite3;c=sqlite3.connect("docs/items.db");c.execute(%s);c.commit();' "$1"; }

# ---- cases ----------------------------------------------------------------------------------------
expect "golden fixture passes offline (3, never 0)" 3 "${G}" "VERDICT: PASS-OFFLINE"
expect "golden: path control ran" 3 "${G}" "CONTROL path-positive  got=True want=True ok"
expect "golden: anchor control ran" 3 "${G}" "CONTROL anchor"

d=$(mutant fabricated_row "$(sub "${R}" "'| TP-02 |'" "'| TP-99 | FAB-9 | UNSET | UNSET | github.com/zz-fab/zz-fabricated-needle-q9 | docs/qa/zz/fabricated.txt | MIT |\n| TP-02 |'")")
expect "reviewer mutant: fabricated row (item)" 1 "${d}" "FAB-9 NOT IN DATABASE"
expect "reviewer mutant: fabricated evidence path" 1 "${d}" "docs/qa/zz/fabricated.txt UNRESOLVED"

d=$(mutant bare_name "$(sub "${R}" "'docs/findings/note.md:1-2'" "'note.md'")")
expect "bare file name is not accepted" 1 "${d}" "bare file name"

d=$(mutant line_range "$(sub "${R}" "'note.md:1-2'" "'note.md:1-99'")")
expect "line range beyond the file" 1 "${d}" "beyond the file"

d=$(mutant sha_mismatch "open('docs/qa/fx/ev.txt','a').write('tampered\n')")
expect "evidence differs from its SHA256SUMS" 1 "${d}" "differs from docs/qa/fx/SHA256SUMS"

d=$(mutant untracked "pass")
git -C "${d}" rm -q --cached docs/findings/note.md || exit 2
expect "evidence file present but not tracked" 1 "${d}" "not a tracked file"

d=$(mutant state_mismatch "$(sub "${R}" "'| root-cause-unconfirmed |'" "'| root-cause-found-with-evidence |'")")
expect "C11 Investigation cell differs from the database" 1 "${d}" "Investigation cell"

d=$(mutant repro_mismatch "$(sub "${R}" "'| FIX-2 | UNSET |'" "'| FIX-2 | UNREPRODUCED |'")")
expect "C12 Reproduction cell differs from the database" 1 "${d}" "Reproduction cell"

d=$(mutant two_items "$(sub "${R}" "'| FIX-2 |'" "'| FIX-2 FIX-3 |'")")
expect "a row naming two items" 1 "${d}" "needs exactly 1"

d=$(mutant missing_field "$(sub "${T}" "'# field return_basis = return basis\n'" "''")")
expect "TSV column without a field line" 1 "${d}" "return_basis has a field line"

d=$(mutant unmapped_field "$(sub "'Constitution.md'" "'return basis, and'" "'return basis, licence, and'")")
expect "anchor field not mapped by the TSV" 1 "${d}" "unmapped words: licence"

d=$(mutant bad_vocab "$(sub "${T}" "'\tforked\t'" "'\tdetected\t'")")
expect "lifecycle value outside the anchor set" 1 "${d}" "lifecycle_state='detected'"

d=$(mutant security_private "$(sub "${T}" "'\tforked\t'" "'\tsecurity-private\t'")")
expect "security-private row in a public register" 1 "${d}" "security-private in a public register"

d=$(mutant tsv_sha "$(sub "${T}" "'\tdocs/qa/fx/ev.txt\t'" "'\tdocs/qa/fx/ev.txt\t0'")")
expect "TSV evidence sha256 wrong" 1 "${d}" "evidence sha256 matches the file"

d=$(mutant anchor_absent "$(sub "'Constitution.md'" "'### §11.4.305 —'" "'### §11.4.399 —'")")
expect "anchor absent, everything else clean: BLIND" 2 "${d}" "every other check passed"

d=$(mutant anchor_absent_fail "$(sub "'Constitution.md'" "'### §11.4.305 —'" "'### §11.4.399 —'")$(sub "${R}" "'note.md:1-2'" "'note.md:1-99'")")
expect "anchor absent and a local defect: FAIL, not BLIND" 1 "${d}" "beyond the file"

d=$(mutant vocab_grammar "$(sub "'Constitution.md'" "'\`open\` / \`merged\` / \`unreadable\`'" "'open, merged or unreadable'")")
expect "anchor vocabulary in an unknown grammar gives BLIND" 2 "${d}" "does not start with a \`token\` list"

d=$(mutant abandoned_r3 "$(sub "${T}" "'\tforked\t-\t'" "'\tforked\tabandoned-unreadable\t'")")
expect "value of a later anchor version refused by this anchor" 1 "${d}" "abandoned-unreadable"

d=$(mutant abandoned_r5 "$(sub "${T}" "'\tforked\t-\t'" "'\tforked\tabandoned-unreadable\t'")$(sub "'Constitution.md'" "'\`unreadable\` (\`unreadable\`'" "'\`unreadable\`; and as recorded by the project, never read back: \`superseded\` (a new one) and \`abandoned-unreadable\` (\`unreadable\`'")$(sub "'Constitution.md'" "'at minimum:'" "'at minimum (one row per fix; the rows share the dependency name):'")")
expect "second state group and labelled field list (round-5 shape) accepted" 3 "${d}" "contribution state=5"

d=$(mutant no_db "import os;os.remove('docs/items.db')")
expect "missing database gives BLIND" 2 "${d}" "database not found"

# ---- round-2 reviewer data mutants D1-D12 ----------------------------------------------------------
d=$(mutant d1_swap "$(sub "${R}" "'| TP-02 | FIX-2 |'" "'| TP-02 | FIX-3 |'")$(sub "${R}" "'| TP-03 | FIX-3 |'" "'| TP-03 | FIX-2 |'")")
expect "D1 two rows swap their items" 1 "${d}" "is bound to TP-03"

d=$(mutant d2_other_item "$(sub "${R}" "'| TP-03 | FIX-3 |'" "'| TP-03 | FIX-4 |'")")
expect "D2 a row names an item bound to no row" 1 "${d}" "FIX-4 names no register row"

d=$(mutant d3_surface "$(sub "${R}" "'(surface host-only)'" "'(surface live-target)'")")
expect "D3 Reproduction surface differs from the database" 1 "${d}" "Reproduction cell"

d=$(mutant d4_tool "open('docs/qa/fx/tools/t.sh','a').write('echo extra\n')")
expect "D4 a cited file in a subdirectory changed" 1 "${d}" "docs/qa/fx/tools/t.sh sha256 differs from the citation manifest"

d=$(mutant d5_tamper_drop "open('docs/qa/fx/ev.txt','a').write('tampered\n');$(sub "'docs/qa/fx/SHA256SUMS'" "'  ev.txt\n'" "'  ev.old\n'")")
expect "D5 file tampered and its SHA256SUMS line dropped" 1 "${d}" "docs/qa/fx/ev.txt sha256 differs from the citation manifest"

d=$(mutant d6_tsv_row "s=open('docs/dependencies/forks.tsv').read();l=s.rstrip('\n').split('\n')[-1];open('docs/dependencies/forks.tsv','a').write(l.replace('\tFIX-1\t','\tFIX-2\t').replace('\tforked\t','\tfork-pinned\t')+'\n')")
expect "D6 a TSV row the register does not declare" 1 "${d}" "declares 1 fork pins, the TSV has 2"

d=$(mutant d7_row_deleted "s=open('docs/third_party/register.md').read();open('docs/third_party/register.md','w').write(''.join(x for x in s.splitlines(True) if not x.startswith('| TP-03 |')))")
expect "D7 a register row deleted" 1 "${d}" "TP-03 is missing"

d=$(mutant d8_range_moved "$(sub "${R}" "'note.md:1-2'" "'note.md:1-1'")")
expect "D8 a cited line range moved" 1 "${d}" "docs/findings/note.md:1-1 has no citation manifest entry"

d=$(mutant d9_licence "$(sub "${R}" "'| Apache-2.0 (API reports NOASSERTION) |'" "'| GPL-3.0 |'")")
expect "D9 licence cell differs from the licence source" 1 "${d}" "licence 'GPL-3.0'"

d=$(mutant d10_reversed "$(sub "${R}" "'note.md:1-2'" "'note.md:2-1'")")
expect "D10 a reversed line range" 1 "${d}" "start after end"

d=$(mutant d11_glob_none "$(sub "${R}" "'docs/qa/fx/*.txt'" "'docs/qa/fx/zz_fab*.txt'")")
expect "D11 a glob that matches no file (C3)" 1 "${d}" "glob matches no tracked file"

d=$(mutant d12_dotdot "$(sub "${R}" "'docs/qa/fx/ev.txt;'" "'docs/qa/zz_fab/../fx/ev.txt;'")")
expect "D12 a path with a dot-dot segment" 1 "${d}" "not a normalised path"

# ---- round-2 reviewer code-mutant targets C1-C10 ----------------------------------------------------
d=$(mutant c1_shared "$(sub "${R}" "'| TP-03 | FIX-3 |'" "'| TP-03 | FIX-1 |'")")
expect "C1 two rows share one item" 1 "${d}" "not shared with another row"

d=$(mutant c2_dup_tp "$(sub "${R}" "'| TP-03 |'" "'| TP-02 |'")")
expect "C2 a duplicate row id" 1 "${d}" "TP-02 id unique"

d=$(mutant c4_tsv_item "$(sub "${T}" "'\tFIX-1\t'" "'\tFIX-9\t'")")
expect "C4 a TSV item that is not in the database" 1 "${d}" "item FIX-9 in database"

d=$(mutant c4b_tsv_unbound_item "$(sub "${T}" "'\tFIX-1\t'" "'\tFIX-4\t'")")
expect "C4b a TSV item in the database but bound to no register row" 1 "${d}" "item FIX-4 is an item of a register row"

d=$(mutant c5_ghost_field "$(sub "${T}" "'# field dependency = dependency name\n'" "'# field dependency = dependency name\n# field ghost = upstream URL\n'")")
expect "C5 a field line naming no header column" 1 "${d}" "field line ghost names a header column"

d=$(mutant c6_lifecycle_dash "$(sub "${T}" "'\tforked\t'" "'\t-\t'")")
expect "C6 an empty lifecycle state" 1 "${d}" "lifecycle_state='-'"

d=$(mutant c7_path_needle "import os;os.makedirs('docs/findings',exist_ok=True);open('docs/findings/zz-fabricated-needle-q9.md','w').write('x\n')")
expect "C7 path-negative control sees a planted needle: BLIND" 2 "${d}" "CONTROL path-negative"

d=$(mutant c8_db_needle "$(sql "\"insert into items values ('ZZQ-999999','UNSET','','UNSET','x')\"")")
expect "C8 db-negative control sees a planted needle: BLIND" 2 "${d}" "CONTROL db-negative"

d=$(mutant c9_tsv_dup_col "$(sub "${T}" "'dependency\tupstream_url\t'" "'dependency\tdependency\t'")")
expect "C9 a duplicate TSV header column" 1 "${d}" "TSV header columns are unique"

d=$(mutant c10_cells "$(sub "${R}" "'| github.com/example/one | docs/findings/note.md | MIT |'" "'| github.com/example/one | docs/findings/note.md | MIT | extra |'")")
expect "C10 a register row with an extra cell" 1 "${d}" "has 8 cells, header has 7"

# ---- further classes -------------------------------------------------------------------------------
d=$(mutant manifest_stale "open('docs/third_party/register.sha256','a').write('0'*64+'  docs/qa/fx/old.txt\n')")
expect "a manifest entry no row cites" 1 "${d}" "docs/qa/fx/old.txt is not cited"

d=$(mutant manifest_dup "s=open('docs/third_party/register.sha256').read();open('docs/third_party/register.sha256','a').write(s.splitlines(True)[0])")
expect "a duplicate manifest entry" 1 "${d}" "listed more than once"

d=$(mutant manifest_absent "import os;os.remove('docs/third_party/register.sha256')")
expect "no citation manifest" 1 "${d}" "citation manifest not found"

d=$(mutant licence_unknown_repo "$(sub "${R}" "'github.com/example/one | docs/findings/note.md |'" "'github.com/example/three | docs/findings/note.md |'")")
expect "a row whose upstream has no licence source" 1 "${d}" "no licence source names example/three"

d=$(mutant fork_pins_undeclared "$(sub "${R}" "'| Fork pins | 1 |\n'" "''")")
expect "register does not declare its fork-pin count" 1 "${d}" "does not declare 'Fork pins'"

d=$(mutant dup_header "$(sub "${R}" "'| TP-03 |'" "'| ID | Item |\n| TP-03 |'")")
expect "a second register table header" 1 "${d}" "register table header appears 2 times"

d=$(mutant approx_range "$(sub "${R}" "'note.md:1-2'" "'note.md:~1-2'")")
expect "an approximate line range" 1 "${d}" "not a normalised path"

# ---- round-3 reviewer code mutants K1-K21 (one case per behaviour; K3, K6, K9, K14, K17, K22 were caught) --
d=$(mutant k1_other_register "$(sql "\"update items set description=description||char(10)||'**Register row:** TP-07 in docs/other/register.md' where atm_id='FIX-3'\"")")
expect "K1 a binding to another register is not a binding to this one" 3 "${d}" "VERDICT: PASS-OFFLINE"

d=$(mutant k2_two_items_one_row "$(sql "\"update items set description='four'||char(10)||'**Register row:** TP-03 in docs/third_party/register.md' where atm_id='FIX-4'\"")")
expect "K2 two items bound to one row" 1 "${d}" "TP-03 is bound by exactly one item"

d=$(mutant k4_noassertion_mit "$(sub "'docs/qa/fx/licences.tsv'" "'first_lines=    Apache License   Version 2.0, January 2004'" "'first_lines=MIT License'")")
expect "K4 NOASSERTION classified from the LICENSE text (MIT, not Apache-2.0)" 1 "${d}" "licence 'Apache-2.0' == licence source 'MIT' for example/two"

d=$(mutant k4b_noassertion_unknown "$(sub "'docs/qa/fx/licences.tsv'" "'first_lines=    Apache License   Version 2.0, January 2004'" "'first_lines=Some Other Licence'")")
expect "K4b NOASSERTION with an unrecognised LICENSE text is UNKNOWN" 1 "${d}" "licence source 'UNKNOWN' for example/two"

d=$(mutant k5_sources_disagree "open('docs/qa/fx/licences2.txt','w').write('example/one x license=Apache-2.0\n');$(sub "${R}" "'| Licence sources | docs/qa/fx/licences.tsv |'" "'| Licence sources | docs/qa/fx/licences.tsv; docs/qa/fx/licences2.txt |'")")
expect "K5 two licence sources disagree" 1 "${d}" "licence sources disagree on example/one"

d=$(mutant k7_range_end_plus_one "$(sub "${R}" "'note.md:1-2'" "'note.md:1-4'")")
expect "K7 a range ending one line past the end" 1 "${d}" "line 4 is beyond the file's 3 lines"

d=$(mutant k8_manifest_untracked "pass")
git -C "${d}" rm -q --cached docs/third_party/register.sha256 || exit 2
expect "K8 an untracked citation manifest" 1 "${d}" "citation manifest docs/third_party/register.sha256 is tracked"

d=$(mutant k10_line_zero "$(sub "${R}" "'note.md:1-2'" "'note.md:0-1'")")
expect "K10 a range starting at line 0" 1 "${d}" "line range starts before line 1"

d=$(mutant k11_manifest_garbage "open('docs/third_party/register.sha256','a').write('not a manifest line\n')")
expect "K11 a malformed manifest line" 1 "${d}" "is not '<sha256>  <token>'"

d=$(mutant k12_dup_field_line "$(sub "${T}" "'# field dependency = dependency name\n'" "'# field dependency = dependency name\n# field dependency = dependency name\n'")")
expect "K12 a duplicate TSV field line" 1 "${d}" "TSV field line for dependency is unique"

d=$(mutant k13_single_member "$(sub "'Constitution.md'" "'\`our-change-merged\` / \`fixed-upstream-differently\`'" "'\`our-change-merged\`'")")
expect "K13 a one-member anchor vocabulary gives BLIND" 2 "${d}" "parsed to"

d=$(mutant k13b_dup_member "$(sub "'Constitution.md'" "'\`our-change-merged\` / \`fixed-upstream-differently\`'" "'\`our-change-merged\` / \`our-change-merged\`'")")
expect "K13b a duplicated anchor vocabulary member gives BLIND" 2 "${d}" "parsed to"

d=$(mutant k15_tsv_glob_many "$(sub "${T}" "'\tdocs/qa/fx/ev.txt\t'" "'\tdocs/qa/fx/*\t'")")
expect "K15 a TSV evidence glob matching many files" 1 "${d}" "TSV row 1 evidence docs/qa/fx/* UNRESOLVED"

d=$(mutant k15b_tsv_glob_one "$(sub "${T}" "'\tdocs/qa/fx/ev.txt\t'" "'\tdocs/qa/fx/e*.txt\t'")")
expect "K15b a TSV evidence glob matching one file" 1 "${d}" "TSV row 1 evidence docs/qa/fx/e*.txt UNRESOLVED"

d=$(mutant k16_no_github "$(sub "${R}" "'| github.com/example/one | docs/findings/note.md |'" "'| gitlab.com/example/one | docs/findings/note.md |'")")
expect "K16 a row whose upstream is not on github.com" 1 "${d}" "TP-03 names no github.com upstream"

d=$(mutant k18_no_sources "$(sub "${R}" "'| Licence sources | docs/qa/fx/licences.tsv |\n'" "''")")
expect "K18 register does not declare its licence sources" 1 "${d}" "does not declare 'Licence sources'"

d=$(mutant k19_source_range "$(sub "${R}" "'| Licence sources | docs/qa/fx/licences.tsv |'" "'| Licence sources | docs/qa/fx/licences.tsv:1-3 |'")")
expect "K19 a licence source given as a line range" 1 "${d}" "licence source docs/qa/fx/licences.tsv:1-3 UNRESOLVED"
expect "K19b a ranged licence source is not read as a source" 1 "${d}" "no licence source names example/one"

d=$(mutant k20_tamper_sub_regen "open('docs/qa/fx/tools/t.sh','a').write('echo extra\n')")
regen "${d}"
expect "K20 a subdirectory file tampered and the manifest regenerated (ancestor SHA256SUMS)" 1 "${d}" "docs/qa/fx/tools/t.sh sha256 differs from docs/qa/fx/SHA256SUMS"

d=$(mutant k21_missing "pass")
rm -f -- "${d:?}/docs/findings/note.md"
expect "K21 a tracked file missing from the work tree" 1 "${d}" "tracked but missing"

# ---- round-3 reviewer data mutants N3-N14 and the whole-token citation class (round 4) -------------
d=$(mutant n11_log "$(sub "${R}" "'docs/qa/fx/ev.txt;'" "'docs/qa/fx/ev.txt; docs/qa/fx/zz_fab.log;'")")
expect "N11 a fabricated .log evidence token" 1 "${d}" "evidence docs/qa/fx/zz_fab.log UNRESOLVED"

d=$(mutant n11b_csv "$(sub "${R}" "'docs/qa/fx/ev.txt;'" "'docs/qa/fx/ev.txt; docs/qa/fx/zz_fab.csv;'")")
expect "N11b a fabricated .csv evidence token" 1 "${d}" "evidence docs/qa/fx/zz_fab.csv UNRESOLVED"

d=$(mutant n12_extended "$(sub "${R}" "'docs/qa/fx/ev.txt;'" "'docs/qa/fx/ev.txt.round4;'")")
expect "N12 a fabricated name extending a real file's name" 1 "${d}" "evidence docs/qa/fx/ev.txt.round4 UNRESOLVED"

d=$(mutant n12b_prose_item "$(sub "${R}" "'docs/qa/fx/ev.txt;'" "'docs/qa/fx/ev.txt; see the log above;'")")
expect "N12b free text in an Evidence cell" 1 "${d}" "evidence see the log above UNRESOLVED"

d=$(mutant n12c_empty_item "$(sub "${R}" "'docs/qa/fx/ev.txt;'" "'docs/qa/fx/ev.txt;;'")")
expect "N12c an empty Evidence item" 1 "${d}" "Evidence cell has an empty item"

d=$(mutant n6b_drop_sums_regen "open('docs/qa/fx/ev.txt','a').write('tampered\n');$(sub "'docs/qa/fx/SHA256SUMS'" "'  ev.txt\n'" "'  ev.old\n'")")
regen "${d}"
expect "N6b tamper + drop its SHA256SUMS line + regenerate the manifest" 1 "${d}" "docs/qa/fx/ev.txt is not listed by docs/qa/fx/SHA256SUMS"

d=$(mutant n6c_dotslash_regen "open('docs/qa/fx/ev.txt','a').write('tampered\n');$(sub "'docs/qa/fx/SHA256SUMS'" "'  ev.txt\n'" "'  ./ev.txt\n'")")
regen "${d}"
expect "N6c tamper + './name' SHA256SUMS line + regenerate the manifest" 1 "${d}" "docs/qa/fx/ev.txt sha256 differs from docs/qa/fx/SHA256SUMS"

d=$(mutant n6d_star_regen "open('docs/qa/fx/ev.txt','a').write('tampered\n');$(sub "'docs/qa/fx/SHA256SUMS'" "'  ev.txt\n'" "' *ev.txt\n'")")
regen "${d}"
expect "N6d tamper + '*name' (binary-mode) SHA256SUMS line + regenerate" 1 "${d}" "docs/qa/fx/ev.txt sha256 differs from docs/qa/fx/SHA256SUMS"

d=$(mutant n3b_tsv_upstream "$(sub "${T}" "'\thttps://github.com/example/one\t'" "'\thttps://github.com/zz-fab/one\t'")")
expect "N3b a TSV upstream_url that is not its register row's upstream" 1 "${d}" "upstream_url 'https://github.com/zz-fab/one'"

d=$(mutant n3c_tsv_uncited "import hashlib;open('docs/qa/fx/fork.dat','w').write('fork\n');h=hashlib.sha256(b'fork\n').hexdigest();open('docs/qa/fx/SHA256SUMS','a').write(h+'  fork.dat\n');s=open('docs/dependencies/forks.tsv').read();i=s.rindex('docs/qa/fx/ev.txt');open('docs/dependencies/forks.tsv','w').write(s[:i]+'docs/qa/fx/fork.dat\t'+h+'\n')")
expect "N3c a TSV evidence file without a citation manifest entry" 1 "${d}" "docs/qa/fx/fork.dat has no citation manifest entry"

d=$(mutant n5b_pins_leading_zero "$(sub "${R}" "'| Fork pins | 1 |'" "'| Fork pins | 01 |'")")
expect "N5b a fork-pin count with a leading zero" 1 "${d}" "without leading zeros"

d=$(mutant n9_dual_licence "$(sub "${R}" "'| docs/findings/note.md | MIT |'" "'| docs/findings/note.md | MIT OR GPL-3.0 |'")")
expect "N9 a licence cell adding a second licence" 1 "${d}" "licence 'MIT OR GPL-3.0'"

d=$(mutant n14_prose_tamper "open('docs/qa/fx/prose.md','a').write('tampered\n');$(sub "'docs/qa/fx/SHA256SUMS'" "'  prose.md\n'" "'  prose.old\n'")")
expect "N14 a file cited only in prose changed" 1 "${d}" "docs/qa/fx/prose.md sha256 differs from the citation manifest"

d=$(mutant n14b_prose_fabricated "$(sub "${R}" "'Prose cites'" "'Prose also cites \`docs/qa/zz/fab.txt\`. Prose cites'")")
expect "N14b a fabricated path in prose" 1 "${d}" "prose citation docs/qa/zz/fab.txt UNRESOLVED"

d=$(mutant n14c_prose_bare "$(sub "${R}" "'Prose cites'" "'Prose names \`prose.md\`. Prose cites'")")
expect "N14c a bare file name in prose" 1 "${d}" "bare file name in prose: prose.md"

d=$(mutant n14d_prose_dir "$(sub "${R}" "'in the directory \`docs/qa/fx/\`'" "'in the directory \`docs/qa/zz/\`'")")
expect "N14d a fabricated directory in prose" 1 "${d}" "prose directory docs/qa/zz/ is not a tracked directory"

d=$(mutant n14e_link "$(sub "${R}" "'(../findings/note.md)'" "'(../findings/zz_fab.md)'")")
expect "N14e a relative link to no tracked file" 1 "${d}" "link ../findings/zz_fab.md does not resolve"

d=$(mutant n14f_unbackticked "$(sub "${R}" "'Prose cites'" "'See docs/qa/zz/fab2.txt. Prose cites'")")
expect "N14f a fabricated path in prose without backticks" 1 "${d}" "prose citation docs/qa/zz/fab2.txt UNRESOLVED"

d=$(mutant n15_second_upstream "$(sub "${R}" "'| github.com/example/one | docs/findings/note.md |'" "'| github.com/example/one, github.com/zz-fab/two | docs/findings/note.md |'")")
expect "N15 a second fabricated upstream in a row" 1 "${d}" "no licence source names zz-fab/two"

d=$(mutant r4_empty_licence_source "$(sub "${R}" "'| Licence sources | docs/qa/fx/licences.tsv |'" "'| Licence sources | docs/qa/fx/licences.tsv; |'")")
expect "R4a an empty item in 'Licence sources'" 1 "${d}" "'Licence sources' has an empty item"

d=$(mutant r4_prose_cites_sums "$(sub "${R}" "'Prose cites'" "'Prose lists \`docs/qa/fx/SHA256SUMS\`. Prose cites'")")
regen "${d}"
expect "R4b a SHA256SUMS cited in prose is hashed, not checked against itself (golden-FALSE)" 3 "${d}"

echo "SUMMARY: ${pass} passed, ${fail} failed"
[ "${fail}" -eq 0 ]
