#!/usr/bin/env bash
# tests/review/test_mutation_plan.sh -- WP-S9 (tooling part) acceptance for scripts/review/mutation_plan.py.
# Revision 6 | Created 2026-12-31 | Last modified 2026-12-31T23:30:00Z
# Fixture repo with known mutation units (pass, fail, hang, long, unregistered), golden plan/run/check
# results, negative controls (docs-only change is EMPTY, never a pass), BLIND exits on unreadable or
# malformed inputs, a tampered plan and record, a killed runner (INCOMPLETE, exit 4), determinism over
# 3 runs, a hung unit that is killed, and an UNWIRED check: nothing else in the repository refers to the tool.
# Round 2 (review NO-GO): code identity (stale head, dirty tree), fail-closed check (hash scope, verdict whitelist,
# re-derivation), refused rerun invalidates the old record, GIT_* scrubbed (victim-repository test), reviewer
# mutants R1-R15 killed, TERM/INT, process-group kill on every exit path, malformed input is exit 2.
# Round 4 (bounded fix round): R3-1 inherited-ignored HUP respected (nohup-style run completes), X01 (failed unit that
# dirties the tree is BLIND), X02 (git error in the re-check is BLIND), X03 (single-unit plan is re-checked), X07/X08
# (plan code.head_tree and code.base shape).
# Round 5 (bounded fix round): R4-1 a unit run by a nohup-style runner (HUP inherited as ignored) sees the DEFAULT HUP,
# R4-3 TERM and INT in a nohup-style run, R4-4 a signal during the first record write (in-process), R4-5 comment fix.
# Override the program under test with MUTATION_PLAN=<path> (used by the mutation test).
set -u
# Section 11.4.287 hygiene and the repository-locating variables: no GIT_* variable of the caller may reach any
# git command below (a GIT_DIR pointing at another repository made the old suite commit into that repository).
for _v in $(env | sed -n 's/^\(GIT_[A-Za-z0-9_]*\)=.*/\1/p'); do unset "$_v"; done
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
MP="${MUTATION_PLAN:-$ROOT/scripts/review/mutation_plan.py}"
# shellcheck source=/dev/null
. "$ROOT/scripts/lib/safe_rm.sh"
SCR_BASE="${MUTPLAN_SCRATCH:-${TMPDIR:-/tmp}/mutplan}"
mkdir -p "${SCR_BASE:?}"
W="$(mktemp -d "${SCR_BASE:?}/t.XXXXXX")" || exit 2
case "$W" in "${SCR_BASE:?}"/t.*) ;; *) echo "bad scratch"; exit 2;; esac
cleanup() { safe_rm_rf "${W:?}"; }
trap cleanup EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
VICTIM_SELF="$HERE/$(basename "${BASH_SOURCE[0]}")"   # absolute: used after cd "$ROOT"
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "PASS: $1"; }
bad() { fail=$((fail+1)); echo "FAIL: $1"; }
eq()  { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (expected '$3', got '$2')"; fi; }
py()  { python3 -I "$MP" "$@"; }
# evaluate a literal expression on the JSON read from stdin (test-local helper, fixed expressions only)
jq1() { python3 -I -c "import json,sys;d=json.load(sys.stdin);print(eval(sys.argv[1]))" "$1"; }
rc()  { "$@" >/dev/null 2>&1; echo $?; }
# bl NAME CMD...: exit 2 (BLIND) with a "mutation_plan: " message on stderr and no traceback
bl()  { local n="$1"; shift; local e r; e="$("$@" 2>&1 >/dev/null)"; r=$?
        if [ "$r" = 2 ] && printf '%s\n' "$e" | grep -q '^mutation_plan: ' && ! printf '%s\n' "$e" | grep -q Traceback; then ok "$n"; else bad "$n (rc $r; stderr: $e)"; fi; }
# gone PID: the process is gone (or only a zombie) within 2 s
gone() { local i; for i in $(seq 1 20); do
           { [ ! -d "/proc/$1" ] || grep -q '^State:.*Z' "/proc/$1/status" 2>/dev/null; } && return 0; sleep 0.1; done; return 1; }
# edit_rec IN OUT STATEMENTS [rehash]: edit a JSON record/plan with fixed test-local python statements on d;
# "rehash" recomputes the record hash (deterministic_sha256) or plan hash (plan_sha256) with the program's own functions
edit_rec() { python3 -I - "$MP" "$1" "$2" "$3" "${4:-}" <<'PY'
import importlib.util, json, sys
spec = importlib.util.spec_from_file_location("mp", sys.argv[1]); mp = importlib.util.module_from_spec(spec); spec.loader.exec_module(mp)
d = json.load(open(sys.argv[2])); exec(sys.argv[4])
if sys.argv[5] == "rehash":
    if "deterministic_sha256" in d:
        try: d["deterministic_sha256"] = mp.det_hash(d)
        except Exception: d["deterministic_sha256"] = "0" * 64   # wrong-typed record: the type check must refuse it before the hash
    else:
        d.pop("plan_sha256", None); d["plan_sha256"] = mp.sha(mp.canon(d))
json.dump(d, open(sys.argv[3], "w"))
PY
}
edited() { edit_rec "$@" || : > "$W/EDIT_FAILED"; echo "$2"; }

# ---- throwaway victim repository: nothing below may touch it, however GIT_* is set by the caller
V="$W/victim"; git init -q -b main "$V" && git -C "$V" -c user.email=v@example.invalid -c user.name=v commit -q --allow-empty -m victim0
vsnap() { { git -C "$V" rev-parse HEAD; git -C "$V" rev-list --all --count; git -C "$V" for-each-ref; git -C "$V" status --porcelain --untracked-files=all; ls -A "$V"; } 2>&1 | sha256sum | cut -c1-64; }
VS0="$(vsnap)"
if [ "${MUTPLAN_VICTIM_CHILD:-}" = 1 ]; then CHILD=1; else CHILD=0; fi

R="$W/repo"; git init -q -b main "$R" && cd "$R" || exit 2
git config user.email t@example.invalid; git config user.name t
mkdir -p config scripts/gates scripts/foo scripts/lib tests/foo docs
unit() { printf '#!/usr/bin/env bash\n%s\n' "$2" > "$1"; }
unit scripts/gates/cm_ok.sh 'exit 0'
unit scripts/gates/cm_ok_mutation_test.sh 'echo "mutants killed"; exit 0'
unit scripts/gates/cm_bad.sh 'exit 0'
unit scripts/gates/cm_bad_mutation_test.sh 'echo "mutant survived"; exit 1'
unit scripts/gates/cm_slow.sh 'exit 0'
unit scripts/gates/cm_slow_mutation_test.sh 'exit 0'
unit scripts/gates/cm_lng.sh 'exit 0'
unit scripts/gates/cm_lng_mutation_test.sh 'grep "^SigIgn" /proc/$$/status > "${SIG_OUT:-/dev/null}"; [ -z "${ARM_SHIM:-}" ] || : > "$ARM_SHIM"; sleep 3; exit 0'
unit scripts/gates/cm_hang.sh 'exit 0'
unit scripts/gates/cm_hang_mutation_test.sh 'echo $$ > "${HANG_PID:?}"; exec sleep 100'
unit scripts/gates/cm_hang2.sh 'exit 0'
unit scripts/gates/cm_hang2_mutation_test.sh 'sleep 100 & echo $! > "${HANG2_CHILD:?}"; wait'
unit scripts/gates/cm_bg.sh 'exit 0'
unit scripts/gates/cm_bg_mutation_test.sh 'sleep 100 & echo $! > "${BG_CHILD:?}"; exit 0'
unit scripts/gates/cm_mem.sh 'exit 0'
unit scripts/gates/cm_mem_mutation_test.sh 'exit 0'
unit scripts/gates/cm_mv.sh 'exit 0'
unit scripts/gates/cm_mv_mutation_test.sh 'git commit -q --allow-empty -m moved-during-run; exit 0'
unit scripts/gates/cm_ed.sh 'exit 0'
unit scripts/gates/cm_ed_mutation_test.sh 'echo "# dirt" >> scripts/gates/cm_ok.sh; exit 0'
unit scripts/gates/cm_edf.sh 'exit 0'
unit scripts/gates/cm_edf_mutation_test.sh 'echo "# dirt" >> scripts/gates/cm_ok.sh; exit 1'
unit scripts/gates/cm_gone.sh 'exit 0'
unit scripts/gates/cm_gone_mutation_test.sh 'mv .git .git.gone; exit 0'
unit scripts/gates/cm_env.sh 'exit 0'
unit scripts/gates/cm_env_mutation_test.sh '[ -z "${GIT_DIR:-}" ] || exit 1'
echo 'x = 1' > scripts/foo/tool.py
echo 'x = 1' > scripts/foo/nap.py
unit tests/foo/test_tool_mutation.sh 'exit 0'
unit tests/foo/test_nap_mutation.sh 'sleep 4 & echo $! > "${NAP_PID:-/dev/null}"; wait'
unit tests/foo/test_x.sh 'exit 0'
unit tests/foo/test_x_mutation.sh 'exit 0'
echo 'true' > scripts/lib/h.sh
unit scripts/lib/test_h_mutation.sh 'exit 0'
echo doc > docs/readme.md
printf '# manifest\n' > config/full_suite_manifest.tsv
for u in scripts/gates/cm_ok_mutation_test.sh scripts/gates/cm_bad_mutation_test.sh scripts/gates/cm_slow_mutation_test.sh \
         scripts/gates/cm_lng_mutation_test.sh scripts/gates/cm_hang_mutation_test.sh scripts/gates/cm_hang2_mutation_test.sh \
         scripts/gates/cm_bg_mutation_test.sh scripts/gates/cm_mv_mutation_test.sh scripts/gates/cm_ed_mutation_test.sh tests/foo/test_nap_mutation.sh tests/foo/test_tool_mutation.sh \
         tests/foo/test_x_mutation.sh scripts/lib/test_h_mutation.sh scripts/gates/cm_env_mutation_test.sh \
         scripts/gates/cm_edf_mutation_test.sh scripts/gates/cm_gone_mutation_test.sh; do
  printf '%s\tsh\tentry\theavy\tbash\t-\tauto\n' "$u" >> config/full_suite_manifest.tsv
done
printf 'scripts/gates/cm_mem_mutation_test.sh\tsh\tmember\theavy\t-\t-\tauto\n' >> config/full_suite_manifest.tsv
printf 'scripts/gates/cm_ok.sh\tsh\tentry\tdefault\tbash\t-\tauto\n' >> config/full_suite_manifest.tsv
printf '# timeouts\nscripts/gates/cm_slow_mutation_test.sh\t7200\tmeasured 4000 s\nscripts/gates/cm_lng_mutation_test.sh\t7200\tmeasured 3 s\n' > config/full_suite_unit_timeouts.tsv
git add . && git commit -q -m base && BASE="$(git rev-parse HEAD)"
if [ "$CHILD" = 1 ]; then echo "CHILD-DONE"; exit 0; fi
chg() { # commit the given touched files (append a line) and echo the commit
  for f in "$@"; do echo "# change" >> "$f"; done
  git add . && git commit -q -m "chg $*" && git rev-parse HEAD
}
at() { git -C "$R" checkout -q "$1"; }
plan_for() { py plan --repo "$R" --base "$BASE" --head "$1"; }
cd "$ROOT" || exit 2

# ---- the old suite committed into a repository named by the caller's GIT_DIR: run the fixture build as a child
# whose environment points at the victim; the victim must be byte-identical afterwards
mkdir -p "$W/childscr"
env GIT_DIR="$V/.git" GIT_WORK_TREE="$V" GIT_INDEX_FILE="$V/.git/index" MUTPLAN_VICTIM_CHILD=1 MUTPLAN_SCRATCH="$W/childscr" \
    bash "$VICTIM_SELF" > "$W/child.txt" 2>&1; cr=$?
eq "victim: child fixture build exit 0" "$cr" 0
grep -q '^CHILD-DONE$' "$W/child.txt" && ok "victim: child reached the end of the fixture build" || bad "victim: child output: $(tail -3 "$W/child.txt")"
eq "victim repository untouched by the fixture build" "$(vsnap)" "$VS0"

# ---- mapping M2 + M3 + unmapped, order, classification
H1="$(cd "$R" && chg scripts/foo/tool.py scripts/gates/cm_ok.sh docs/readme.md)"
P1="$(plan_for "$H1")"
eq "M2/M3: smoke units"            "$(echo "$P1" | jq1 "[e['path'] for e in d['smoke']]")" "['scripts/gates/cm_ok_mutation_test.sh', 'tests/foo/test_tool_mutation.sh']"
eq "M2/M3: long empty"             "$(echo "$P1" | jq1 "d['long']")" "[]"
eq "unmapped path listed"          "$(echo "$P1" | jq1 "d['unmapped']")" "['docs/readme.md']"
eq "covers recorded"               "$(echo "$P1" | jq1 "d['smoke'][0]['covers']")" "['scripts/gates/cm_ok.sh']"
eq "unclassified empty"            "$(echo "$P1" | jq1 "d['unclassified']")" "[]"
eq "plan carries resolved base and head ids" "$(echo "$P1" | jq1 "(d['code']['base'], d['code']['head'], d['code']['dirty'])")" "('$BASE', '$H1', False)"
# R7: a base that is NOT an ancestor of the head: only the head's own changes since the merge base count (three dots)
( cd "$R" && git checkout -q -b side "$BASE" && chg scripts/gates/cm_bad.sh >/dev/null && git checkout -q main )
S1="$(git -C "$R" rev-parse side)"
PS="$(py plan --repo "$R" --base "$S1" --head "$H1")"
eq "R7: three-dot diff (the side branch's own change is not in the plan)" "$(echo "$PS" | jq1 "[e['path'] for e in d['smoke']]")" "['scripts/gates/cm_ok_mutation_test.sh', 'tests/foo/test_tool_mutation.sh']"
# ---- long class by raised timer row; M1 (the unit itself changed)
H2="$(cd "$R" && chg scripts/gates/cm_slow_mutation_test.sh)"
P2="$(py plan --repo "$R" --base "$H1" --head "$H2")"
eq "M1/long: raised-timer unit is long" "$(echo "$P2" | jq1 "[(e['path'], e['timer_s']) for e in d['long']]")" "[('scripts/gates/cm_slow_mutation_test.sh', 7200)]"
eq "M1/long: smoke empty"          "$(echo "$P2" | jq1 "d['smoke']")" "[]"
# ---- M4 and M5
H3="$(cd "$R" && chg tests/foo/test_x.sh scripts/lib/h.sh)"
P3="$(py plan --repo "$R" --base "$H2" --head "$H3")"
eq "M4/M5 units"                   "$(echo "$P3" | jq1 "[e['path'] for e in d['smoke']]")" "['scripts/lib/test_h_mutation.sh', 'tests/foo/test_x_mutation.sh']"
# R12: --head is honoured when it is not HEAD (HEAD is H3 here, the plan is for H1)
eq "R12: --head honoured (re-plan of H1 equals the first plan)" "$(plan_for "$H1" | jq1 "d['plan_sha256']")" "$(echo "$P1" | jq1 "d['plan_sha256']")"
# ---- changed-file input: unsorted with duplicates equals sorted
printf 'scripts/gates/cm_ok.sh\nscripts/foo/tool.py\nscripts/gates/cm_ok.sh\n' > "$W/c1.txt"
printf 'scripts/foo/tool.py\nscripts/gates/cm_ok.sh\n' > "$W/c2.txt"
A="$(py plan --repo "$R" --changed-file "$W/c1.txt" | jq1 "d['plan_sha256']")"
B="$(py plan --repo "$R" --changed-file "$W/c2.txt" | jq1 "d['plan_sha256']")"
eq "changed-file order and duplicates do not matter" "$A" "$B"
# ---- determinism: 3 identical plan hashes
h1="$(plan_for "$H1" | sha256sum | cut -c1-64)"; h2="$(plan_for "$H1" | sha256sum | cut -c1-64)"; h3="$(plan_for "$H1" | sha256sum | cut -c1-64)"
if [ "$h1" = "$h2" ] && [ "$h2" = "$h3" ]; then ok "plan output byte-identical over 3 runs"; else bad "plan not deterministic"; fi
# ---- the tool's own git calls ignore the caller's GIT_* (a GIT_DIR naming another repository)
GP="$(GIT_DIR="$V/.git" GIT_WORK_TREE="$V" GIT_INDEX_FILE="$V/.git/index" py plan --repo "$R" --base "$BASE" --head "$H1" 2>/dev/null | jq1 "d['plan_sha256']")"
eq "plan ignores a caller GIT_DIR/GIT_WORK_TREE/GIT_INDEX_FILE" "$GP" "$(echo "$P1" | jq1 "d['plan_sha256']")"
eq "victim repository untouched by a plan with GIT_DIR set" "$(vsnap)" "$VS0"

# ---- BLIND on unreadable or malformed input (exit 2 with a mutation_plan: message, never a traceback or exit 1)
bl "BLIND: no changed paths"       python3 -I "$MP" plan --repo "$R" --base "$H3" --head "$H3"
: > "$W/empty.txt"
bl "BLIND: empty changed-file"     python3 -I "$MP" plan --repo "$R" --changed-file "$W/empty.txt"
bl "BLIND: missing changed-file"   python3 -I "$MP" plan --repo "$R" --changed-file "$W/none.txt"
printf 'scripts/gates/\xff\xfe.sh\n' > "$W/nonutf8.txt"
bl "BLIND: non-UTF-8 changed-file" python3 -I "$MP" plan --repo "$R" --changed-file "$W/nonutf8.txt"
bl "BLIND: bad base ref"           python3 -I "$MP" plan --repo "$R" --base no-such-ref
bl "BLIND: neither base nor changed-file" python3 -I "$MP" plan --repo "$R"
bl "BLIND: repo is not a git work tree top level" python3 -I "$MP" plan --repo "$R/docs" --changed-file "$W/c2.txt" --manifest "$R/config/full_suite_manifest.tsv" --timeouts "$R/config/full_suite_unit_timeouts.tsv"
bl "BLIND: missing manifest"       python3 -I "$MP" plan --repo "$R" --changed-file "$W/c2.txt" --manifest "$W/none.tsv"
printf '# only comments\n' > "$W/emptytab.tsv"
bl "BLIND: empty manifest"         python3 -I "$MP" plan --repo "$R" --changed-file "$W/c2.txt" --manifest "$W/emptytab.tsv"
bl "BLIND: empty timeouts table"   python3 -I "$MP" plan --repo "$R" --changed-file "$W/c2.txt" --timeouts "$W/emptytab.tsv"
printf 'onlyone\n' > "$W/short.tsv"
bl "BLIND: malformed manifest row" python3 -I "$MP" plan --repo "$R" --changed-file "$W/c2.txt" --manifest "$W/short.tsv"
{ cat "$R/config/full_suite_manifest.tsv"; printf 'scripts/gates/cm_ok_mutation_test.sh\tsh\tentry\theavy\tbash\t-\tauto\n'; } > "$W/dup.tsv"
bl "BLIND: duplicate manifest row" python3 -I "$MP" plan --repo "$R" --changed-file "$W/c2.txt" --manifest "$W/dup.tsv"
printf 'scripts/gates/cm_slow_mutation_test.sh\tabc\tx\n' > "$W/badsec.tsv"
printf 'scripts/gates/cm_slow_mutation_test.sh\t0\tx\n' > "$W/zerosec.tsv"
bl "BLIND: zero timeout seconds"   python3 -I "$MP" plan --repo "$R" --changed-file "$W/c2.txt" --timeouts "$W/zerosec.tsv"
bl "BLIND: bad timeout seconds"    python3 -I "$MP" plan --repo "$R" --changed-file "$W/c2.txt" --timeouts "$W/badsec.tsv"
printf '\xff\xfe\n' > "$W/nonutf8.tsv"
bl "BLIND: non-UTF-8 manifest"     python3 -I "$MP" plan --repo "$R" --changed-file "$W/c2.txt" --manifest "$W/nonutf8.tsv"

# ---- unclassified (unit exists, no manifest row): plan lists it, run refuses
( cd "$R" && printf '#!/usr/bin/env bash\nexit 0\n' > scripts/gates/cm_new_mutation_test.sh && echo x > scripts/gates/cm_new.sh && git add . && git commit -q -m new )
TIP="$(git -C "$R" rev-parse HEAD)"
echo scripts/gates/cm_new.sh > "$W/c3.txt"
P4="$(py plan --repo "$R" --changed-file "$W/c3.txt")"
eq "unclassified listed"           "$(echo "$P4" | jq1 "d['unclassified']")" "['scripts/gates/cm_new_mutation_test.sh']"
echo "$P4" > "$W/p4.json"
bl "run refuses unclassified (BLIND 2)" python3 -I "$MP" run --plan "$W/p4.json" --repo "$R" --out-dir "$W/o4"
# R6: a manifest row that is not class entry (member) is not a runnable unit
echo scripts/gates/cm_mem.sh > "$W/c12.txt"
eq "R6: member-class row is unclassified, not runnable" "$(py plan --repo "$R" --changed-file "$W/c12.txt" | jq1 "(d['smoke'], d['unclassified'])")" "([], ['scripts/gates/cm_mem_mutation_test.sh'])"

# ---- code identity: a plan is bound to the commit it was made at
printf 'scripts/gates/cm_ok.sh\nscripts/foo/tool.py\n' > "$W/c13.txt"
py plan --repo "$R" --changed-file "$W/c13.txt" > "$W/p13.json"
eq "changed-file plan records HEAD" "$(jq1 "(d['code']['head'], d['code']['base'])" < "$W/p13.json")" "('$TIP', None)"
at "$H1"
bl "I-1: stale plan (HEAD moved to another commit): exit 2" python3 -I "$MP" run --plan "$W/p13.json" --repo "$R" --out-dir "$W/o13"
[ ! -e "$W/o13/record.json" ] && ok "I-1: refused run wrote no record" || bad "I-1: record written on a refused run"
at "$TIP"; git -C "$R" commit -q --allow-empty -m moved
TIP2="$(git -C "$R" rev-parse HEAD)"
bl "I-1: stale plan after a new commit: exit 2" python3 -I "$MP" run --plan "$W/p13.json" --repo "$R" --out-dir "$W/o13"
py plan --repo "$R" --changed-file "$W/c13.txt" > "$W/p13b.json"
if [ "$(jq1 "d['plan_sha256']" < "$W/p13.json")" != "$(jq1 "d['plan_sha256']" < "$W/p13b.json")" ]; then ok "I-1: same paths, different commit -> different plan_sha256"; else bad "I-1: plan hash does not depend on the commit"; fi
at "$TIP"
echo "# x" >> "$R/scripts/gates/cm_ok.sh"
bl "I-1: dirty tree (modified tracked file): exit 2" python3 -I "$MP" run --plan "$W/p13.json" --repo "$R" --out-dir "$W/o13"
git -C "$R" checkout -q -- .
echo x > "$R/untracked.txt"
bl "I-1: dirty tree (untracked file): exit 2" python3 -I "$MP" run --plan "$W/p13.json" --repo "$R" --out-dir "$W/o13"
safe_rm_rf "${R:?}/untracked.txt"
python3 -I "$MP" run --plan "$W/p13.json" --repo "$R" --out-dir "$W/o13" >/dev/null 2>&1; r=$?
eq "I-1: same plan, clean tree at its head: runs (exit 0)" "$r" 0
eq "I-1: record carries and hashes the head" "$(jq1 "d['code']['head']" < "$W/o13/record.json")" "$TIP"
# hand edit of the head inside a record is caught by the hash
edit_rec "$W/o13/record.json" "$W/o13/rec_h.json" "d['code']['head'] = '$BASE'"
bl "I-1: edited head in record: BLIND 2" python3 -I "$MP" check "$W/o13/rec_h.json"
# the tool's own git calls and the run itself ignore the caller's GIT_*
GIT_DIR="$V/.git" GIT_WORK_TREE="$V" python3 -I "$MP" run --plan "$W/p13.json" --repo "$R" --out-dir "$W/o13g" >/dev/null 2>&1; r=$?
eq "run ignores a caller GIT_DIR (exit 0)" "$r" 0
eq "victim repository untouched by a run with GIT_DIR set" "$(vsnap)" "$VS0"

# ---- run: smoke passes, long not run, record fields
at "$H1"
echo "$P1" > "$W/p1.json"
OUT="$W/o1"; py run --plan "$W/p1.json" --repo "$R" --out-dir "$OUT" > "$W/o1.txt" 2>&1; r=$?
eq "run smoke exit"                "$r" 0
REC="$(cat "$OUT/record.json")"
eq "record: verdict SMOKE-PASS"    "$(echo "$REC" | jq1 "d['verdict']")" SMOKE-PASS
eq "record: status complete"       "$(echo "$REC" | jq1 "d['status']")" complete
eq "record: landing_claim none"    "$(echo "$REC" | jq1 "d['landing_claim']")" none
eq "record: partial coverage (unmapped)" "$(echo "$REC" | jq1 "d['coverage']")" partial
eq "record: results"               "$(echo "$REC" | jq1 "[(x['path'], x['verdict']) for x in d['results']]")" "[('scripts/gates/cm_ok_mutation_test.sh', 'PASS'), ('tests/foo/test_tool_mutation.sh', 'PASS')]"
eq "check complete pass"           "$(rc python3 -I "$MP" check "$OUT/record.json")" 0
CK="$(py check "$OUT/record.json")"
eq "check prints the recorded coverage, counts and landing_claim" "$CK" "SMOKE-PASS coverage=partial unmapped=1 not_run=0 landing_claim=none head=$H1"
[ -s "$OUT/01.log" ] && grep -q 'mutants killed' "$OUT/01.log" && ok "unit log kept" || bad "unit log missing"
# R4: the record is written by temp file + rename: no temp file is left behind
if ls "$OUT" | grep -q '\.tmp$'; then bad "R4: temp file left behind in the out-dir"; else ok "R4: record written atomically (no temp file left)"; fi
# determinism of the record over 3 runs
d1="$(echo "$REC" | jq1 "d['deterministic_sha256']")"
py run --plan "$W/p1.json" --repo "$R" --out-dir "$W/o1b" >/dev/null 2>&1; d2="$(jq1 "d['deterministic_sha256']" < "$W/o1b/record.json")"
py run --plan "$W/p1.json" --repo "$R" --out-dir "$W/o1c" >/dev/null 2>&1; d3="$(jq1 "d['deterministic_sha256']" < "$W/o1c/record.json")"
if [ "$d1" = "$d2" ] && [ "$d2" = "$d3" ] && [ -n "$d1" ]; then ok "record hash identical over 3 runs"; else bad "record hash not deterministic ($d1 $d2 $d3)"; fi
# seconds and out_sha256 are deliberately outside the hash: editing them does not change the verdict of check
edit_rec "$OUT/record.json" "$W/rec_sec.json" "d['results'][0]['seconds'] = 999.0; d['results'][0]['out_sha256'] = '0'*64"
eq "seconds/out_sha256 are outside the hash by design" "$(rc python3 -I "$MP" check "$W/rec_sec.json")" 0

# ---- check is fail-closed: every edit that a recomputed hash would let through is still refused
bl "R11: edited result path (results are hashed)"    python3 -I "$MP" check "$(edited "$OUT/record.json" "$W/e1.json" "d['results'][0]['path'] = 'tests/foo/test_x_mutation.sh'")"
bl "R15: edited unmapped list (unmapped is hashed)"  python3 -I "$MP" check "$(edited "$OUT/record.json" "$W/e2.json" "d['unmapped'].append('docs/other.md')")"
bl "I-2: coverage partial->all-listed-units (hashed)" python3 -I "$MP" check "$(edited "$OUT/record.json" "$W/e3.json" "d['coverage'] = 'all-listed-units'")"
bl "I-2: coverage partial->all, hash recomputed (re-derived)" python3 -I "$MP" check "$(edited "$OUT/record.json" "$W/e4.json" "d['coverage'] = 'all-listed-units'" rehash)"
bl "I-2: landing_claim -> LAND (hashed)"             python3 -I "$MP" check "$(edited "$OUT/record.json" "$W/e5.json" "d['landing_claim'] = 'LAND'")"
bl "I-2: landing_claim -> LAND, hash recomputed"     python3 -I "$MP" check "$(edited "$OUT/record.json" "$W/e6.json" "d['landing_claim'] = 'LAND'" rehash)"
bl "I-2: verdict BOGUS, hash recomputed"             python3 -I "$MP" check "$(edited "$OUT/record.json" "$W/e7.json" "d['verdict'] = 'BOGUS'" rehash)"
bl "I-2: verdict BOGUS on set all, hash recomputed" python3 -I "$MP" check "$(edited "$OUT/record.json" "$W/e7b.json" "d['verdict'] = 'BOGUS'; d['set'] = 'all'" rehash)"
bl "I-2: SMOKE-PASS with empty results, hash recomputed" python3 -I "$MP" check "$(edited "$OUT/record.json" "$W/e8.json" "d['results'] = []" rehash)"
bl "I-2: PASS with empty results (set all), hash recomputed" python3 -I "$MP" check "$(edited "$OUT/record.json" "$W/e9.json" "d['results'] = []; d['verdict'] = 'PASS'; d['set'] = 'all'" rehash)"
bl "I-2: verdict PASS on set smoke, hash recomputed" python3 -I "$MP" check "$(edited "$OUT/record.json" "$W/e10.json" "d['verdict'] = 'PASS'" rehash)"
bl "I-2: wrong type (results rows are strings)"      python3 -I "$MP" check "$(edited "$OUT/record.json" "$W/e11.json" "d['results'] = ['x']" rehash)"
bl "I-2: unknown status"                             python3 -I "$MP" check "$(edited "$OUT/record.json" "$W/e12.json" "d['status'] = 'done'" rehash)"

# ---- --set long and --set all
at "$H2"
echo "$P2" > "$W/p2.json"
py run --plan "$W/p2.json" --repo "$R" --out-dir "$W/o2" --set long >/dev/null 2>&1
eq "run --set long ran the long unit" "$(jq1 "[x['path'] for x in d['results']]" < "$W/o2/record.json")" "['scripts/gates/cm_slow_mutation_test.sh']"
eq "run --set long verdict PASS (not SMOKE-PASS)" "$(jq1 "d['verdict']" < "$W/o2/record.json")" PASS
at "$TIP"
printf 'scripts/gates/cm_ok.sh\nscripts/gates/cm_slow.sh\n' > "$W/c4.txt"
py plan --repo "$R" --changed-file "$W/c4.txt" > "$W/p5.json"
py run --plan "$W/p5.json" --repo "$R" --out-dir "$W/o5" --set all >/dev/null 2>&1; r=$?
eq "run --set all exit"            "$r" 0
eq "run --set all verdict PASS and nothing left" "$(jq1 "(d['verdict'], d['not_run'], d['coverage'])" < "$W/o5/record.json")" "('PASS', [], 'all-listed-units')"
eq "check on a fully covered PASS record" "$(py check "$W/o5/record.json")" "PASS coverage=all-listed-units unmapped=0 not_run=0 landing_claim=none head=$TIP"

# ---- default set is smoke: the long unit is not run and is listed in not_run (R5: coverage is partial then)
py run --plan "$W/p5.json" --repo "$R" --out-dir "$W/o5s" >/dev/null 2>&1; r=$?
eq "run default set exit"          "$r" 0
eq "run default set: only smoke ran, long listed" "$(jq1 "([x['path'] for x in d['results']], d['not_run'])" < "$W/o5s/record.json")" "(['scripts/gates/cm_ok_mutation_test.sh'], [{'path': 'scripts/gates/cm_slow_mutation_test.sh', 'reason': 'outside --set smoke'}])"
eq "R5: coverage partial when a unit was not run (no unmapped path)" "$(jq1 "(d['unmapped'], d['coverage'])" < "$W/o5s/record.json")" "([], 'partial')"
eq "check prints not_run count" "$(py check "$W/o5s/record.json")" "SMOKE-PASS coverage=partial unmapped=0 not_run=1 landing_claim=none head=$TIP"
bl "R5: coverage claimed all with a unit not run (hash recomputed)" python3 -I "$MP" check "$(edited "$W/o5s/record.json" "$W/e13.json" "d['coverage'] = 'all-listed-units'" rehash)"
# R3: a long unit with a raised timer runs past a short --unit-timeout
printf 'scripts/gates/cm_lng.sh\n' > "$W/c14.txt"; py plan --repo "$R" --changed-file "$W/c14.txt" > "$W/p14.json"
py run --plan "$W/p14.json" --repo "$R" --out-dir "$W/o14" --set long --unit-timeout 1 >/dev/null 2>&1; r=$?
eq "R3: raised timer wins over a short --unit-timeout (exit 0)" "$r" 0
eq "R3: verdict PASS, not TIMEOUT" "$(jq1 "d['results'][0]['verdict']" < "$W/o14/record.json")" PASS
# ---- repository-locating git variables of the caller are not passed to a unit
printf 'scripts/gates/cm_env.sh\n' > "$W/c11.txt"; py plan --repo "$R" --changed-file "$W/c11.txt" > "$W/p11.json"
GIT_DIR=/nonexistent/gitdir py run --plan "$W/p11.json" --repo "$R" --out-dir "$W/o11" >/dev/null 2>&1; r=$?
eq "GIT_* scrubbed for units"      "$r" 0
# ---- failing unit; R14: the runner does not stop at the first failure
printf 'scripts/gates/cm_bad.sh\nscripts/gates/cm_ok.sh\n' > "$W/c6.txt"; py plan --repo "$R" --changed-file "$W/c6.txt" > "$W/p6.json"
py run --plan "$W/p6.json" --repo "$R" --out-dir "$W/o6" >/dev/null 2>&1; r=$?
eq "failing unit: exit 1"          "$r" 1
eq "failing unit: verdict FAIL"    "$(jq1 "d['verdict']" < "$W/o6/record.json")" FAIL
eq "R14: the unit after the failure still ran" "$(jq1 "[(x['path'], x['verdict']) for x in d['results']]" < "$W/o6/record.json")" "[('scripts/gates/cm_bad_mutation_test.sh', 'FAIL'), ('scripts/gates/cm_ok_mutation_test.sh', 'PASS')]"
eq "check complete failure"        "$(rc python3 -I "$MP" check "$W/o6/record.json")" 1
eq "check FAIL line"               "$(py check "$W/o6/record.json")" "FAIL coverage=all-listed-units unmapped=0 not_run=0 landing_claim=none head=$TIP"
edit_rec "$W/o6/record.json" "$W/rec_t.json" "d['verdict'] = 'SMOKE-PASS'"
bl "edited record verdict: BLIND 2" python3 -I "$MP" check "$W/rec_t.json"
bl "I-2: PASS with a FAIL row, hash recomputed" python3 -I "$MP" check "$(edited "$W/o6/record.json" "$W/e14.json" "d['verdict'] = 'SMOKE-PASS'" rehash)"
bl "I-2: FAIL verdict but every row PASS, hash recomputed" python3 -I "$MP" check "$(edited "$W/o6/record.json" "$W/e15.json" "d['results'][0]['verdict'] = 'PASS'; d['results'][0]['rc'] = 0" rehash)"

# ---- hung unit is killed at the timer, nothing left running
printf 'scripts/gates/cm_hang.sh\n' > "$W/c7.txt"; py plan --repo "$R" --changed-file "$W/c7.txt" > "$W/p7.json"
export HANG_PID="$W/hang.pid"
timeout 30 python3 -I "$MP" run --plan "$W/p7.json" --repo "$R" --out-dir "$W/o7" --unit-timeout 1 >/dev/null 2>&1; r=$?
eq "hung unit: exit 1 within the harness limit" "$r" 1
eq "hung unit: verdict TIMEOUT"    "$(jq1 "d['results'][0]['verdict']" < "$W/o7/record.json" 2>/dev/null)" TIMEOUT
hp="$(cat "$HANG_PID" 2>/dev/null)"
if [ -n "$hp" ] && gone "$hp"; then ok "hung unit process is gone"; else bad "hung unit still running (pid '$hp')"; fi
# R1: the unit's CHILD process dies with the group (a leader-only kill leaves it running)
printf 'scripts/gates/cm_hang2.sh\n' > "$W/c15.txt"; py plan --repo "$R" --changed-file "$W/c15.txt" > "$W/p15.json"
export HANG2_CHILD="$W/hang2.child"
timeout 30 python3 -I "$MP" run --plan "$W/p15.json" --repo "$R" --out-dir "$W/o15" --unit-timeout 1 >/dev/null 2>&1; r=$?
eq "R1: hung unit with a child: exit 1" "$r" 1
cp2="$(cat "$HANG2_CHILD" 2>/dev/null)"
if [ -n "$cp2" ] && gone "$cp2"; then ok "R1: the hung unit's child process is gone (group kill)"; else bad "R1: child still running (pid '$cp2')"; [ -n "$cp2" ] && kill "$cp2" 2>/dev/null; fi
# M-1: a PASSing unit that leaves a background child behind: the whole group is killed on every exit path
printf 'scripts/gates/cm_bg.sh\n' > "$W/c16.txt"; py plan --repo "$R" --changed-file "$W/c16.txt" > "$W/p16.json"
export BG_CHILD="$W/bg.child"
py run --plan "$W/p16.json" --repo "$R" --out-dir "$W/o16" >/dev/null 2>&1; r=$?
eq "M-1: unit leaving a child: PASS (exit 0)" "$r" 0
cp3="$(cat "$BG_CHILD" 2>/dev/null)"
if [ -n "$cp3" ] && gone "$cp3"; then ok "M-1: the PASSing unit's leftover child is gone"; else bad "M-1: leftover child still running (pid '$cp3')"; [ -n "$cp3" ] && kill "$cp3" 2>/dev/null; fi
# R2: the signal guard refuses every pgid that must never be signalled (nothing is signalled by this check)
eq "R2: safe_pgid refuses 0, 1, -1, bool, None, str; accepts 2" "$(python3 -I - "$MP" <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("mp", sys.argv[1]); mp = importlib.util.module_from_spec(spec); spec.loader.exec_module(mp)
print([mp.safe_pgid(x) for x in (0, 1, -1, True, None, "5", 2)])
PY
)" "[False, False, False, False, False, False, True]"
# R10: a non-positive --unit-timeout is refused
bl "R10: --unit-timeout 0 refused"  python3 -I "$MP" run --plan "$W/p6.json" --repo "$R" --out-dir "$W/o17" --unit-timeout 0
bl "R10: --unit-timeout -5 refused" python3 -I "$MP" run --plan "$W/p6.json" --repo "$R" --out-dir "$W/o17" --unit-timeout -5
# R8/R9: a planned unit missing from the repository is BLIND (the record says BLIND and check does not return 0)
edit_rec "$W/p6.json" "$W/p_ghost.json" "d['smoke'] = [{'path': 'scripts/gates/cm_ghost_mutation_test.sh', 'covers': ['x'], 'tier': 'heavy'}]; d['long'] = []" rehash
bl "R9: missing planned unit: run exit 2" python3 -I "$MP" run --plan "$W/p_ghost.json" --repo "$R" --out-dir "$W/o18"
eq "R9: record says BLIND"          "$(jq1 "(d['verdict'], d['status'], d['results'])" < "$W/o18/record.json")" "('BLIND', 'complete', [])"
bl "verdict is hashed: recorded BLIND edited to EMPTY (no rehash)" python3 -I "$MP" check "$(edited "$W/o18/record.json" "$W/e17.json" "d['verdict'] = 'EMPTY'")"
eq "R8: check on a recorded BLIND is exit 2 (never 0)" "$(rc python3 -I "$MP" check "$W/o18/record.json")" 2
# M-2: a plan with a valid hash but malformed entries is BLIND, not a traceback
edit_rec "$W/p6.json" "$W/p_str.json" "d['smoke'] = ['scripts/gates/cm_ok_mutation_test.sh']" rehash
bl "M-2: plan with string entries (valid hash)" python3 -I "$MP" run --plan "$W/p_str.json" --repo "$R" --out-dir "$W/o19"
python3 -I "$MP" run --plan "$W/p_str.json" --repo "$R" --out-dir "$W/o19" 2>&1 | grep -q "malformed entry" && ok "M-2: string entries named as malformed (not an internal error)" || bad "M-2: string entries not reported as malformed"
edit_rec "$W/p6.json" "$W/p_nocode.json" "d.pop('code')" rehash
edit_rec "$W/p6.json" "$W/p_tree.json" "d['code']['head_tree'] = '0' * 40" rehash
bl "I-1: plan head tree differs from the HEAD tree (valid hash): exit 2" python3 -I "$MP" run --plan "$W/p_tree.json" --repo "$R" --out-dir "$W/o19"
bl "M-2: plan without code identity (valid hash)" python3 -I "$MP" run --plan "$W/p_nocode.json" --repo "$R" --out-dir "$W/o19"
bl "M-2: uncreatable out-dir (parent is a file)" python3 -I "$MP" run --plan "$W/p6.json" --repo "$R" --out-dir "$W/p6.json/sub"
python3 -I - "$W/p1.json" "$W/p1t.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); d["smoke"] = []
json.dump(d, open(sys.argv[2], "w"))
PY
# I-2: a refused rerun into the same out-dir removes the old record (a stale PASS can no longer be checked)
at "$H1"; py run --plan "$W/p1.json" --repo "$R" --out-dir "$W/o20" >/dev/null 2>&1
eq "I-2: first run in o20 passed" "$(rc python3 -I "$MP" check "$W/o20/record.json")" 0
bl "I-2: refused rerun (tampered plan) into the same out-dir" python3 -I "$MP" run --plan "$W/p1t.json" --repo "$R" --out-dir "$W/o20"
[ ! -e "$W/o20/record.json" ] && ok "I-2: the old record was removed before the refusal" || bad "I-2: stale record survives a refused rerun"
bl "I-2: check of the removed record is BLIND" python3 -I "$MP" check "$W/o20/record.json"
at "$TIP"

# ---- docs-only change: EMPTY, exit 3, never a pass
printf 'docs/readme.md\n' > "$W/c8.txt"; py plan --repo "$R" --changed-file "$W/c8.txt" > "$W/p8.json"
py run --plan "$W/p8.json" --repo "$R" --out-dir "$W/o8" >/dev/null 2>&1; r=$?
eq "nothing selected: exit 3"      "$r" 3
eq "nothing selected: verdict EMPTY" "$(jq1 "d['verdict']" < "$W/o8/record.json")" EMPTY
eq "check refuses EMPTY (exit 3, not 0)" "$(rc python3 -I "$MP" check "$W/o8/record.json")" 3
bl "I-2: EMPTY with results is inconsistent" python3 -I "$MP" check "$(edited "$W/o1/record.json" "$W/e16.json" "d['verdict'] = 'EMPTY'" rehash)"

# ---- tampering
bl "tampered plan: BLIND 2"        python3 -I "$MP" run --plan "$W/p1t.json" --repo "$R" --out-dir "$W/o9"
bl "missing plan: BLIND 2"         python3 -I "$MP" run --plan "$W/none.json" --repo "$R" --out-dir "$W/o9"
echo 'not json' > "$W/garbage.json"
bl "garbage record: BLIND 2"       python3 -I "$MP" check "$W/garbage.json"
bl "missing record: BLIND 2"       python3 -I "$MP" check "$W/none.json"

# ---- killed runner leaves a running record: INCOMPLETE (4), never a pass; R13: finished units are already saved
printf 'scripts/gates/cm_ok.sh\nscripts/foo/nap.py\n' > "$W/c10.txt"; py plan --repo "$R" --changed-file "$W/c10.txt" > "$W/p10.json"
python3 -I "$MP" run --plan "$W/p10.json" --repo "$R" --out-dir "$W/o10" >/dev/null 2>&1 &
RP=$!
sleep 1.5; kill -KILL "$RP" 2>/dev/null; wait "$RP" 2>/dev/null
eq "killed runner: record says running" "$(jq1 "d['status']" < "$W/o10/record.json")" running
eq "R13: the unit finished before the kill is in the record" "$(jq1 "[x['path'] for x in d['results']]" < "$W/o10/record.json")" "['scripts/gates/cm_ok_mutation_test.sh']"
eq "killed runner: check exit 4"   "$(rc python3 -I "$MP" check "$W/o10/record.json")" 4
sleep 4
# the record exists (status running, no result yet) while the FIRST unit runs
printf 'scripts/foo/nap.py\n' > "$W/c17.txt"; py plan --repo "$R" --changed-file "$W/c17.txt" > "$W/p17.json"
python3 -I "$MP" run --plan "$W/p17.json" --repo "$R" --out-dir "$W/o17k" >/dev/null 2>&1 &
RP=$!
sleep 1.5; kill -KILL "$RP" 2>/dev/null; wait "$RP" 2>/dev/null
eq "killed during the first unit: record says running, no result yet" "$(jq1 "(d['status'], d['results'])" < "$W/o17k/record.json" 2>/dev/null)" "('running', [])"
eq "killed during the first unit: check exit 4" "$(rc python3 -I "$MP" check "$W/o17k/record.json")" 4
sleep 4
# ---- M-1: TERM and INT stop the running unit's group, leave the record INCOMPLETE, exit 143/130
for sg in TERM INT; do
  export NAP_PID="$W/nap_$sg.pid"
  python3 -I "$MP" run --plan "$W/p10.json" --repo "$R" --out-dir "$W/o10$sg" >/dev/null 2>&1 &
  RP=$!
  sleep 1.5; kill -"$sg" "$RP" 2>/dev/null; wait "$RP" 2>/dev/null; r=$?
  case "$sg" in TERM) want=143;; INT) want=130;; esac
  eq "M-1: $sg: runner exit $want" "$r" "$want"
  np="$(cat "$NAP_PID" 2>/dev/null)"
  if [ -n "$np" ] && gone "$np"; then ok "M-1: $sg: the running unit's child is gone"; else bad "M-1: $sg: child still running (pid '$np')"; [ -n "$np" ] && kill "$np" 2>/dev/null; fi
  eq "M-1: $sg: record left INCOMPLETE (check exit 4)" "$(rc python3 -I "$MP" check "$W/o10$sg/record.json")" 4
done
unset NAP_PID

# ---- round 3: identity is re-checked after EVERY unit (F1), fail-closed paths (F2), plan/record shape (F4, F5), hash scope (F3)
at "$H1"
# F1: a unit that moves HEAD during the run must not give SMOKE-PASS; the run stops and the record is BLIND
printf 'scripts/gates/cm_mv.sh\nscripts/gates/cm_ok.sh\n' > "$W/c20.txt"; py plan --repo "$R" --changed-file "$W/c20.txt" > "$W/p20.json"
bl "F1: unit moved HEAD during the run: exit 2" python3 -I "$MP" run --plan "$W/p20.json" --repo "$R" --out-dir "$W/o21"
eq "F1: HEAD-moving unit: record BLIND, run stopped after it" "$(jq1 "(d['verdict'], d['status'], [x['path'] for x in d['results']])" < "$W/o21/record.json")" "('BLIND', 'complete', ['scripts/gates/cm_mv_mutation_test.sh'])"
eq "F1: check of that record is exit 2" "$(rc python3 -I "$MP" check "$W/o21/record.json")" 2
git -C "$R" reset -q --hard "$H1"
# F1: a unit that modifies a tracked file during the run
printf 'scripts/gates/cm_ed.sh\nscripts/gates/cm_ok.sh\n' > "$W/c21.txt"; py plan --repo "$R" --changed-file "$W/c21.txt" > "$W/p21.json"
bl "F1: unit dirtied the tree during the run: exit 2" python3 -I "$MP" run --plan "$W/p21.json" --repo "$R" --out-dir "$W/o22"
eq "F1: tree-dirtying unit: record BLIND, run stopped after it" "$(jq1 "(d['verdict'], [x['path'] for x in d['results']])" < "$W/o22/record.json")" "('BLIND', ['scripts/gates/cm_ed_mutation_test.sh'])"
eq "F1: check of that record is exit 2" "$(rc python3 -I "$MP" check "$W/o22/record.json")" 2
git -C "$R" checkout -q -- .
# F2: an unexpected internal error (unit log path is a directory) is exit 2 with a mutation_plan: message, record stays INCOMPLETE
mkdir -p "$W/o23/01.log"
bl "F2: internal error in the runner: exit 2, no traceback" python3 -I "$MP" run --plan "$W/p1.json" --repo "$R" --out-dir "$W/o23"
eq "F2: record left by the internal error is INCOMPLETE (check exit 4)" "$(rc python3 -I "$MP" check "$W/o23/record.json")" 4
# F3/N20: staged-only change counts as dirty
echo "# staged" >> "$R/scripts/gates/cm_ok.sh"; git -C "$R" add scripts/gates/cm_ok.sh
bl "F3: staged-only change is dirty: exit 2" python3 -I "$MP" run --plan "$W/p1.json" --repo "$R" --out-dir "$W/o24"
git -C "$R" reset -q HEAD; git -C "$R" checkout -q -- .
# F3/N7 + F4: a plan made on a dirty tree says so, and run refuses it even after the tree is clean again
echo "# dirt" >> "$R/scripts/gates/cm_ok.sh"
py plan --repo "$R" --changed-file "$W/c13.txt" > "$W/p25.json"
eq "F3: plan on a dirty tree records dirty true" "$(jq1 "d['code']['dirty']" < "$W/p25.json")" True
git -C "$R" checkout -q -- .
bl "F4: run refuses a plan made on a dirty tree (tree clean now)" python3 -I "$MP" run --plan "$W/p25.json" --repo "$R" --out-dir "$W/o25"
python3 -I "$MP" run --plan "$W/p25.json" --repo "$R" --out-dir "$W/o25" 2>&1 | grep -q 'dirty work tree' && ok "F4: refusal names the dirty plan" || bad "F4: refusal does not name the dirty plan"
# F3/N9: plan code identity validated (valid hash, bad shape)
edit_rec "$W/p1.json" "$W/p26.json" "d['code']['dirty'] = 'yes'" rehash
bl "F3: plan code.dirty not a bool (valid hash): exit 2" python3 -I "$MP" run --plan "$W/p26.json" --repo "$R" --out-dir "$W/o26"
python3 -I "$MP" run --plan "$W/p26.json" --repo "$R" --out-dir "$W/o26" 2>&1 | grep -q 'no valid code identity' && ok "F3: bad code identity named" || bad "F3: bad code identity not named"
edit_rec "$W/p1.json" "$W/p27.json" "d['code']['head'] = 'nope'" rehash
python3 -I "$MP" run --plan "$W/p27.json" --repo "$R" --out-dir "$W/o26" 2>&1 | grep -q 'no valid code identity' && ok "F3: bad code head named" || bad "F3: bad code head not named"
# F3/N8, N14-N17, N19: check re-validates what a weaker hash or rc handling would let through
bl "F3: PASS row with rc 1 (hash recomputed)"          python3 -I "$MP" check "$(edited "$OUT/record.json" "$W/e20.json" "d['results'][0]['rc'] = 1" rehash)"
bl "F3: not_run edited (hashed field, no rehash)"      python3 -I "$MP" check "$(edited "$OUT/record.json" "$W/e21.json" "d['not_run'].append({'path': 'x', 'reason': 'y'})")"
bl "F3: set edited long (hashed field, no rehash)"     python3 -I "$MP" check "$(edited "$W/o5/record.json" "$W/e22.json" "d['set'] = 'long'")"
bl "F3: status edited running (hashed, no rehash)"     python3 -I "$MP" check "$(edited "$OUT/record.json" "$W/e23.json" "d['status'] = 'running'")"
bl "F3: plan_sha256 edited (hashed, no rehash)"        python3 -I "$MP" check "$(edited "$OUT/record.json" "$W/e24.json" "d['plan_sha256'] = 'f' * 64")"
bl "F3: SMOKE-PASS on set all (hash recomputed)"       python3 -I "$MP" check "$(edited "$W/o5/record.json" "$W/e25.json" "d['verdict'] = 'SMOKE-PASS'" rehash)"
# F5: check validates the code identity and the schema
bl "F5: record code identity empty (hash recomputed)"  python3 -I "$MP" check "$(edited "$OUT/record.json" "$W/e26.json" "d['code'] = {}" rehash)"
bl "F5: record head malformed (hash recomputed)"       python3 -I "$MP" check "$(edited "$OUT/record.json" "$W/e27.json" "d['code']['head'] = 'nope'" rehash)"
bl "F5: record code.dirty true (hash recomputed)"      python3 -I "$MP" check "$(edited "$OUT/record.json" "$W/e28.json" "d['code']['dirty'] = True" rehash)"
bl "F5: record schema 99 (hash recomputed)"            python3 -I "$MP" check "$(edited "$OUT/record.json" "$W/e29.json" "d['schema'] = 99" rehash)"
bl "F5: record plan_sha256 empty (hash recomputed)"    python3 -I "$MP" check "$(edited "$OUT/record.json" "$W/e30.json" "d['plan_sha256'] = ''" rehash)"
# F7: HUP is handled like TERM (record INCOMPLETE, exit 129); the unit's group is gone
printf 'scripts/gates/cm_hang.sh\n' > "$W/c22.txt"; py plan --repo "$R" --changed-file "$W/c22.txt" > "$W/p28.json"
export HANG_PID="$W/hang3.pid"; rm -f "$HANG_PID"
python3 -I "$MP" run --plan "$W/p28.json" --repo "$R" --out-dir "$W/o28" >/dev/null 2>&1 & rp=$!
for _i in $(seq 1 60); do [ -s "$HANG_PID" ] && break; sleep 0.2; done
kill -HUP "$rp" 2>/dev/null; wait "$rp"; r=$?
eq "F7: HUP: runner exit 129" "$r" 129
eq "F7: HUP: record left INCOMPLETE (check exit 4)" "$(rc python3 -I "$MP" check "$W/o28/record.json")" 4
hp="$(cat "$HANG_PID" 2>/dev/null)"
if [ -n "$hp" ] && gone "$hp"; then ok "F7: HUP: the unit process is gone"; else bad "F7: HUP: unit still running (pid '$hp')"; [ -n "$hp" ] && kill "$hp" 2>/dev/null; fi

# ---- round 4 (bounded fix round)
# X01: a unit that FAILS and also dirties the tree is BLIND (exit 2), not a plain FAIL (exit 1)
printf 'scripts/gates/cm_edf.sh\n' > "$W/c31.txt"; py plan --repo "$R" --changed-file "$W/c31.txt" > "$W/p31.json"
bl "X01: failing unit that dirtied the tree: exit 2 (BLIND)" python3 -I "$MP" run --plan "$W/p31.json" --repo "$R" --out-dir "$W/o31"
eq "X01: record BLIND, not FAIL" "$(jq1 "(d['verdict'], d['results'][0]['verdict'])" < "$W/o31/record.json")" "('BLIND', 'FAIL')"
git -C "$R" checkout -q -- .
# X03: a single-unit plan is re-checked after its only unit (the last unit counts)
printf 'scripts/gates/cm_ed.sh\n' > "$W/c32.txt"; py plan --repo "$R" --changed-file "$W/c32.txt" > "$W/p32.json"
bl "X03: single dirtying unit (last unit re-checked): exit 2" python3 -I "$MP" run --plan "$W/p32.json" --repo "$R" --out-dir "$W/o32"
eq "X03: record BLIND" "$(jq1 "d['verdict']" < "$W/o32/record.json")" BLIND
git -C "$R" checkout -q -- .
# X02: a git error in the re-check (the unit removed .git) is BLIND, never a pass
printf 'scripts/gates/cm_gone.sh\n' > "$W/c33.txt"; py plan --repo "$R" --changed-file "$W/c33.txt" > "$W/p33.json"
bl "X02: git unusable after the unit: exit 2 (BLIND)" python3 -I "$MP" run --plan "$W/p33.json" --repo "$R" --out-dir "$W/o33"
[ -d "$R/.git.gone" ] && [ ! -e "$R/.git" ] && mv "$R/.git.gone" "$R/.git"
eq "X02: record BLIND" "$(jq1 "d['verdict']" < "$W/o33/record.json")" BLIND
git -C "$R" reset -q --hard "$H1"
# X07/X08: plan code.head_tree and code.base are shape-checked (valid hash, bad shape)
edit_rec "$W/p1.json" "$W/p34.json" "d['code']['head_tree'] = 'nope'" rehash
python3 -I "$MP" run --plan "$W/p34.json" --repo "$R" --out-dir "$W/o34" 2>&1 | grep -q 'no valid code identity' && ok "X07: bad code head_tree named" || bad "X07: bad code head_tree not named"
edit_rec "$W/p1.json" "$W/p35.json" "d['code']['base'] = 'nope'" rehash
python3 -I "$MP" run --plan "$W/p35.json" --repo "$R" --out-dir "$W/o34" 2>&1 | grep -q 'no valid code identity' && ok "X08: bad code base named" || bad "X08: bad code base not named"
# R3-1: HUP inherited as ignored (nohup) is respected: the run survives a HUP and completes (uses --set long, so the
# verdict asserted is PASS, not SMOKE-PASS)
printf 'scripts/gates/cm_lng.sh\n' > "$W/c36.txt"; py plan --repo "$R" --changed-file "$W/c36.txt" > "$W/p36.json"
( trap '' HUP; exec python3 -I "$MP" run --plan "$W/p36.json" --repo "$R" --out-dir "$W/o36" --set long >/dev/null 2>&1 ) & rp=$!
sleep 1; kill -HUP "$rp" 2>/dev/null; wait "$rp"; r=$?
eq "R3-1: nohup-style (HUP ignored): runner exit 0" "$r" 0
eq "R3-1: nohup-style: record PASS (long set), check exit 0" "$(jq1 "d['verdict']" < "$W/o36/record.json" 2>/dev/null):$(rc python3 -I "$MP" check "$W/o36/record.json")" "PASS:0"
# R4-1: the unit run by a nohup-style runner (HUP inherited as ignored) sees the DEFAULT HUP, not an ignored one
# (exec keeps SIG_IGN, so the runner must install a no-op handler instead of leaving HUP ignored)
export SIG_OUT="$W/sig36.txt"; rm -f "$SIG_OUT"
( trap '' HUP; exec python3 -I "$MP" run --plan "$W/p36.json" --repo "$R" --out-dir "$W/o37" --set long >/dev/null 2>&1 ) & rp=$!
sleep 1; kill -HUP "$rp" 2>/dev/null; wait "$rp"; r=$?
unset SIG_OUT
eq "R4-1: nohup-style: runner survives HUP, exit 0" "$r" 0
sigmask="$(awk '{print $2}' "$W/sig36.txt" 2>/dev/null)"
if printf '%s' "$sigmask" | grep -Eq '^[0-9a-f]{16}$'; then ok "R4-1: unit reported its SigIgn mask"; else bad "R4-1: no SigIgn mask captured ('$sigmask')"; sigmask=ffffffffffffffff; fi
eq "R4-1: unit sees default HUP (SigIgn bit 0 clear)" "$(( 0x$sigmask & 1 ))" 0
# R5-1: a HUP to the runner's process group while the tool's own git re-check is running must not kill that git (git runs
# in its own session). A PATH shim makes the first git call slow; the group is HUPed during it; expect exit 0 and a PASS record
mkdir -p "$W/shim"; rm -f "$W/shim/slept" "$W/shim/armed"
printf '#!/bin/sh\nif [ -e "%s/shim/armed" ] && [ ! -e "%s/shim/slept" ]; then : > "%s/shim/slept"; sleep 2; fi\nexec /usr/bin/git "$@"\n' "$W" "$W" "$W" > "$W/shim/git"; chmod +x "$W/shim/git"
export ARM_SHIM="$W/shim/armed"
setsid bash -c 'trap "" HUP; exec env PATH="$1:$PATH" python3 -I "$2" run --plan "$3" --repo "$4" --out-dir "$5" --set long >/dev/null 2>&1' _ "$W/shim" "$MP" "$W/p36.json" "$R" "$W/o51" & rp=$!
for _i in $(seq 1 100); do [ -e "$W/shim/slept" ] && break; sleep 0.2; done
sleep 0.5; kill -HUP -- "-$rp" 2>/dev/null; wait "$rp"; r=$?
unset ARM_SHIM
eq "R5-1: slow git shim was used (marker created)" "$([ -e "$W/shim/slept" ] && echo y || echo n)" y
eq "R5-1: HUP to the group during the git re-check: runner exit 0" "$r" 0
eq "R5-1: record PASS, check exit 0" "$(jq1 "d['verdict']" < "$W/o51/record.json" 2>/dev/null):$(rc python3 -I "$MP" check "$W/o51/record.json")" "PASS:0"
# R4-3: TERM and INT in a nohup-style run still interrupt it (record INCOMPLETE, exit 143/130, unit child gone)
printf 'scripts/foo/nap.py\n' > "$W/c39.txt"; py plan --repo "$R" --changed-file "$W/c39.txt" > "$W/p39.json"
for sg in TERM INT; do
  export NAP_PID="$W/napn_$sg.pid"
  ( trap '' HUP; exec python3 -I "$MP" run --plan "$W/p39.json" --repo "$R" --out-dir "$W/o10n$sg" >/dev/null 2>&1 ) & rp=$!
  sleep 1.5; kill -"$sg" "$rp" 2>/dev/null; wait "$rp" 2>/dev/null; r=$?
  case "$sg" in TERM) want=143;; INT) want=130;; esac
  eq "R4-3: nohup-style: $sg: runner exit $want" "$r" "$want"
  eq "R4-3: nohup-style: $sg: record left INCOMPLETE (check exit 4)" "$(rc python3 -I "$MP" check "$W/o10n$sg/record.json")" 4
  np="$(cat "$NAP_PID" 2>/dev/null)"
  if [ -n "$np" ] && gone "$np"; then ok "R4-3: nohup-style: $sg: the unit's child is gone"; else bad "R4-3: nohup-style: $sg: child still running (pid '$np')"; [ -n "$np" ] && kill "$np" 2>/dev/null; fi
done
unset NAP_PID
# R4-4: a signal during the FIRST record write is handled like any other (returns 143, record stays running). In-process:
# the real cmd_run runs with write_atomic wrapped to send TERM to itself on its first call (helper file, no nesting)
cat > "$W/first_save.py" <<'PYEOF'
import importlib.util, json, os, signal, sys, types
spec = importlib.util.spec_from_file_location("mp", sys.argv[1]); mp = importlib.util.module_from_spec(spec); spec.loader.exec_module(mp)
real, calls = mp.write_atomic, []
def wa(path, text):
    calls.append(path)
    if len(calls) == 1:
        os.kill(os.getpid(), signal.SIGTERM)
    real(path, text)
mp.write_atomic = wa
a = types.SimpleNamespace(plan=sys.argv[2], repo=sys.argv[3], out_dir=sys.argv[4], set="long", unit_timeout=60)
try:
    rc = mp.cmd_run(a)
except BaseException as e:
    print("RAISED %s" % type(e).__name__); sys.exit(0)
print("RC %s STATUS %s" % (rc, json.load(open(os.path.join(sys.argv[4], "record.json")))["status"]))
PYEOF
r4out="$(python3 -I "$W/first_save.py" "$MP" "$W/p36.json" "$R" "$W/o38" 2>&1 | tail -1)"
eq "R4-4: signal during the first record write: returns 143, record running" "$r4out" "RC 143 STATUS running"

# ---- unwired: nothing but the tool, its tests and the manifest refers to it in an executable or wiring surface
# (docs, evidence and CONTINUATION may mention it; scripts, tests, config, actions, skills, plugins, mcp may not)
ALLOW='^(scripts/review/mutation_plan\.py|tests/review/test_mutation_plan(_mutation)?\.sh|config/full_suite_manifest\.tsv)$'
if git -C "$ROOT" rev-parse --git-dir >/dev/null 2>&1; then
  refs="$(git -C "$ROOT" grep -l -e 'mutation_plan' -- scripts tests config actions skills plugins mcp templates carriers 2>/dev/null | sort)"
  stray="$(echo "$refs" | grep -v -E "$ALLOW")"
  [ -n "$refs" ] && ok "control needle: the grep sees the tool's own references" || bad "control needle: grep found nothing"
  [ -z "$stray" ] && ok "unwired: no other executable or wiring file refers to mutation_plan" || bad "wired: stray references: $stray"
  rel=0
  for f in scripts/release/release_all.sh scripts/run_full_suite.sh; do
    [ -f "$ROOT/$f" ] || continue
    grep -q 'mutation_plan' "$ROOT/$f" && rel=1
  done
  eq "release path does not refer to the tool" "$rel" 0
else
  echo "SKIP: unwired check needs a git work tree (reason: topology_unsupported)"
fi

# ---- real repository: a known gate maps to its real paired mutation unit and is classified
echo scripts/gates/cm_script_docs_ratchet.sh > "$W/creal.txt"
PR="$(py plan --repo "$ROOT" --changed-file "$W/creal.txt" 2>/dev/null)"
eq "real repo: unit found and classified" "$(echo "$PR" | jq1 "(len(d['smoke'])+len(d['long']), d['unclassified'])")" "(1, [])"
ph1="$(py plan --repo "$ROOT" --changed-file "$W/creal.txt" | sha256sum)"; ph2="$(py plan --repo "$ROOT" --changed-file "$W/creal.txt" | sha256sum)"; ph3="$(py plan --repo "$ROOT" --changed-file "$W/creal.txt" | sha256sum)"
[ "$ph1" = "$ph2" ] && [ "$ph2" = "$ph3" ] && ok "real repo: plan identical over 3 runs" || bad "real repo plan differs"
[ ! -e "$W/EDIT_FAILED" ] && ok "every record edit helper call succeeded" || bad "an edit_rec call failed (a check below it proved nothing)"
eq "victim repository untouched at the end of the suite" "$(vsnap)" "$VS0"

echo "RESULT: pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
