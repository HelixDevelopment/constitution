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
go off2 off2; OFF2_RC=$RC; OFF2_RES=$RESULT
case "$OFF2_RES" in "RESULT: PASS"*) ok "control: with the flag present a plain run passes ($OFF2_RC)";; *) ko "control run should pass: $OFF2_RES";; esac
go sh3 sh3 --cache shadow --cache-dir "$CD"
grep -q 'disagreements=1' "$T/sh3.txt" && ok "shadow: the disagreement is recorded" || ko "shadow did not record the disagreement"
[ "$RC" = "$OFF2_RC" ] && [ "$RESULT" = "$OFF2_RES" ] && ok "shadow: exit status and RESULT line unchanged by the disagreement" || ko "shadow changed the result on a disagreement ($RC / $RESULT)"
go v1 v1 --cache verify --cache-dir "$CD"
[ "$RC" = 1 ] && grep -q 'disagreements=1' "$T/v1.txt" && ok "verify: a would-hit with a different fresh result fails the run (exit 1)" || ko "verify did not fail on the disagreement (rc $RC)"
case "$RESULT" in "RESULT: FAIL (verdict-cache verify:"*) ok "verify: the RESULT line says FAIL, agreeing with the exit status (review F1)";; *) ko "verify RESULT line disagrees with exit 1: $RESULT";; esac
[ "$(grep -c '^RESULT: PASS' "$T/v1.txt")" = 0 ] && ok "verify: no PASS RESULT line is printed" || ko "verify printed a PASS RESULT line"
rm -f "$FLAG"

# review F2: a cache dir inside the repository would change the tree under test: refused before any unit runs
for d in "$R/cachedir"; do
  runner --out "$T/in1" --cache shadow --cache-dir "$d" --allow-topology-gaps >"$T/in1.txt" 2>&1; IRC=$?
  [ "$IRC" = 2 ] && [ ! -s "$T/in1/results.jsonl" ] && grep -q 'outside the repository' "$T/in1.txt" && ok "cache dir inside the root: exit 2, no unit ran" || ko "in-root cache dir (rc $IRC)"
done
env -i PATH=/usr/bin:/bin HOME="$T" HELIX_FULL_SUITE_CACHE_DIR="$R/envdir" nice -n 15 bash "$ENG/scripts/run_full_suite.sh" --root "$R" --out "$T/in2" --cache verify --allow-topology-gaps >"$T/in2.txt" 2>&1; [ $? = 2 ] && ok "HELIX_FULL_SUITE_CACHE_DIR inside the root: exit 2" || ko "env cache dir inside the root"
# an unreadable chain (a directory where chain.jsonl belongs): shadow is unchanged, no traceback; verify fails with a FAIL line
CD2=$T/cache2; mkdir -p "$CD2/chain.jsonl"
go off3 off3; O3=$RC; O3R=$RESULT
go sh6 sh6 --cache shadow --cache-dir "$CD2"
[ "$RC" = "$O3" ] && [ "$RESULT" = "$O3R" ] && ! grep -q Traceback "$T/sh6.txt" && ok "shadow: unreadable store: result unchanged, no traceback" || ko "shadow with an unreadable store (rc $RC)"
go v3 v3 --cache verify --cache-dir "$CD2"
[ "$RC" = 1 ] && ! grep -q Traceback "$T/v3.txt" && ok "verify: unreadable store fails the run, no traceback" || ko "verify with an unreadable store (rc $RC)"
# an unwritable report: a directory where cache_adapter.jsonl belongs
mkdir -p "$T/ur/cache_adapter.jsonl"
go sh7 ur --cache shadow --cache-dir "$T/cache3"
[ "$RC" = "$O3" ] && ! grep -q Traceback "$T/ur.txt" && ok "shadow: unwritable report: result unchanged, no traceback" || ko "shadow with an unwritable report (rc $RC)"
# another process holding chain.lock: bounded wait, result unchanged
mkdir -p "$T/cache4"
python3 -I - "$T/cache4/chain.lock" <<'PY' &
import fcntl, os, sys, time
fd = os.open(sys.argv[1], os.O_RDWR | os.O_CREAT, 0o600); fcntl.flock(fd, fcntl.LOCK_EX); time.sleep(40)
PY
HOLD=$!; sleep 1
HELIX_CACHE_LOCK_TIMEOUT_S=1 go sh8 sh8 --cache shadow --cache-dir "$T/cache4"
kill "$HOLD" 2>/dev/null; wait "$HOLD" 2>/dev/null
[ "$RC" = "$O3" ] && grep -q 'store-write-fault=lock timeout' "$T/sh8.txt" && ok "shadow: a held chain.lock times out, is reported, and changes nothing" || ko "shadow with a held lock (rc $RC)"

# an adapter module that cannot even be loaded (a copy of the engine whose adapter raises on import): shadow is unchanged, verify fails
E2=$T/eng2; mkdir -p "$E2/scripts"
cp "$ENG/scripts/run_full_suite.sh" "$E2/scripts/"; cp -r "$ENG/scripts/full_suite" "$E2/scripts/full_suite"; cp -r "$ENG/scripts/lib" "$E2/scripts/lib"
[ -d "$ENG/scripts/fastcycle" ] && cp -r "$ENG/scripts/fastcycle" "$E2/scripts/fastcycle"
printf 'raise RuntimeError("broken adapter")\n' > "$E2/scripts/full_suite/verdict_cache_adapter.py"
env -i PATH=/usr/bin:/bin HOME="$T" nice -n 15 bash "$E2/scripts/run_full_suite.sh" --root "$R" --out "$T/bk1" --allow-topology-gaps --cache shadow --cache-dir "$T/cache5" >"$T/bk1.txt" 2>&1; BRC=$?
BRES=$(grep '^RESULT:' "$T/bk1.txt" | sed 's/head=.*//')
[ "$BRC" = "$O3" ] && [ "$BRES" = "$O3R" ] && ! grep -q Traceback "$T/bk1.txt" && grep -q 'adapter unavailable' "$T/bk1.txt" && ok "shadow: an adapter that cannot load is reported and changes nothing" || ko "shadow with a broken adapter (rc $BRC)"
env -i PATH=/usr/bin:/bin HOME="$T" nice -n 15 bash "$E2/scripts/run_full_suite.sh" --root "$R" --out "$T/bk2" --allow-topology-gaps --cache verify --cache-dir "$T/cache5" >"$T/bk2.txt" 2>&1; BRC=$?
[ "$BRC" = 1 ] && grep -q '^RESULT: FAIL (verdict-cache verify: adapter unavailable' "$T/bk2.txt" && ok "verify: an adapter that cannot load fails the run, RESULT says FAIL" || ko "verify with a broken adapter (rc $BRC)"

# tamper: flip the first stored verdict (flag absent again, so the fresh results equal off's)
python3 - "$CD/chain.jsonl" <<'PY'
import sys,json
p=sys.argv[1]; L=open(p).read().splitlines(); d=json.loads(L[0]); d["verdict"]="PASS" if d["verdict"]=="FAIL" else "FAIL"
L[0]=json.dumps(d,sort_keys=True); open(p,"w").write("\n".join(L)+"\n")
PY
go sh5 sh5 --cache shadow --cache-dir "$CD"
[ "$RC" = "$O3" ] && [ "$RESULT" = "$O3R" ] && grep -q 'store=TAMPERED' "$T/sh5.txt" && ok "shadow: tampered store reported, exit status and RESULT unchanged" || ko "shadow with a tampered store (rc $RC)"
go v2 v2 --cache verify --cache-dir "$CD"
[ "$RC" = 1 ] && grep -q 'store=TAMPERED' "$T/v2.txt" && case "$RESULT" in "RESULT: FAIL (verdict-cache verify:"*) true;; *) false;; esac && ok "verify: a tampered store fails the run, RESULT says FAIL" || ko "verify with a tampered store (rc $RC; $RESULT)"

echo "passed=$pass failed=$fail"
[ "$fail" = 0 ]
