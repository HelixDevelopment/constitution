#!/usr/bin/env bash
# tests/test_run_full_suite_cache_adapter.sh -- the --cache hook of the REAL full-suite engine on a synthetic git root
# (CON-PENDING-CACHE-ADAPTER). Oracle: SPECIFIED (docs/guides/full_suite_verdict_cache_adapter.md): --cache off/shadow never change a
# result or the exit status; verify fails the run on a would-hit whose fresh result differs, and on a tampered store; `use` is refused.
# EVIDENCE CLASS  gate-logic only (section 11.4.289): the units are fake scripts under mktemp. EXIT 0 all pass, 1 any FAIL line, 2 setup error.
# The engine tree under test is $ENGINE_ROOT when set (the paired mutation test points it at a mutated copy), else this checkout.
set -u
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd) || exit 2
ENG=${ENGINE_ROOT:-$HERE}
T=$(mktemp -d) || exit 2
: "${T:?}"
. "$HERE/scripts/lib/safe_rm.sh" || exit 2
cleanup() { TMPDIR="$(dirname "$T")" safe_rm_rf "${T:?}" >/dev/null 2>&1; }
trap cleanup EXIT
pass=0; fail=0
ok(){ pass=$((pass+1)); echo "ok   $1"; }
ko(){ fail=$((fail+1)); echo "FAIL $1"; }
gitc(){ git -C "$1" -c user.email=a@b -c user.name=t "${@:2}"; }
R=$T/r; FLAG=$T/flag; CD=$T/cache
mkdir -p "$R/tests" "$R/config"
printf 'ceiling=0\nadopted_rows=0\n' > "$R/config/full_suite_excluded_ratchet_baseline.txt"
printf '#!/bin/sh\nexit 0\n' > "$R/tests/test_x.sh"
printf '#!/bin/sh\ntest -e %s\n' "$FLAG" > "$R/tests/test_z.sh"   # reads an input the key cannot see: the flag file
git init -q "$R" && gitc "$R" add -A && gitc "$R" commit -q -m init
runner(){ env -i PATH=/usr/bin:/bin HOME="$T" nice -n 15 bash "$ENG/scripts/run_full_suite.sh" --root "$R" "$@"; }
runner --generate-manifest --write >/dev/null 2>&1 || exit 2
gitc "$R" add -A && gitc "$R" commit -q -m manifest
go(){ # name outdirname args... : sets RC, RESULT (the RESULT line) and OUT
  local n=$1 o=$2; shift 2
  runner --out "$T/$o" --allow-topology-gaps "$@" >"$T/$o.txt" 2>&1; RC=$?
  RESULT=$(grep '^RESULT:' "$T/$o.txt" | sed 's/head=.*//'); }
verdicts(){ python3 -c "
import json,sys
print(sorted((d['path'],d['verdict']) for d in map(json.loads,open('$T/$1/results.jsonl'))))"; }

runner --cache use --out "$T/u" >/dev/null 2>&1; [ $? = 2 ] && ok "--cache use is refused (exit 2)" || ko "--cache use must be refused"
runner --cache bogus --out "$T/u2" >/dev/null 2>&1; [ $? = 2 ] && ok "--cache bogus is refused (exit 2)" || ko "--cache bogus must be refused"

go off off1; OFF_RC=$RC; OFF_RES=$RESULT; OFF_V=$(verdicts off1)
[ ! -e "$CD" ] && [ ! -e "$T/off1/cache_adapter.jsonl" ] && ok "off: no cache dir, no report" || ko "off wrote cache files"

go s1 s1 --cache shadow --cache-dir "$CD"
[ "$RC" = "$OFF_RC" ] && [ "$RESULT" = "$OFF_RES" ] && [ "$(verdicts s1)" = "$OFF_V" ] && ok "shadow run 1: same exit status, RESULT line and per-unit verdicts as off" || ko "shadow changed the result (rc $RC vs $OFF_RC)"
grep -q 'cache\[shadow\]: units=2 would-hit=0 would-miss=2' "$T/s1.txt" && ok "shadow run 1: all would-miss (empty store)" || ko "shadow run 1 summary"
go s2 s2 --cache shadow --cache-dir "$CD"
[ "$RC" = "$OFF_RC" ] && [ "$RESULT" = "$OFF_RES" ] && ok "shadow run 2: result still identical to off" || ko "shadow run 2 changed the result"
grep -q 'would-hit=2 would-miss=0' "$T/s2.txt" && ok "shadow run 2: would-hit on the unchanged tree" || ko "shadow run 2 should be would-hit"
grep -q 'no verdict was reused' "$T/s2.txt" && ok "summary states that nothing was reused" || ko "summary lacks the no-reuse statement"

# the unit whose result depends on a file the key cannot see: flag appears => same key, different fresh result
: > "$FLAG"
go sh3 sh3 --cache shadow --cache-dir "$CD"
grep -q 'disagreements=1' "$T/sh3.txt" && ok "shadow: the disagreement is recorded" || ko "shadow did not record the disagreement"
go off2 off2; [ "$RC" = "$(go sh4 sh4 --cache shadow --cache-dir "$CD"; echo $RC)" ] && ok "shadow: exit status unchanged by the disagreement" || ko "shadow changed the exit status on a disagreement"
go v1 v1 --cache verify --cache-dir "$CD"
[ "$RC" = 1 ] && grep -q 'disagreements=1' "$T/v1.txt" && ok "verify: a would-hit with a different fresh result fails the run (exit 1)" || ko "verify did not fail on the disagreement (rc $RC)"
rm -f "$FLAG"

# tamper: flip the first stored verdict
python3 - "$CD/chain.jsonl" <<'PY'
import sys,json
p=sys.argv[1]; L=open(p).read().splitlines(); d=json.loads(L[0]); d["verdict"]="PASS" if d["verdict"]=="FAIL" else "FAIL"
L[0]=json.dumps(d,sort_keys=True); open(p,"w").write("\n".join(L)+"\n")
PY
go sh5 sh5 --cache shadow --cache-dir "$CD"
[ "$RC" = "$OFF_RC" ] && grep -q 'store=TAMPERED' "$T/sh5.txt" && ok "shadow: tampered store reported, exit status unchanged" || ko "shadow with a tampered store (rc $RC)"
go v2 v2 --cache verify --cache-dir "$CD"
[ "$RC" = 1 ] && grep -q 'store=TAMPERED' "$T/v2.txt" && ok "verify: a tampered store fails the run" || ko "verify with a tampered store (rc $RC)"

echo "passed=$pass failed=$fail"
[ "$fail" = 0 ]
