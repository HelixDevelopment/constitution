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
     "upstream URL, fork URL, contribution channel, tracked item id, upstream issue, pull-request, review or patch URL "
     "(or `prepared`), lifecycle state, contribution state with its read-back time, return trigger, return basis, "
     "and the evidence path with its sha256 for clauses (B)(7) and (D)(3).")
w("Constitution.md", "# Fixture constitution\n\n### §11.4.304 — previous anchor\n\ntext\n\n"
  "### §11.4.305 — fixture anchor\n\n**(A) Rule.** text\n\n" + F + "\n\n**(G) Next.** text\n\n### §11.4.306 — next\n")
ev = "evidence line one\nfork https://github.com/example/one-fork\nevidence line three\n"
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
  "# Register\n\n| Field | Value |\n| --- | --- |\n| Fork pins | 1 |\n| Licence sources | docs/qa/fx/licences.tsv |\n"
  "| External names | cmd/main.go:12 |\n\n"
  "Prose cites `docs/qa/fx/prose.md` in the directory `docs/qa/fx/`; this file is "
  "`docs/third_party/register.md` (see [the note](../findings/note.md)). Upstream file cmd/main.go:12 "
  "is outside this repository; the TSV is `docs/dependencies/forks.tsv` ([top](#register)).\n\n"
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
  "# field dependency = dependency name\n# field upstream_url = upstream URL\n# field fork_url = fork URL\n"
  "# field contribution_channel = contribution channel\n# field item_id = tracked item id\n"
  "# field upstream_ref = upstream issue, pull-request, review or patch URL (or `prepared`)\n"
  "# field lifecycle_state = lifecycle state\n# field contribution_state = contribution state\n"
  "# field contribution_state_readback_at = its read-back time\n# field return_trigger = return trigger\n"
  "# field return_basis = return basis\n# field evidence_path = the evidence path\n"
  "# field evidence_sha256 = its sha256 for clauses (B)(7) and (D)(3)\n"
  "dependency\tupstream_url\tfork_url\tcontribution_channel\titem_id\tupstream_ref\tlifecycle_state\tcontribution_state\t"
  "contribution_state_readback_at\treturn_trigger\treturn_basis\tevidence_path\tevidence_sha256\n"
  "one\thttps://github.com/example/one\thttps://github.com/example/one-fork\tfork-pull-request\tFIX-1\tprepared\tforked\t-\t-\t"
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

# ---- round 5 (structural): every table line, link, path and GitHub URL is recognised or refused ------------
# A: a fabricated register row must never be skipped (reviewer round-4 P1-P3 plus the shapes of the same class)
FABROW="| FAB-9 | UNSET | UNSET | github.com/zz-fab/zz-fabricated | docs/findings/note.md | GPL-3.0 |"
d=$(mutant p1_row_id_suffix "$(sub "${R}" "'| TP-03 |'" "'| TP-10a ${FABROW}\n| TP-03 |'")")
expect "P1 a row with id 'TP-10a' is refused, never skipped" 1 "${d}" "is not a header, separator or recognised TP row"
d=$(mutant p2_row_id_bold "$(sub "${R}" "'| TP-03 |'" "'| **TP-10** ${FABROW}\n| TP-03 |'")")
expect "P2 a row with id '**TP-10**' is refused" 1 "${d}" "is not a header, separator or recognised TP row"
d=$(mutant p3_row_id_nbhyphen "$(sub "${R}" "'| TP-03 |'" "'| TP‑10 ${FABROW}\n| TP-03 |'")")
expect "P3 a row with id 'TP' U+2011 '10' is refused" 1 "${d}" "is not a header, separator or recognised TP row"
d=$(mutant a_row_no_pipe "$(sub "${R}" "'docs/findings/note.md | MIT |\n'" "'docs/findings/note.md | MIT |\nTP-10 ${FABROW}\n'")")
expect "A a table continuation line without a leading pipe is refused" 1 "${d}" "is not a header, separator or recognised TP row"
d=$(mutant a_row_after_blank "$(sub "${R}" "'docs/findings/note.md | MIT |\n'" "'docs/findings/note.md | MIT |\n\n| TP-10 ${FABROW}\n'")")
expect "A a TP row after the table's end is refused" 1 "${d}" "outside the register table"
d=$(mutant a_row_in_meta "$(sub "${R}" "'| Fork pins | 1 |'" "'| Fork pins | 1 |\n| TP-10 | x |'")")
expect "A a TP row inside another table is refused" 1 "${d}" "outside the register table"
d=$(mutant a_html_row "$(sub "${R}" "'Prose cites'" "'<table><tr><td>TP-10</td></tr></table>\n\nProse cites'")")
expect "A HTML table markup is refused (not parsed)" 1 "${d}" "holds HTML markup"
d=$(mutant a_zero_width "$(sub "${R}" "'Prose cites'" "'Prose​ cites'")")
expect "A an invisible character in the register is refused" 1 "${d}" "look-alike or invisible character U+200B"
d=$(mutant a_slash_lookalike "$(sub "${R}" "'Prose cites'" "'See docs∕qa∕zz.txt. Prose cites'")")
expect "A a look-alike slash in the register is refused" 1 "${d}" "look-alike or invisible character U+2215"
# D and K: prose shapes (reviewer round-4 P4-P9)
d=$(mutant p4_bold_path "$(sub "${R}" "'Prose cites'" "'The log is **docs/qa/zz/fab4.txt**. Prose cites'")")
expect "P4 a fabricated path in bold" 1 "${d}" "prose citation docs/qa/zz/fab4.txt UNRESOLVED"
d=$(mutant p5_dot_slash "$(sub "${R}" "'Prose cites'" "'The log is ./docs/qa/fx/zz_fab5.txt here. Prose cites'")")
expect "P5 a fabricated './' path" 1 "${d}" "does not resolve to a tracked file or directory"
d=$(mutant p6_untracked_top "$(sub "${R}" "'Prose cites'" "'The log is zzevidence/third_party/zz_fab6.txt here. Prose cites'")")
expect "P6 a path under an untracked top-level directory" 1 "${d}" "is not a tracked path, a URL"
d=$(mutant p6b_owner_name "$(sub "${R}" "'Prose cites'" "'Upstream zz-fab/undeclared is named. Prose cites'")")
expect "P6b an undeclared owner/name token" 1 "${d}" "is not a tracked path, a URL"
d=$(mutant p7_input_range "$(sub "${R}" "'Prose cites'" "'The pin is at docs/dependencies/forks.tsv:900-999 here. Prose cites'")")
expect "P7 the TSV (an input) cited with a line range" 1 "${d}" "cannot be bound to a range"
d=$(mutant p7b_self_range "$(sub "${R}" "'Prose cites'" "'See docs/third_party/register.md:1-2 for it. Prose cites'")")
expect "P7b the register itself cited with a line range" 1 "${d}" "cannot be bound to a range"
d=$(mutant p8_refdef_missing "$(sub "${R}" "'Prose cites'" "'See [the log][zzlog].\n\n[zzlog]: ../qa/zz_fab8.md\n\nProse cites'")")
expect "P8 a reference-style link to a missing file" 1 "${d}" "link ../qa/zz_fab8.md does not resolve"
d=$(mutant p8b_ref_undefined "$(sub "${R}" "'Prose cites'" "'See [the log][zznolabel]. Prose cites'")")
expect "P8b a reference link whose label is not defined" 1 "${d}" "has no definition"
d=$(mutant p9_titled_link "$(sub "${R}" "'Prose cites'" "'See [the log](../qa/zz_fab9.md \"run log\"). Prose cites'")")
expect "P9 an inline link with a title to a missing file" 1 "${d}" "link ../qa/zz_fab9.md does not resolve"
d=$(mutant p9b_unparsed_link "$(sub "${R}" "'Prose cites'" "'See [the log](../qa/zz fab.md). Prose cites'")")
expect "P9b a link that is not parsable" 1 "${d}" "is not a parsable markdown link"
d=$(mutant p9c_fragment "$(sub "${R}" "'([top](#register))'" "'([top](#zz-no-such-heading))'")")
expect "P9c a fragment link to no heading" 1 "${d}" "names no heading of the register"
d=$(mutant e_extname_unused "$(sub "${R}" "'| External names | cmd/main.go:12 |'" "'| External names | cmd/main.go:12; zz/unused |'")")
expect "an External names entry used nowhere" 1 "${d}" "external name zz/unused is not used"
d=$(mutant e_extname_tracked "$(sub "${R}" "'| External names | cmd/main.go:12 |'" "'| External names | cmd/main.go:12; docs/qa/zz/fab.txt |'")$(sub "${R}" "'Prose cites'" "'See docs/qa/zz/fab.txt. Prose cites'")")
expect "an External names entry under a tracked top-level directory" 1 "${d}" "starts with a tracked top-level directory"
# G: GitHub URLs parsed with a host boundary (reviewer round-4 P10)
d=$(mutant p10_evil_host "$(sub "${R}" "'| github.com/example/one | docs/findings/note.md |'" "'| evil-github.com/example/one | docs/findings/note.md |'")")
expect "P10 an Upstream on evil-github.com is not github.com" 1 "${d}" "Upstream token 'evil-github.com/example/one' is not github.com/<owner>/<repo>"
d=$(mutant p10b_suffix_host "$(sub "${R}" "'| github.com/example/one | docs/findings/note.md |'" "'| github.com.zz.io/example/one | docs/findings/note.md |'")")
expect "P10b an Upstream on github.com.zz.io is not github.com" 1 "${d}" "is not github.com/<owner>/<repo>"
d=$(mutant p10c_extra_path "$(sub "${R}" "'| github.com/example/one | docs/findings/note.md |'" "'| github.com/example/one/zz | docs/findings/note.md |'")")
expect "P10c an Upstream with an extra path segment" 1 "${d}" "is not github.com/<owner>/<repo>"
# C: every GitHub URL in every TSV column is bound offline and probed online (reviewer round-4 P12)
d=$(mutant p12_fork_fab "$(sub "${T}" "'https://github.com/example/one-fork'" "'https://github.com/zz-fab/one-fork'")")
expect "P12 a fabricated TSV fork_url is not in its evidence file (offline)" 1 "${d}" "fork_url github.com/zz-fab/one-fork is not found in its evidence file"
d=$(mutant p12b_fork_evil "$(sub "${T}" "'https://github.com/example/one-fork'" "'https://evil-github.com/example/one-fork'")")
expect "P12b a TSV fork_url on another host" 1 "${d}" "is not an https://github.com/<owner>/<repo> URL"
d=$(mutant p12c_fork_noevidence "$(sub "${T}" "'\tdocs/qa/fx/ev.txt\t'" "'\t-\t'")")
expect "P12c a TSV fork_url with no evidence file cannot be bound" 1 "${d}" "fork_url github.com/example/one-fork cannot be bound"
# K: SHA256SUMS names are compared as sha256sum -c reads them (reviewer round-4 P13)
d=$(mutant p13_sums_dotdot "open('docs/qa/fx/ev.txt','a').write('tampered\n');$(sub "'docs/qa/fx/SHA256SUMS'" "'  ev.txt\n'" "'  zz/../ev.txt\n'")")
regen "${d}"
expect "P13 a SHA256SUMS name 'zz/../ev.txt' does not list ev.txt" 1 "${d}" "docs/qa/fx/ev.txt is not listed by docs/qa/fx/SHA256SUMS"
d=$(mutant k_offline_blind_wording "$(sub "'Constitution.md'" "'### §11.4.305 —'" "'### §11.4.399 —'")")
expect "K offline anchor-absent BLIND says upstream reachability was not checked" 2 "${d}" "every other check passed (offline: upstream reachability NOT checked)"
# B: one case per reviewer round-4 code mutant CM1-CM15 (CM8 and CM9 were caught in round 4)
d=$(mutant cm1_glob_range "$(sub "${R}" "'docs/qa/fx/*.txt'" "'docs/qa/fx/*.txt:1-2'")")
expect "CM1 an Evidence glob with a line range" 1 "${d}" "a glob cannot carry a line range"
d=$(mutant cm2_prose_two_ranges "$(sub "${R}" "'Prose cites'" "'Prose names docs/findings/note.md:1-2 and docs/findings/note.md:1-99. Prose cites'")")
expect "CM2 a second prose citation of a file with another range" 1 "${d}" "prose citation docs/findings/note.md:1-99 UNRESOLVED"
d=$(mutant cm3_sums_basename "open('docs/qa/fx/tools/ev.txt','w').write('other\n');import hashlib;open('docs/qa/fx/SHA256SUMS','a').write(hashlib.sha256(b'other\n').hexdigest()+'  tools/ev.txt\n')")
expect "CM3 golden-FALSE: a SHA256SUMS line for tools/ev.txt does not list ev.txt" 3 "${d}" "VERDICT: PASS-OFFLINE"
d=$(mutant cm4_range_only_sums "open('docs/qa/fx/prose.md','a').write('appended after the cited range\n');$(sub "${R}" "'\`docs/qa/fx/prose.md\`'" "'\`docs/qa/fx/prose.md:1-1\`'")")
regen "${d}"
expect "CM4 a file cited only with a range is still checked against its SHA256SUMS" 1 "${d}" "docs/qa/fx/prose.md sha256 differs from docs/qa/fx/SHA256SUMS"
d=$(mutant cm5_tp_row_prose "$(sub "${R}" "'| github.com/example/one | docs/findings/note.md | MIT |'" "'| github.com/example/one | docs/findings/note.md | MIT (see docs/qa/zz/fab5.txt) |'")")
expect "CM5 a fabricated path in a TP row cell outside Evidence" 1 "${d}" "prose citation docs/qa/zz/fab5.txt UNRESOLVED"
d=$(mutant cm6_dup_column "s=open('docs/third_party/register.md').read();s=s.replace('| Evidence | Licence |\n|---|---|---|---|---|---|---|','| Evidence | Licence | Item |\n|---|---|---|---|---|---|---|---|');s=s.replace(' | MIT |\n',' | MIT | x |\n').replace('NOASSERTION) |\n','NOASSERTION) | x |\n');open('docs/third_party/register.md','w').write(s)")
expect "CM6 a duplicate register column" 1 "${d}" "register header columns are unique"
d=$(mutant cm7_link_fragment "$(sub "${R}" "'(../findings/note.md)'" "'(../findings/zz_fab7.md#sec)'")")
expect "CM7 a link with a fragment to no tracked file" 1 "${d}" "link ../findings/zz_fab7.md#sec does not resolve"
d=$(mutant cm10_prose_range "$(sub "${R}" "'Prose cites'" "'Prose names docs/findings/note.md:1-99. Prose cites'")")
expect "CM10 a prose citation with a range beyond the file" 1 "${d}" "beyond the file"
# round-5 mutation-run survivors, adopted (checker_mutations.py: CM2_prose_dedupe_ignores_range,
# R5_separator_unchecked, R5_tp_folding_off, R5_prose_github_strictness_off)
d=$(mutant cm2c_prose_whole_then_range "$(sub "${R}" "'Prose cites'" "'Prose names docs/findings/note.md and docs/findings/note.md:1-99. Prose cites'")")
expect "CM2c a whole-file prose citation does not hide a later range citation of the same file" 1 "${d}" "prose citation docs/findings/note.md:1-99 UNRESOLVED"
d=$(mutant r5_separator_short "$(sub "${R}" "'|---|---|---|---|---|---|---|'" "'|---|---|---|---|---|---|'")")
expect "R5 a register separator with fewer cells than the header" 1 "${d}" "FAIL    register table separator line"
d=$(mutant r5_separator_not_dashes "$(sub "${R}" "'|---|---|---|---|---|---|---|'" "'|---|---|---|xx|---|---|---|'")")
expect "R5 a register separator line that is not a separator" 1 "${d}" "FAIL    register table separator line"
d=$(mutant r5_fullwidth_tp_row "$(sub "${R}" "'docs/findings/note.md | MIT |\n'" "'docs/findings/note.md | MIT |\n\n| ＴＰ-10 ${FABROW}\n'")")
expect "R5 a fullwidth 'TP-10' row after the table is refused (NFKC folding)" 1 "${d}" "outside the register table"
d=$(mutant r5_mathbold_tp_row "$(sub "${R}" "'docs/findings/note.md | MIT |\n'" "'docs/findings/note.md | MIT |\n\n| 𝐓𝐏-10 ${FABROW}\n'")")
expect "R5 a mathematical-bold 'TP-10' row after the table is refused (NFKC folding)" 1 "${d}" "outside the register table"
d=$(mutant r5_prose_github_owner_only "$(sub "${R}" "'Prose cites'" "'Prose names github.com/zz-fab. Prose cites'")")
expect "R5 a prose github.com path with no repository" 1 "${d}" "prose GitHub path github.com/zz-fab is not github.com/<owner>/<repo>"
d=$(mutant r5_prose_github_deep "$(sub "${R}" "'Prose cites'" "'Prose names github.com/zz-fab/zz-repo/blob. Prose cites'")")
expect "R5 a prose github.com path with an extra segment" 1 "${d}" "prose GitHub path github.com/zz-fab/zz-repo/blob is not github.com/<owner>/<repo>"
d=$(mutant cm11_tsv_range "$(sub "${T}" "'\tdocs/qa/fx/ev.txt\t'" "'\tdocs/qa/fx/ev.txt:1-2\t'")")
expect "CM11 a TSV evidence path with a line range" 1 "${d}" "TSV row 1 evidence docs/qa/fx/ev.txt:1-2 UNRESOLVED"
d=$(mutant cm14_prose_input_untracked "pass")
git -C "${d}" rm -q --cached docs/dependencies/forks.tsv || exit 2
expect "CM14 a prose-cited input that is not tracked" 1 "${d}" "prose input docs/dependencies/forks.tsv UNRESOLVED"
# online mode (CM12, CM13, CM15, finding C): a git double answers ls-remote, never the network.
# Gate-logic only (section 11.4.289(C)(2)): it proves the decision logic, not any network behaviour.
REAL_GIT=$(command -v git) || exit 2
SB="${W:?}/stub_bin"; mkdir -p "${SB}" || exit 2
cat > "${SB}/git" <<'STUB'
#!/usr/bin/env bash
# git double: logs every ls-remote URL; answers from patterns; everything else goes to the real git
if [ "${1:-}" = "ls-remote" ]; then
  url="${@: -1}"
  printf '%s\n' "${url}" >> "${STUB_LOG:?}"
  if [ -n "${STUB_SLOW_RE:-}" ] && printf '%s' "${url}" | grep -Eq -- "${STUB_SLOW_RE}"; then exec sleep 8; fi
  if printf '%s' "${url}" | grep -Eq -- "${STUB_FAIL_RE:-zz-fab}"; then echo "fatal: not found" >&2; exit 128; fi
  if [ -n "${STUB_EMPTY_RE:-}" ] && printf '%s' "${url}" | grep -Eq -- "${STUB_EMPTY_RE}"; then exit 0; fi
  printf '0123456789abcdef0123456789abcdef01234567\trefs/heads/main\n'; exit 0
fi
exec "${REAL_GIT:?}" "$@"
STUB
chmod +x "${SB}/git" || exit 2
expect_online() { # expect_online <name> <want-exit> <dir> <needle> <space-separated log needles> [VAR=value ...]
  local name="$1" want="$2" dir="$3" needle="$4" logs="$5"; shift 5
  : > "${W:?}/stub.log"
  env "$@" PATH="${SB}:${PATH}" REAL_GIT="${REAL_GIT}" STUB_LOG="${W:?}/stub.log" python3 -I "${CHECKER}" --repo "${dir}" \
    --register docs/third_party/register.md --tsv docs/dependencies/forks.tsv --db docs/items.db --timeout 2 \
    > "${W:?}/out.txt" 2>&1
  local rc=$? missing="" l
  for l in ${logs}; do grep -qxF -- "https://${l}" "${W:?}/stub.log" || missing="${missing} ${l}"; done
  if [ "${rc}" -eq "${want}" ] && [ -z "${missing}" ] && grep -v '^ok      ' "${W:?}/out.txt" | grep -qF -- "${needle}"; then
    echo "ok      ${name} (exit ${rc})"; pass=$((pass + 1))
  else
    echo "FAIL    ${name} (exit ${rc}, want ${want}, needle '${needle}', not probed:${missing:- none})"
    sed 's/^/        | /' "${W:?}/out.txt"; fail=$((fail + 1))
  fi
}
ALLPROBES="github.com/git/git github.com/git/zz-fabricated-needle-q9 github.com/example/one github.com/example/two github.com/example/one-fork"
expect_online "CM12 online golden probes every GitHub URL and gives PASS (exit 0)" 0 "${G}" "VERDICT: PASS (" "${ALLPROBES}"
expect_online "CM13 an online probe that times out gives BLIND" 2 "${G}" "upstream probes timed out" "github.com/example/two" STUB_SLOW_RE='example/two$'
expect_online "CM15 an empty ls-remote answer reads as NOT-FOUND" 1 "${G}" "github.com/example/two NOT-FOUND" "github.com/example/two" STUB_EMPTY_RE='example/two$'
d=$(mutant c_fork_online "$(sub "${T}" "'https://github.com/example/one-fork'" "'https://github.com/zz-fab/one-fork'")$(sub "'docs/qa/fx/ev.txt'" "'example/one-fork'" "'zz-fab/one-fork'")")
regen "${d}"
expect_online "C a fabricated TSV fork_url is probed online and fails" 1 "${d}" "github.com/zz-fab/one-fork NOT-FOUND" "github.com/zz-fab/one-fork"
expect_online "online: a failed repo-positive control gives BLIND" 2 "${G}" "CONTROL repo-positive" "github.com/git/git" STUB_FAIL_RE='git/git$|zz-fab'
d=$(mutant online_anchor_absent "$(sub "'Constitution.md'" "'### §11.4.305 —'" "'### §11.4.399 —'")")
expect_online "online anchor-absent BLIND does not claim an offline limit" 2 "${d}" "anchor unavailable" "github.com/example/one"
if grep -q 'offline: upstream reachability NOT checked' "${W:?}/out.txt"; then
  echo "FAIL    online anchor-absent BLIND carries the offline wording"; fail=$((fail + 1))
else echo "ok      online anchor-absent BLIND carries no offline wording"; pass=$((pass + 1)); fi

echo "SUMMARY: ${pass} passed, ${fail} failed"
[ "${fail}" -eq 0 ]
