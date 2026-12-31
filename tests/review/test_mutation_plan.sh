#!/usr/bin/env bash
# tests/review/test_mutation_plan.sh -- WP-S9 (tooling part) acceptance for scripts/review/mutation_plan.py.
# Revision 1 | Created 2026-12-31 | Last modified 2026-12-31T00:00:00Z
# Fixture repo with known mutation units (pass, fail, hang, long, unregistered), golden plan/run/check
# results, negative controls (docs-only change is EMPTY, never a pass), BLIND exits on unreadable or
# malformed inputs, a tampered plan and record, a killed runner (INCOMPLETE, exit 4), determinism over
# 3 runs, a hung unit that is killed, and an UNWIRED check: nothing else in the repository refers to the tool.
# Override the program under test with MUTATION_PLAN=<path> (used by the mutation test).
set -u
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
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "PASS: $1"; }
bad() { fail=$((fail+1)); echo "FAIL: $1"; }
eq()  { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (expected '$3', got '$2')"; fi; }
py()  { python3 -I "$MP" "$@"; }
# evaluate a literal expression on the JSON read from stdin (test-local helper, fixed expressions only)
jq1() { python3 -I -c "import json,sys;d=json.load(sys.stdin);print(eval(sys.argv[1]))" "$1"; }
rc()  { "$@" >/dev/null 2>&1; echo $?; }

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
unit scripts/gates/cm_hang.sh 'exit 0'
unit scripts/gates/cm_hang_mutation_test.sh 'echo $$ > "${HANG_PID:?}"; exec sleep 100'
unit scripts/gates/cm_nap.sh 'exit 0'
unit scripts/gates/cm_env.sh 'exit 0'
unit scripts/gates/cm_env_mutation_test.sh '[ -z "${GIT_DIR:-}" ] || exit 1'
unit scripts/gates/cm_nap_mutation_test.sh 'sleep 4; exit 0'
echo 'x = 1' > scripts/foo/tool.py
unit tests/foo/test_tool_mutation.sh 'exit 0'
unit tests/foo/test_x.sh 'exit 0'
unit tests/foo/test_x_mutation.sh 'exit 0'
echo 'true' > scripts/lib/h.sh
unit scripts/lib/test_h_mutation.sh 'exit 0'
echo doc > docs/readme.md
printf '# manifest\n' > config/full_suite_manifest.tsv
for u in scripts/gates/cm_ok_mutation_test.sh scripts/gates/cm_bad_mutation_test.sh scripts/gates/cm_slow_mutation_test.sh \
         scripts/gates/cm_hang_mutation_test.sh scripts/gates/cm_nap_mutation_test.sh tests/foo/test_tool_mutation.sh \
         tests/foo/test_x_mutation.sh scripts/lib/test_h_mutation.sh scripts/gates/cm_env_mutation_test.sh; do
  printf '%s\tsh\tentry\theavy\tbash\t-\tauto\n' "$u" >> config/full_suite_manifest.tsv
done
printf 'scripts/gates/cm_ok.sh\tsh\tentry\tdefault\tbash\t-\tauto\n' >> config/full_suite_manifest.tsv
printf '# timeouts\nscripts/gates/cm_slow_mutation_test.sh\t7200\tmeasured 4000 s\n' > config/full_suite_unit_timeouts.tsv
git add . && git commit -q -m base && BASE="$(git rev-parse HEAD)"
chg() { # commit the given touched files (append a line) and echo the commit
  for f in "$@"; do echo "# change" >> "$f"; done
  git add . && git commit -q -m "chg $*" && git rev-parse HEAD
}
plan_for() { py plan --repo "$R" --base "$BASE" --head "$1"; }
cd "$ROOT" || exit 2

# ---- mapping M2 + M3 + unmapped, order, classification
H1="$(cd "$R" && chg scripts/foo/tool.py scripts/gates/cm_ok.sh docs/readme.md)"
P1="$(plan_for "$H1")"
eq "M2/M3: smoke units"            "$(echo "$P1" | jq1 "[e['path'] for e in d['smoke']]")" "['scripts/gates/cm_ok_mutation_test.sh', 'tests/foo/test_tool_mutation.sh']"
eq "M2/M3: long empty"             "$(echo "$P1" | jq1 "d['long']")" "[]"
eq "unmapped path listed"          "$(echo "$P1" | jq1 "d['unmapped']")" "['docs/readme.md']"
eq "covers recorded"               "$(echo "$P1" | jq1 "d['smoke'][0]['covers']")" "['scripts/gates/cm_ok.sh']"
eq "unclassified empty"            "$(echo "$P1" | jq1 "d['unclassified']")" "[]"
# ---- long class by raised timer row; M1 (the unit itself changed)
H2="$(cd "$R" && chg scripts/gates/cm_slow_mutation_test.sh)"
P2="$(py plan --repo "$R" --base "$H1" --head "$H2")"
eq "M1/long: raised-timer unit is long" "$(echo "$P2" | jq1 "[(e['path'], e['timer_s']) for e in d['long']]")" "[('scripts/gates/cm_slow_mutation_test.sh', 7200)]"
eq "M1/long: smoke empty"          "$(echo "$P2" | jq1 "d['smoke']")" "[]"
# ---- M4 and M5
H3="$(cd "$R" && chg tests/foo/test_x.sh scripts/lib/h.sh)"
P3="$(py plan --repo "$R" --base "$H2" --head "$H3")"
eq "M4/M5 units"                   "$(echo "$P3" | jq1 "[e['path'] for e in d['smoke']]")" "['scripts/lib/test_h_mutation.sh', 'tests/foo/test_x_mutation.sh']"
# ---- changed-file input: unsorted with duplicates equals sorted
printf 'scripts/gates/cm_ok.sh\nscripts/foo/tool.py\nscripts/gates/cm_ok.sh\n' > "$W/c1.txt"
printf 'scripts/foo/tool.py\nscripts/gates/cm_ok.sh\n' > "$W/c2.txt"
A="$(py plan --repo "$R" --changed-file "$W/c1.txt" | jq1 "d['plan_sha256']")"
B="$(py plan --repo "$R" --changed-file "$W/c2.txt" | jq1 "d['plan_sha256']")"
eq "changed-file order and duplicates do not matter" "$A" "$B"
# ---- determinism: 3 identical plan hashes
h1="$(plan_for "$H1" | sha256sum | cut -c1-64)"; h2="$(plan_for "$H1" | sha256sum | cut -c1-64)"; h3="$(plan_for "$H1" | sha256sum | cut -c1-64)"
if [ "$h1" = "$h2" ] && [ "$h2" = "$h3" ]; then ok "plan output byte-identical over 3 runs"; else bad "plan not deterministic"; fi

# ---- BLIND on unreadable or malformed input (exit 2, never a plan)
eq "BLIND: no changed paths"       "$(rc python3 -I "$MP" plan --repo "$R" --base "$H3" --head "$H3")" 2
: > "$W/empty.txt"
eq "BLIND: empty changed-file"     "$(rc python3 -I "$MP" plan --repo "$R" --changed-file "$W/empty.txt")" 2
eq "BLIND: missing changed-file"   "$(rc python3 -I "$MP" plan --repo "$R" --changed-file "$W/none.txt")" 2
eq "BLIND: bad base ref"           "$(rc python3 -I "$MP" plan --repo "$R" --base no-such-ref)" 2
eq "BLIND: missing manifest"       "$(rc python3 -I "$MP" plan --repo "$R" --changed-file "$W/c2.txt" --manifest "$W/none.tsv")" 2
printf '# only comments\n' > "$W/emptytab.tsv"
eq "BLIND: empty manifest"         "$(rc python3 -I "$MP" plan --repo "$R" --changed-file "$W/c2.txt" --manifest "$W/emptytab.tsv")" 2
eq "BLIND: empty timeouts table"   "$(rc python3 -I "$MP" plan --repo "$R" --changed-file "$W/c2.txt" --timeouts "$W/emptytab.tsv")" 2
printf 'onlyone\n' > "$W/short.tsv"
eq "BLIND: malformed manifest row" "$(rc python3 -I "$MP" plan --repo "$R" --changed-file "$W/c2.txt" --manifest "$W/short.tsv")" 2
{ cat "$R/config/full_suite_manifest.tsv"; printf 'scripts/gates/cm_ok_mutation_test.sh\tsh\tentry\theavy\tbash\t-\tauto\n'; } > "$W/dup.tsv"
eq "BLIND: duplicate manifest row" "$(rc python3 -I "$MP" plan --repo "$R" --changed-file "$W/c2.txt" --manifest "$W/dup.tsv")" 2
printf 'scripts/gates/cm_slow_mutation_test.sh\tabc\tx\n' > "$W/badsec.tsv"
printf 'scripts/gates/cm_slow_mutation_test.sh\t0\tx\n' > "$W/zerosec.tsv"
eq "BLIND: zero timeout seconds"   "$(rc python3 -I "$MP" plan --repo "$R" --changed-file "$W/c2.txt" --timeouts "$W/zerosec.tsv")" 2
eq "BLIND: bad timeout seconds"    "$(rc python3 -I "$MP" plan --repo "$R" --changed-file "$W/c2.txt" --timeouts "$W/badsec.tsv")" 2

# ---- unclassified (unit exists, no manifest row): plan lists it, run refuses
( cd "$R" && printf '#!/usr/bin/env bash\nexit 0\n' > scripts/gates/cm_new_mutation_test.sh && echo x > scripts/gates/cm_new.sh && git add . && git commit -q -m new )
echo scripts/gates/cm_new.sh > "$W/c3.txt"
P4="$(py plan --repo "$R" --changed-file "$W/c3.txt")"
eq "unclassified listed"           "$(echo "$P4" | jq1 "d['unclassified']")" "['scripts/gates/cm_new_mutation_test.sh']"
echo "$P4" > "$W/p4.json"
eq "run refuses unclassified (BLIND 2)" "$(rc python3 -I "$MP" run --plan "$W/p4.json" --repo "$R" --out-dir "$W/o4")" 2

# ---- run: smoke passes, long not run, record fields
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
[ -s "$OUT/01.log" ] && grep -q 'mutants killed' "$OUT/01.log" && ok "unit log kept" || bad "unit log missing"
# determinism of the record over 3 runs
d1="$(echo "$REC" | jq1 "d['deterministic_sha256']")"
py run --plan "$W/p1.json" --repo "$R" --out-dir "$W/o1b" >/dev/null 2>&1; d2="$(jq1 "d['deterministic_sha256']" < "$W/o1b/record.json")"
py run --plan "$W/p1.json" --repo "$R" --out-dir "$W/o1c" >/dev/null 2>&1; d3="$(jq1 "d['deterministic_sha256']" < "$W/o1c/record.json")"
if [ "$d1" = "$d2" ] && [ "$d2" = "$d3" ] && [ -n "$d1" ]; then ok "record hash identical over 3 runs"; else bad "record hash not deterministic ($d1 $d2 $d3)"; fi

# ---- --set long and --set all
echo "$P2" > "$W/p2.json"
py run --plan "$W/p2.json" --repo "$R" --out-dir "$W/o2" --set long >/dev/null 2>&1
eq "run --set long ran the long unit" "$(jq1 "[x['path'] for x in d['results']]" < "$W/o2/record.json")" "['scripts/gates/cm_slow_mutation_test.sh']"
printf 'scripts/gates/cm_ok.sh\nscripts/gates/cm_slow.sh\n' > "$W/c4.txt"
py plan --repo "$R" --changed-file "$W/c4.txt" > "$W/p5.json"
py run --plan "$W/p5.json" --repo "$R" --out-dir "$W/o5" --set all >/dev/null 2>&1; r=$?
eq "run --set all exit"            "$r" 0
eq "run --set all verdict PASS and nothing left" "$(jq1 "(d['verdict'], d['not_run'], d['coverage'])" < "$W/o5/record.json")" "('PASS', [], 'all-listed-units')"

# ---- default set is smoke: the long unit is not run and is listed in not_run
py run --plan "$W/p5.json" --repo "$R" --out-dir "$W/o5s" >/dev/null 2>&1; r=$?
eq "run default set exit"          "$r" 0
eq "run default set: only smoke ran, long listed" "$(jq1 "([x['path'] for x in d['results']], d['not_run'])" < "$W/o5s/record.json")" "(['scripts/gates/cm_ok_mutation_test.sh'], [{'path': 'scripts/gates/cm_slow_mutation_test.sh', 'reason': 'outside --set smoke'}])"
# ---- repository-locating git variables of the caller are not passed to a unit
printf 'scripts/gates/cm_env.sh\n' > "$W/c11.txt"; py plan --repo "$R" --changed-file "$W/c11.txt" > "$W/p11.json"
GIT_DIR=/nonexistent/gitdir py run --plan "$W/p11.json" --repo "$R" --out-dir "$W/o11" >/dev/null 2>&1; r=$?
eq "GIT_* scrubbed for units"      "$r" 0
# ---- failing unit
printf 'scripts/gates/cm_bad.sh\n' > "$W/c6.txt"; py plan --repo "$R" --changed-file "$W/c6.txt" > "$W/p6.json"
py run --plan "$W/p6.json" --repo "$R" --out-dir "$W/o6" >/dev/null 2>&1; r=$?
eq "failing unit: exit 1"          "$r" 1
eq "failing unit: verdict FAIL"    "$(jq1 "d['verdict']" < "$W/o6/record.json")" FAIL
eq "check complete failure"        "$(rc python3 -I "$MP" check "$W/o6/record.json")" 1

# ---- hung unit is killed at the timer, nothing left running
printf 'scripts/gates/cm_hang.sh\n' > "$W/c7.txt"; py plan --repo "$R" --changed-file "$W/c7.txt" > "$W/p7.json"
export HANG_PID="$W/hang.pid"
timeout 30 python3 -I "$MP" run --plan "$W/p7.json" --repo "$R" --out-dir "$W/o7" --unit-timeout 1 >/dev/null 2>&1; r=$?
eq "hung unit: exit 1 within the harness limit" "$r" 1
eq "hung unit: verdict TIMEOUT"    "$(jq1 "d['results'][0]['verdict']" < "$W/o7/record.json" 2>/dev/null)" TIMEOUT
hp="$(cat "$HANG_PID" 2>/dev/null)"
if [ -n "$hp" ] && ! kill -0 "$hp" 2>/dev/null; then ok "hung unit process is gone"; else bad "hung unit still running (pid '$hp')"; fi

# ---- docs-only change: EMPTY, exit 3, never a pass
printf 'docs/readme.md\n' > "$W/c8.txt"; py plan --repo "$R" --changed-file "$W/c8.txt" > "$W/p8.json"
py run --plan "$W/p8.json" --repo "$R" --out-dir "$W/o8" >/dev/null 2>&1; r=$?
eq "nothing selected: exit 3"      "$r" 3
eq "nothing selected: verdict EMPTY" "$(jq1 "d['verdict']" < "$W/o8/record.json")" EMPTY
eq "check refuses EMPTY (exit 3, not 0)" "$(rc python3 -I "$MP" check "$W/o8/record.json")" 3

# ---- tampering
python3 -I - "$W/p1.json" "$W/p1t.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); d["smoke"] = []
json.dump(d, open(sys.argv[2], "w"))
PY
eq "tampered plan: BLIND 2"        "$(rc python3 -I "$MP" run --plan "$W/p1t.json" --repo "$R" --out-dir "$W/o9")" 2
eq "missing plan: BLIND 2"         "$(rc python3 -I "$MP" run --plan "$W/none.json" --repo "$R" --out-dir "$W/o9")" 2
python3 -I - "$W/o6/record.json" "$W/rec_t.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); d["verdict"] = "SMOKE-PASS"
json.dump(d, open(sys.argv[2], "w"))
PY
eq "edited record verdict: BLIND 2" "$(rc python3 -I "$MP" check "$W/rec_t.json")" 2
echo 'not json' > "$W/garbage.json"
eq "garbage record: BLIND 2"       "$(rc python3 -I "$MP" check "$W/garbage.json")" 2
eq "missing record: BLIND 2"       "$(rc python3 -I "$MP" check "$W/none.json")" 2

# ---- killed runner leaves a running record: INCOMPLETE (4), never a pass
printf 'scripts/gates/cm_nap.sh\n' > "$W/c10.txt"; py plan --repo "$R" --changed-file "$W/c10.txt" > "$W/p10.json"
python3 -I "$MP" run --plan "$W/p10.json" --repo "$R" --out-dir "$W/o10" >/dev/null 2>&1 &
RP=$!
sleep 1; kill -KILL "$RP" 2>/dev/null; wait "$RP" 2>/dev/null
eq "killed runner: record says running" "$(jq1 "d['status']" < "$W/o10/record.json")" running
eq "killed runner: check exit 4"   "$(rc python3 -I "$MP" check "$W/o10/record.json")" 4
sleep 4

# ---- unwired: nothing but the tool, its tests and docs refers to it; no release path does
ALLOW='^(scripts/review/mutation_plan\.py|tests/review/test_mutation_plan(_mutation)?\.sh|docs/scripts/(test_)?mutation_plan(_mutation)?\.md|docs/guides/mutation_smoke_set_guide\.md|docs/guides/README\.md|docs/scripts/README\.md|README\.md|CHANGELOG\.md|config/full_suite_manifest\.tsv|docs/superpowers/plans/2026-12-30-speed-waves-post-v74\.md)$'
if git -C "$ROOT" rev-parse --git-dir >/dev/null 2>&1; then
  refs="$(git -C "$ROOT" grep -l -e 'mutation_plan' -- . 2>/dev/null | sort)"
  stray="$(echo "$refs" | grep -v -E "$ALLOW")"
  [ -n "$refs" ] && ok "control needle: the grep sees the tool's own references" || bad "control needle: grep found nothing"
  [ -z "$stray" ] && ok "unwired: no other file refers to mutation_plan" || bad "wired: stray references: $stray"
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

echo "RESULT: pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
