#!/usr/bin/env bash
# test_check_upstream_fork_register.sh -- hermetic test of scripts/upstream_forks/check_upstream_fork_register.py
#
# Purpose
#   Builds a throw-away git repository with a fixture anchor (a §11.4.305 block whose clause (F) has the
#   same grammar as the real one), a fixture item database, a fixture register and a fixture TSV, then
#   runs the checker with --offline on the golden fixture and on one mutant per defect class. Every
#   mutant must be caught with the right exit code; the golden fixture must give PASS-OFFLINE (exit 3,
#   never 0, because upstream reachability is not checked offline). Includes the round-1 reviewer's
#   fabricated-row mutant and the round-5 anchor shape (a second contribution-state group).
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
CHECKER="${HERE}/../check_upstream_fork_register.py"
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
w("docs/qa/fx/ev.txt", ev)
w("docs/qa/fx/SHA256SUMS", hashlib.sha256(ev.encode()).hexdigest() + "  ev.txt\n")
w("docs/findings/note.md", "# note\n\nline\n")
w("docs/third_party/register.md",
  "# Register\n\n| ID | Item | Reproduction | Investigation | Upstream | Evidence |\n|---|---|---|---|---|---|\n"
  "| TP-01 | FIX-1 | reproduced-live (host-only) | root-cause-unconfirmed | github.com/example/one | docs/qa/fx/ev.txt; docs/findings/note.md:1-2 |\n"
  "| TP-02 | FIX-2 | UNSET | UNSET | github.com/example/two | docs/qa/fx/*.txt |\n")
evsum = hashlib.sha256(ev.encode()).hexdigest()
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
  "upstream-main-contains-fix\t-\tdocs/qa/fx/ev.txt\t" + evsum + "\n")
os.makedirs(os.path.join(g, "docs"), exist_ok=True)
c = sqlite3.connect(os.path.join(g, "docs/items.db"))
c.execute("create table items (atm_id text primary key, reproduction_state text, investigation_state text)")
c.executemany("insert into items values (?,?,?)", [("FIX-1", "reproduced-live", "root-cause-unconfirmed"),
                                                    ("FIX-2", "UNSET", "UNSET"), ("FIX-3", "UNSET", "UNSET")])
c.commit()
PY
git -C "${G}" init -q && git -C "${G}" add -A || exit 2

pass=0; fail=0
run() { # run <dir> -> prints checker output to $W/out.txt, returns its exit code
  python3 -I "${CHECKER}" --repo "$1" --register docs/third_party/register.md --tsv docs/dependencies/forks.tsv \
    --db docs/items.db --offline > "${W:?}/out.txt" 2>&1
}
expect() { # expect <name> <want-exit> <dir> [needle]
  run "$3"; local rc=$?
  if [ "${rc}" -eq "$2" ] && { [ -z "${4:-}" ] || grep -qF -- "$4" "${W:?}/out.txt"; }; then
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
sub() { printf 'p=%s;s=open(p).read();assert s.count(%s)>=1,"needle";open(p,"w").write(s.replace(%s,%s,1))' "$1" "$2" "$2" "$3"; }

# ---- cases ----------------------------------------------------------------------------------------
expect "golden fixture passes offline (3, never 0)" 3 "${G}" "VERDICT: PASS-OFFLINE"
expect "golden: path control ran" 3 "${G}" "CONTROL path-positive  got=True want=True ok"
expect "golden: anchor control ran" 3 "${G}" "CONTROL anchor"

d=$(mutant fabricated_row "$(sub "'docs/third_party/register.md'" "'| TP-02 |'" "'| TP-99 | FAB-9 | UNSET | UNSET | github.com/zz-fab/zz-fabricated-needle-q9 | docs/qa/zz/fabricated.txt |\n| TP-02 |'")")
expect "reviewer mutant: fabricated row (item and evidence)" 1 "${d}" "FAB-9 NOT IN DATABASE"
expect "reviewer mutant: fabricated evidence path" 1 "${d}" "docs/qa/zz/fabricated.txt UNRESOLVED"

d=$(mutant bare_name "$(sub "'docs/third_party/register.md'" "'docs/findings/note.md:1-2'" "'note.md'")")
expect "bare file name is not accepted" 1 "${d}" "bare file name"

d=$(mutant line_range "$(sub "'docs/third_party/register.md'" "'note.md:1-2'" "'note.md:1-99'")")
expect "line range beyond the file" 1 "${d}" "beyond the file"

d=$(mutant sha_mismatch "open('docs/qa/fx/ev.txt','a').write('tampered\n')")
expect "evidence differs from SHA256SUMS" 1 "${d}" "sha256 differs from SHA256SUMS"

d=$(mutant untracked "pass")
git -C "${d}" rm -q --cached docs/findings/note.md || exit 2
expect "evidence file present but not tracked" 1 "${d}" "not a tracked file"

d=$(mutant state_mismatch "$(sub "'docs/third_party/register.md'" "'| root-cause-unconfirmed |'" "'| root-cause-found-with-evidence |'")")
expect "register state differs from the database" 1 "${d}" "Investigation cell"

d=$(mutant two_items "$(sub "'docs/third_party/register.md'" "'| FIX-2 |'" "'| FIX-2 FIX-3 |'")")
expect "a row naming two items" 1 "${d}" "needs exactly 1"

d=$(mutant missing_field "$(sub "'docs/dependencies/forks.tsv'" "'# field return_basis = return basis\n'" "''")")
expect "TSV column without a field line" 1 "${d}" "return_basis has a field line"

d=$(mutant unmapped_field "$(sub "'Constitution.md'" "'return basis, and'" "'return basis, licence, and'")")
expect "anchor field not mapped by the TSV" 1 "${d}" "unmapped words: licence"

d=$(mutant bad_vocab "$(sub "'docs/dependencies/forks.tsv'" "'\tforked\t'" "'\tdetected\t'")")
expect "lifecycle value outside the anchor set" 1 "${d}" "lifecycle_state='detected'"

d=$(mutant security_private "$(sub "'docs/dependencies/forks.tsv'" "'\tforked\t'" "'\tsecurity-private\t'")")
expect "security-private row in a public register" 1 "${d}" "security-private in a public register"

d=$(mutant tsv_sha "$(sub "'docs/dependencies/forks.tsv'" "'\tdocs/qa/fx/ev.txt\t'" "'\tdocs/qa/fx/ev.txt\t0'")")
expect "TSV evidence sha256 wrong" 1 "${d}" "evidence sha256 matches the file"

d=$(mutant anchor_absent "$(sub "'Constitution.md'" "'### §11.4.305 —'" "'### §11.4.399 —'")")
expect "anchor absent gives BLIND" 2 "${d}" "lands after that anchor"

d=$(mutant vocab_grammar "$(sub "'Constitution.md'" "'\`open\` / \`merged\` / \`unreadable\`'" "'open, merged or unreadable'")")
expect "anchor vocabulary in an unknown grammar gives BLIND" 2 "${d}" "does not start with a \`token\` list"

d=$(mutant abandoned_r3 "$(sub "'docs/dependencies/forks.tsv'" "'\tforked\t-\t'" "'\tforked\tabandoned-unreadable\t'")")
expect "value of a later anchor version refused by this anchor" 1 "${d}" "abandoned-unreadable"

d=$(mutant abandoned_r5 "$(sub "'docs/dependencies/forks.tsv'" "'\tforked\t-\t'" "'\tforked\tabandoned-unreadable\t'");$(sub "'Constitution.md'" "'\`unreadable\` (\`unreadable\`'" "'\`unreadable\`; and as recorded by the project, never read back: \`superseded\` (a new one) and \`abandoned-unreadable\` (\`unreadable\`'");$(sub "'Constitution.md'" "'at minimum:'" "'at minimum (one row per fix; the rows share the dependency name):'")")
expect "second state group and labelled field list (round-5 shape) accepted" 3 "${d}" "contribution state=5"

d=$(mutant no_db "import os;os.remove('docs/items.db')")
expect "missing database gives BLIND" 2 "${d}" "database not found"

echo "SUMMARY: ${pass} passed, ${fail} failed"
[ "${fail}" -eq 0 ]
