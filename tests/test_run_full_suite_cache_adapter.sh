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

# ---- the worker pool (PR 136): the hooks sit on the PARENT-side start_unit/commit seams; shadow stays observation-only
R2=$T/r2; mkdir -p "$R2/tests" "$R2/config"
printf 'ceiling=0\nadopted_rows=0\n' > "$R2/config/full_suite_excluded_ratchet_baseline.txt"
for n in 1 2 3; do printf '#!/bin/sh\nsleep 1\nexit 0\n' > "$R2/tests/test_p$n.sh"; done
printf '#!/bin/sh\nexit 1\n' > "$R2/tests/test_p4.sh"
git init -q "$R2" && gitc "$R2" add -A && gitc "$R2" commit -q -m init
rr(){ env -i PATH=/usr/bin:/bin HOME="$T" nice -n 15 bash "$ENG/scripts/run_full_suite.sh" --root "$R2" "$@"; }
rr --generate-manifest --write >/dev/null 2>&1 || exit 2
printf 'tests/test_p*\tparallel\tfixture: private scratch only\n' > "$R2/config/full_suite_parallel_lanes.tsv"
gitc "$R2" add -A && gitc "$R2" commit -q -m manifest
go2(){ local o=$1; shift; rr --out "$T/$o" --allow-topology-gaps "$@" >"$T/$o.txt" 2>&1; RC=$?; RESULT=$(grep '^RESULT:' "$T/$o.txt" | sed 's/head=.*//'); }
go2 pj0 --jobs 2; PJ_RC=$RC; PJ_RES=$RESULT; PJ_V=$(verdicts pj0)
go2 pj_s --jobs 2 --cache shadow --cache-dir "$T/pcache"
[ "$RC" = "$PJ_RC" ] && [ "$RESULT" = "$PJ_RES" ] && [ "$(verdicts pj_s)" = "$PJ_V" ] && ok "--jobs 2 shadow: same exit status, RESULT line and verdicts as --jobs 2 without the cache" || ko "--jobs 2 shadow changed the result (rc $RC vs $PJ_RC)"
grep -q 'cache\[shadow\]: units=4 would-hit=0 would-miss=4' "$T/pj_s.txt" && ok "--jobs 2 shadow run 1: four records, all would-miss" || ko "--jobs 2 shadow run 1 summary"
go2 pj_s2 --jobs 2 --cache shadow --cache-dir "$T/pcache"
grep -q 'would-hit=' "$T/pj_s2.txt" && grep -q 'would-hit=[0-9]' "$T/pj_s2.txt" && [ "$RESULT" = "$PJ_RES" ] && ok "--jobs 2 shadow run 2: result unchanged" || ko "--jobs 2 shadow run 2"
[ "$(python3 -c "import json;print(sum(1 for l in open('$T/pj_s2/cache_adapter.jsonl') if 'unit' in __import__('json').loads(l)))")" = 4 ] && ok "--jobs 2: one record per unit, written by the parent (no duplicates)" || ko "--jobs 2 record count"
# the same units serially: same keys and predictions
go2 sr_s --cache shadow --cache-dir "$T/pcache2"
python3 - "$T/pj_s/cache_adapter.jsonl" "$T/sr_s/cache_adapter.jsonl" <<'PY' && ok "serial and --jobs 2 produce the same keys and fresh verdicts" || ko "serial vs --jobs 2 cache records differ"
import json,sys
k=lambda p: sorted((d["unit"],d["key"],d["fresh_verdict"]) for d in (d for d in map(json.loads,open(p)) if "unit" in d))
sys.exit(0 if k(sys.argv[1])==k(sys.argv[2]) else 1)
PY
# verify under --jobs 2 on an untouched store passes like off; a tainted window stores nothing
go2 pj_v --jobs 2 --cache verify --cache-dir "$T/pcache"
[ "$RC" = "$PJ_RC" ] && ok "--jobs 2 verify on a consistent store: exit status as without the cache" || ko "--jobs 2 verify (rc $RC vs $PJ_RC)"
# tainted window: a unit declared parallel that writes into the tree. Its window's units are NOT-RUN and leave no cache record.
R3=$T/r3; mkdir -p "$R3/tests" "$R3/config"
printf 'ceiling=0\nadopted_rows=0\n' > "$R3/config/full_suite_excluded_ratchet_baseline.txt"
printf '#!/bin/sh\nsleep 2\nexit 0\n' > "$R3/tests/test_q1.sh"
printf '#!/bin/sh\nsleep 1\necho x > %s/stray.txt\nexit 0\n' "$R3" > "$R3/tests/test_q2.sh"
printf '#!/bin/sh\nsleep 1\nexit 0\n' > "$R3/tests/test_q3.sh"
git init -q "$R3" && gitc "$R3" add -A && gitc "$R3" commit -q -m init
env -i PATH=/usr/bin:/bin HOME="$T" bash "$ENG/scripts/run_full_suite.sh" --root "$R3" --generate-manifest --write >/dev/null 2>&1 || exit 2
printf 'tests/test_q*\tparallel\tfixture: declared parallel for the taint test\n' > "$R3/config/full_suite_parallel_lanes.tsv"
gitc "$R3" add -A && gitc "$R3" commit -q -m manifest
env -i PATH=/usr/bin:/bin HOME="$T" nice -n 15 bash "$ENG/scripts/run_full_suite.sh" --root "$R3" --out "$T/tw" --allow-topology-gaps --jobs 3 --cache shadow --cache-dir "$T/tcache" >"$T/tw.txt" 2>&1
if grep -q 'IDENTITY CHANGED' "$T/tw.txt"; then
  python3 - "$T/tw/cache_adapter.jsonl" "$T/tw.txt" <<'PY' && ok "tainted window: every unit shown NOT-RUN has no cache record and nothing was stored" || ko "tainted window left a cache record"
import json,sys,re,os
recs=set(d["unit"] for d in map(json.loads,open(sys.argv[1])) if "unit" in d) if os.path.exists(sys.argv[1]) else set()
nr=set(re.findall(r"NOT-RUN (\S+)",open(sys.argv[2]).read()))
sys.exit(0 if nr and not (nr & recs) else 1)
PY
else ko "taint fixture: no identity change was seen"; fi

# N1 (review r2 of PR 135): a verdict from a MOVED tree is never stored. The adapter buffers appends until the end-of-run identity
# comparison is clean and the run was not interrupted.
chain_len(){ python3 -c "
import os,sys
p=sys.argv[1]
print(sum(1 for l in open(p) if l.strip()) if os.path.exists(p) else 0)" "$1/chain.jsonl"; }
# route A: dirty root at start; unit 1 changes the CONTENT of an already modified file (same status letters), unit 2 FAILs
RA=$T/ra; mkdir -p "$RA/tests" "$RA/config"
printf 'ceiling=0\nadopted_rows=0\n' > "$RA/config/full_suite_excluded_ratchet_baseline.txt"
printf 'v0\n' > "$RA/data.txt"
printf '#!/bin/sh\nprintf v2 > "%s/data.txt"\nexit 0\n' "$RA" > "$RA/tests/test_a1.sh"
printf '#!/bin/sh\nexit 1\n' > "$RA/tests/test_a2.sh"
git init -q "$RA" && gitc "$RA" add -A && gitc "$RA" commit -q -m init
env -i PATH=/usr/bin:/bin HOME="$T" bash "$ENG/scripts/run_full_suite.sh" --root "$RA" --generate-manifest --write >/dev/null 2>&1 || exit 2
gitc "$RA" add -A && gitc "$RA" commit -q -m manifest
printf 'v1\n' > "$RA/data.txt"   # dirty at start: the unit changes it again, the status letters stay " M"
env -i PATH=/usr/bin:/bin HOME="$T" nice -n 15 bash "$ENG/scripts/run_full_suite.sh" --root "$RA" --out "$T/na" --allow-topology-gaps --cache shadow --cache-dir "$T/nacache" >"$T/na.txt" 2>&1; NA_RC=$?
grep -q '^RESULT: FAIL.*identity changed' "$T/na.txt" && ok "N1 route A: the end-of-run identity check sees the content change (RESULT FAIL, identity changed)" || ko "N1 route A fixture did not end in an identity change: $(grep '^RESULT' "$T/na.txt" | cut -c1-160)"
[ "$(chain_len "$T/nacache")" = 0 ] && ok "N1 route A: nothing was stored in the cross-run store" || ko "N1 route A: $(chain_len "$T/nacache") entries stored from a moved tree"
# route B: clean root; SIGTERM while the "after" identity check is pending; the engine COPY sleeps there (production timing untouched)
RB=$T/rb; mkdir -p "$RB/tests" "$RB/config"
printf 'ceiling=0\nadopted_rows=0\n' > "$RB/config/full_suite_excluded_ratchet_baseline.txt"
printf '#!/bin/sh\necho x > "%s/stray.txt"\nexit 0\n' "$RB" > "$RB/tests/test_b1.sh"
git init -q "$RB" && gitc "$RB" add -A && gitc "$RB" commit -q -m init
env -i PATH=/usr/bin:/bin HOME="$T" bash "$ENG/scripts/run_full_suite.sh" --root "$RB" --generate-manifest --write >/dev/null 2>&1 || exit 2
gitc "$RB" add -A && gitc "$RB" commit -q -m manifest
E3=$T/eng3; mkdir -p "$E3/scripts"
cp "$ENG/scripts/run_full_suite.sh" "$E3/scripts/"; cp -r "$ENG/scripts/full_suite" "$E3/scripts/full_suite"; cp -r "$ENG/scripts/lib" "$E3/scripts/lib"
[ -d "$ENG/scripts/fastcycle" ] && cp -r "$ENG/scripts/fastcycle" "$E3/scripts/fastcycle"
python3 - "$E3/scripts/full_suite/run_full_suite.py" <<'PY' || exit 2
import sys
p=sys.argv[1]; s=open(p).read()
a='                    clean = check_identity(sorted(running), "after")'
if s.count(a)!=1: sys.exit("hook target count %d" % s.count(a))
b=('                    if os.environ.get("HX_TEST_SLEEP_MARK"):\n'
   '                        open(os.environ["HX_TEST_SLEEP_MARK"], "w").write(str(os.getpid()))\n'
   '                        time.sleep(30)\n'+a)
open(p,"w").write(s.replace(a,b))
PY
rm -f "$T/mark"
env -i PATH=/usr/bin:/bin HOME="$T" HX_TEST_SLEEP_MARK="$T/mark" nice -n 15 bash "$E3/scripts/run_full_suite.sh" --root "$RB" --out "$T/nb" --allow-topology-gaps --cache shadow --cache-dir "$T/nbcache" >"$T/nb.txt" 2>&1 &
NBP=$!
for _i in $(seq 1 200); do [ -s "$T/mark" ] && break; sleep 0.1; done
if [ -s "$T/mark" ]; then kill -TERM "$(cat "$T/mark")" 2>/dev/null; wait "$NBP" 2>/dev/null
  [ "$(chain_len "$T/nbcache")" = 0 ] && ok "N1 route B: SIGTERM during the after-identity check stores nothing" || ko "N1 route B: $(chain_len "$T/nbcache") entries stored by an interrupted run"
else kill "$NBP" 2>/dev/null; wait "$NBP" 2>/dev/null; ko "N1 route B fixture: the sleep hook was never reached"; fi
# one fixture per term of the engine's seal condition, so each term is load-bearing on its own
# route C (identity only): unit c0 does nothing, unit c1 commits (HEAD moves, the tree content is the same). c0's verdict is clean
# on its own; only the identity term of the seal condition keeps it out (review r3 P3: with a single tainted unit that term was invisible).
RC3=$T/rc3; mkdir -p "$RC3/tests" "$RC3/config"
printf 'ceiling=0\nadopted_rows=0\n' > "$RC3/config/full_suite_excluded_ratchet_baseline.txt"
printf '#!/bin/sh\nexit 0\n' > "$RC3/tests/test_c0.sh"   # P3: a clean unit BEFORE the commit, so the identity term is the only thing that can keep its verdict out
printf '#!/bin/sh\ngit -C "%s" -c user.email=a@b -c user.name=t commit -q --allow-empty -m moved\nexit 0\n' "$RC3" > "$RC3/tests/test_c1.sh"
git init -q "$RC3" && gitc "$RC3" add -A && gitc "$RC3" commit -q -m init
env -i PATH=/usr/bin:/bin HOME="$T" bash "$ENG/scripts/run_full_suite.sh" --root "$RC3" --generate-manifest --write >/dev/null 2>&1 || exit 2
gitc "$RC3" add -A && gitc "$RC3" commit -q -m manifest
env -i PATH=/usr/bin:/bin HOME="$T" nice -n 15 bash "$ENG/scripts/run_full_suite.sh" --root "$RC3" --out "$T/nc3" --allow-topology-gaps --cache shadow --cache-dir "$T/nc3cache" >"$T/nc3.txt" 2>&1
grep -q 'IDENTITY CHANGED\|identity changed' "$T/nc3.txt" && [ "$(chain_len "$T/nc3cache")" = 0 ] && ok "N1 route C: a HEAD move alone (same tree content) stores nothing" || ko "N1 route C: chain=$(chain_len "$T/nc3cache"); $(grep '^RESULT' "$T/nc3.txt" | cut -c1-120)"
# route D (tree only): a unit writes an ignored file: the identity stays, the tree state moves
RD=$T/rd; mkdir -p "$RD/tests" "$RD/config"
printf 'ceiling=0\nadopted_rows=0\n' > "$RD/config/full_suite_excluded_ratchet_baseline.txt"
printf 'junk/\n' > "$RD/.gitignore"
printf '#!/bin/sh\nmkdir -p "%s/junk" && echo x > "%s/junk/f"\nexit 0\n' "$RD" "$RD" > "$RD/tests/test_d1.sh"
git init -q "$RD" && gitc "$RD" add -A && gitc "$RD" commit -q -m init
env -i PATH=/usr/bin:/bin HOME="$T" bash "$ENG/scripts/run_full_suite.sh" --root "$RD" --generate-manifest --write >/dev/null 2>&1 || exit 2
gitc "$RD" add -A && gitc "$RD" commit -q -m manifest
env -i PATH=/usr/bin:/bin HOME="$T" nice -n 15 bash "$ENG/scripts/run_full_suite.sh" --root "$RD" --out "$T/nd" --allow-topology-gaps --cache shadow --cache-dir "$T/ndcache" >"$T/nd.txt" 2>&1
grep -q 'TREE CHANGED' "$T/nd.txt" && [ "$(chain_len "$T/ndcache")" = 0 ] && ok "N1 route D: a tree change alone (ignored file written) stores nothing" || ko "N1 route D: chain=$(chain_len "$T/ndcache"); $(grep '^RESULT' "$T/nd.txt" | cut -c1-120)"
# route E (interrupt only): SIGTERM at the same point, but the unit leaves the tree untouched
RE=$T/re; mkdir -p "$RE/tests" "$RE/config"
printf 'ceiling=0\nadopted_rows=0\n' > "$RE/config/full_suite_excluded_ratchet_baseline.txt"
printf '#!/bin/sh\nexit 0\n' > "$RE/tests/test_e1.sh"
git init -q "$RE" && gitc "$RE" add -A && gitc "$RE" commit -q -m init
env -i PATH=/usr/bin:/bin HOME="$T" bash "$ENG/scripts/run_full_suite.sh" --root "$RE" --generate-manifest --write >/dev/null 2>&1 || exit 2
gitc "$RE" add -A && gitc "$RE" commit -q -m manifest
rm -f "$T/mark"
env -i PATH=/usr/bin:/bin HOME="$T" HX_TEST_SLEEP_MARK="$T/mark" nice -n 15 bash "$E3/scripts/run_full_suite.sh" --root "$RE" --out "$T/ne" --allow-topology-gaps --cache shadow --cache-dir "$T/necache" >"$T/ne.txt" 2>&1 &
NEP=$!
for _i in $(seq 1 200); do [ -s "$T/mark" ] && break; sleep 0.1; done
if [ -s "$T/mark" ]; then kill -TERM "$(cat "$T/mark")" 2>/dev/null; wait "$NEP" 2>/dev/null
  [ "$(chain_len "$T/necache")" = 0 ] && grep -q 'resumed\|PASS' "$T/ne.txt" && ok "N1 route E: an interrupt alone (clean tree, clean identity) stores nothing" || ko "N1 route E: chain=$(chain_len "$T/necache")"
else kill "$NEP" 2>/dev/null; wait "$NEP" 2>/dev/null; ko "N1 route E fixture: the sleep hook was never reached"; fi
# P1 (review r3 of PR 135): SIGTERM while seal() waits for chain.lock (another process holds it) stops the seal, the entries are
# discarded, and the run still prints its RESULT line with the status an interrupted run has without the cache (PARTIAL-NOT-RUN, exit 4).
RS=$T/rs; mkdir -p "$RS/tests" "$RS/config"
printf 'ceiling=0\nadopted_rows=0\n' > "$RS/config/full_suite_excluded_ratchet_baseline.txt"
printf '#!/bin/sh\nexit 0\n' > "$RS/tests/test_s1.sh"; printf '#!/bin/sh\nexit 0\n' > "$RS/tests/test_s2.sh"
git init -q "$RS" && gitc "$RS" add -A && gitc "$RS" commit -q -m init
env -i PATH=/usr/bin:/bin HOME="$T" bash "$ENG/scripts/run_full_suite.sh" --root "$RS" --generate-manifest --write >/dev/null 2>&1 || exit 2
gitc "$RS" add -A && gitc "$RS" commit -q -m manifest
mkdir -p "$T/nscache"
python3 -I - "$T/nscache/chain.lock" <<'PY' &
import fcntl, os, sys, time
fd = os.open(sys.argv[1], os.O_RDWR | os.O_CREAT, 0o600); fcntl.flock(fd, fcntl.LOCK_EX); time.sleep(45)
PY
SHOLD=$!; sleep 1
env -i PATH=/usr/bin:/bin HOME="$T" HELIX_CACHE_LOCK_TIMEOUT_S=40 nice -n 15 bash "$ENG/scripts/run_full_suite.sh" --root "$RS" --out "$T/ns" --allow-topology-gaps --cache shadow --cache-dir "$T/nscache" >"$T/ns.txt" 2>&1 &
NSP=$!
for _i in $(seq 1 300); do grep -q '^--- non-PASS' "$T/ns.txt" 2>/dev/null && break; sleep 0.1; done
if grep -q '^--- non-PASS' "$T/ns.txt"; then
  sleep 1
  pkill -TERM -f "run_full_suite.py.*--out $T/ns" 2>/dev/null
  for _i in $(seq 1 150); do kill -0 "$NSP" 2>/dev/null || break; sleep 0.1; done
  if kill -0 "$NSP" 2>/dev/null; then pkill -KILL -f "run_full_suite.py.*--out $T/ns" 2>/dev/null; NS_HUNG=1; else NS_HUNG=0; fi
  wait "$NSP" 2>/dev/null; NS_RC=$?
  [ "$NS_HUNG" = 0 ] && [ "$NS_RC" = 4 ] && grep -q '^RESULT: PARTIAL-NOT-RUN' "$T/ns.txt" && ! grep -q Traceback "$T/ns.txt" && ok "P1: SIGTERM during seal (lock held elsewhere): no traceback, RESULT PARTIAL-NOT-RUN, exit 4" || ko "P1: SIGTERM during seal (hung=$NS_HUNG rc=$NS_RC; $(grep -c '^RESULT' "$T/ns.txt") RESULT line(s); $(grep -c Traceback "$T/ns.txt") traceback line(s))"
  [ "$(chain_len "$T/nscache")" = 0 ] && ok "P1: the interrupted seal stored nothing" || ko "P1: the interrupted seal stored entries"
else kill "$NSP" 2>/dev/null; wait "$NSP" 2>/dev/null; ko "P1 fixture: the run never reached the summary"; fi
kill "$SHOLD" 2>/dev/null; wait "$SHOLD" 2>/dev/null
# Q1/Q2 (review r4 of PR 135): the REAL engine is stopped (SIGTERM, then SIGKILL) in the seal window of a 3-entry batch with the lock FREE:
# the chain bytes are written, the head is not. An engine COPY wraps the adapter's fsync so that the chain fsync blocks (marker file
# = "the batch is in the window"); the unmodified engine then runs --cache verify on the same store: it must NOT read as TAMPERED.
E5=$T/eng5; mkdir -p "$E5/scripts"
cp "$ENG/scripts/run_full_suite.sh" "$E5/scripts/"; cp -r "$ENG/scripts/full_suite" "$E5/scripts/full_suite"; cp -r "$ENG/scripts/lib" "$E5/scripts/lib"
[ -d "$ENG/scripts/fastcycle" ] && cp -r "$ENG/scripts/fastcycle" "$E5/scripts/fastcycle"
cp "$E5/scripts/full_suite/verdict_cache_adapter.py" "$E5/scripts/full_suite/_real_adapter.py"
cat > "$E5/scripts/full_suite/verdict_cache_adapter.py" <<'PY'
import importlib.util, os, time
_sp = importlib.util.spec_from_file_location("_real_adapter", os.path.join(os.path.dirname(os.path.abspath(__file__)), "_real_adapter.py"))
_real = importlib.util.module_from_spec(_sp); _sp.loader.exec_module(_real)
_orig = _real._fsync
def _slow(fd):
    if os.readlink("/proc/self/fd/%d" % fd).endswith("chain.jsonl"):
        with open(os.environ["HX_WINDOW_MARK"], "w") as fh: fh.write(str(os.getpid()))
        time.sleep(30)
    return _orig(fd)
_real._fsync = _slow
make_adapter = _real.make_adapter
PY
RW=$T/rw; mkdir -p "$RW/tests" "$RW/config"
printf 'ceiling=0\nadopted_rows=0\n' > "$RW/config/full_suite_excluded_ratchet_baseline.txt"
for _n in 1 2 3; do printf '#!/bin/sh\nexit 0\n' > "$RW/tests/test_w$_n.sh"; done
git init -q "$RW" && gitc "$RW" add -A && gitc "$RW" commit -q -m init
env -i PATH=/usr/bin:/bin HOME="$T" bash "$ENG/scripts/run_full_suite.sh" --root "$RW" --generate-manifest --write >/dev/null 2>&1 || exit 2
gitc "$RW" add -A && gitc "$RW" commit -q -m manifest
for _sig in TERM KILL; do
  CW=$T/wcache$_sig; rm -f "$T/wmark$_sig"
  env -i PATH=/usr/bin:/bin HOME="$T" HX_WINDOW_MARK="$T/wmark$_sig" nice -n 15 bash "$E5/scripts/run_full_suite.sh" --root "$RW" --out "$T/w$_sig" --allow-topology-gaps --cache shadow --cache-dir "$CW" >"$T/w$_sig.txt" 2>&1 &
  WP=$!
  for _i in $(seq 1 300); do [ -s "$T/wmark$_sig" ] && break; sleep 0.1; done
  if [ -s "$T/wmark$_sig" ]; then
    kill -"$_sig" "$(cat "$T/wmark$_sig")" 2>/dev/null; wait "$WP" 2>/dev/null
    [ "$(chain_len "$CW")" -ge 2 ] && [ ! -s "$CW/chain.head" ] && ok "Q1 $_sig: the fixture stopped a batch of >=2 between the chain write and the head write" || ko "Q1 $_sig fixture: chain=$(chain_len "$CW") head=$(cat "$CW/chain.head" 2>/dev/null)"
    env -i PATH=/usr/bin:/bin HOME="$T" nice -n 15 bash "$ENG/scripts/run_full_suite.sh" --root "$RW" --out "$T/wv$_sig" --allow-topology-gaps --cache verify --cache-dir "$CW" >"$T/wv$_sig.txt" 2>&1; WRC=$?
    ! grep -q 'store=TAMPERED' "$T/wv$_sig.txt" && grep -q 'store=ok' "$T/wv$_sig.txt" && [ "$WRC" = 0 ] && grep -q '^RESULT: PASS' "$T/wv$_sig.txt" && ok "Q1 $_sig: the next verify run reads the store as ok and passes (exit 0)" || ko "Q1 $_sig: next run rc=$WRC $(grep -o 'store=[A-Za-z]*[^ ]*' "$T/wv$_sig.txt" | head -1)"
    grep -q 'store=ok' "$T/wv$_sig.txt" && ENGINE_ROOT="$ENG" python3 - "$CW" <<'PY' && ok "Q1 $_sig: the chain verifies after the next writer finished the batch" || ko "Q1 $_sig: chain does not verify"
import importlib.util, os, sys
sp = importlib.util.spec_from_file_location("a", os.path.join(os.environ.get("ENGINE_ROOT", os.getcwd()), "scripts/full_suite/verdict_cache_adapter.py"))
m = importlib.util.module_from_spec(sp); sp.loader.exec_module(m)
sys.exit(0 if m.verify_chain(sys.argv[1])[0] else 1)
PY
  else kill "$WP" 2>/dev/null; wait "$WP" 2>/dev/null; ko "Q1 $_sig fixture: the batch never reached the chain fsync"; fi
done
# control: a clean uninterrupted run does store (so "nothing stored" above is not an instrument that cannot see)
env -i PATH=/usr/bin:/bin HOME="$T" nice -n 15 bash "$ENG/scripts/run_full_suite.sh" --root "$R" --out "$T/nc" --allow-topology-gaps --cache shadow --cache-dir "$T/nccache" >"$T/nc.txt" 2>&1
[ "$(chain_len "$T/nccache")" -ge 1 ] && ok "N1 control: a clean uninterrupted run does store verdicts" || ko "N1 control: a clean run stored nothing"

# N4 (review r2 of PR 135): before_unit runs at the pool's start seam, BEFORE the unit; after_unit at commit, AFTER it. An engine COPY
# carries a recording proxy around the real adapter and the unit appends to the same order file (a path outside the root); a hook
# moved to the commit seam (key taken after the unit) shows up as "unit, before, after".
E4=$T/eng4; mkdir -p "$E4/scripts"
cp "$ENG/scripts/run_full_suite.sh" "$E4/scripts/"; cp -r "$ENG/scripts/full_suite" "$E4/scripts/full_suite"; cp -r "$ENG/scripts/lib" "$E4/scripts/lib"
[ -d "$ENG/scripts/fastcycle" ] && cp -r "$ENG/scripts/fastcycle" "$E4/scripts/fastcycle"
cp "$E4/scripts/full_suite/verdict_cache_adapter.py" "$E4/scripts/full_suite/_real_adapter.py"
cat > "$E4/scripts/full_suite/verdict_cache_adapter.py" <<'PY'
import importlib.util, os
_sp = importlib.util.spec_from_file_location("_real_adapter", os.path.join(os.path.dirname(os.path.abspath(__file__)), "_real_adapter.py"))
_real = importlib.util.module_from_spec(_sp); _sp.loader.exec_module(_real)
class _Proxy:
    def __init__(self, ad): self._ad = ad
    def _log(self, w):
        with open(os.environ["HX_ORDER_FILE"], "a") as fh: fh.write(w + "\n")
    def before_unit(self, u):
        __import__("time").sleep(float(os.environ.get("HX_BEFORE_DELAY", "0")))  # P5: a before_unit moved behind pool.start logs AFTER the unit
        self._log("before"); return self._ad.before_unit(u)
    def after_unit(self, *a): self._log("after"); return self._ad.after_unit(*a)
    def __getattr__(self, n): return getattr(self._ad, n)
def make_adapter(*a, **k): return _Proxy(_real.make_adapter(*a, **k))
PY
RO=$T/ro; mkdir -p "$RO/tests" "$RO/config"
printf 'ceiling=0\nadopted_rows=0\n' > "$RO/config/full_suite_excluded_ratchet_baseline.txt"
printf '#!/bin/sh\necho unit >> "%s"\nexit 0\n' "$T/order" > "$RO/tests/test_o1.sh"
git init -q "$RO" && gitc "$RO" add -A && gitc "$RO" commit -q -m init
env -i PATH=/usr/bin:/bin HOME="$T" bash "$ENG/scripts/run_full_suite.sh" --root "$RO" --generate-manifest --write >/dev/null 2>&1 || exit 2
gitc "$RO" add -A && gitc "$RO" commit -q -m manifest
for _j in "" "--jobs 2"; do
  rm -f "$T/order" "$T/order_o"
  env -i PATH=/usr/bin:/bin HOME="$T" HX_ORDER_FILE="$T/order" HX_BEFORE_DELAY=1 nice -n 15 bash "$E4/scripts/run_full_suite.sh" --root "$RO" --out "$T/o1${_j// /_}" --allow-topology-gaps --cache shadow --cache-dir "$T/ocache${_j// /_}" $_j >"$T/o1.txt" 2>&1
  [ "$(tr '\n' ' ' < "$T/order" 2>/dev/null)" = "before unit after " ] && ok "N4 pool seams${_j:+ ($_j)}: before_unit precedes the unit, after_unit follows it" || ko "N4 pool seams${_j:+ ($_j)}: order was '$(tr '\n' ' ' < "$T/order" 2>/dev/null)'"
done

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

# ---- S12: --affected-base (affected-set prediction, observation only) and the release path refusing the cache
for rel in "--cache shadow" "--cache verify" "--affected-base HEAD --cache shadow"; do
  # shellcheck disable=SC2086
  runner --out "$T/rel" --include-heavy $rel --allow-topology-gaps >"$T/rel.txt" 2>&1; XRC=$?
  [ "$XRC" = 2 ] && [ ! -s "$T/rel/results.jsonl" ] && grep -q 'release' "$T/rel.txt" && ok "release path (--include-heavy $rel): refused, exit 2, no unit ran" || ko "release path accepted $rel (rc $XRC)"
done
runner --out "$T/ab0" --affected-base HEAD >"$T/ab0.txt" 2>&1; [ $? = 2 ] && ok "--affected-base without --cache is refused (exit 2)" || ko "--affected-base alone must be refused"
runner --out "$T/ab1" --cache shadow --cache-dir "$T/abc" --affected-base no-such-ref-zz >"$T/ab1.txt" 2>&1; [ $? = 2 ] && ok "--affected-base with an unresolvable ref is refused (exit 2)" || ko "bad --affected-base ref must be refused"
R4=$T/r4; mkdir -p "$R4/tests" "$R4/config" "$R4/data"
printf 'ceiling=0\nadopted_rows=0\n' > "$R4/config/full_suite_excluded_ratchet_baseline.txt"
printf '#!/bin/sh\nexit 0\n' > "$R4/tests/test_x.sh"
printf '#!/bin/sh\ntest -e %s\n' "$T/flag4" > "$R4/tests/test_z.sh"
printf 'a\n' > "$R4/data/a.txt"; printf 'o\n' > "$R4/other.txt"
printf '{"schema": 1, "units": {"tests/test_x.sh": {"inputs": ["data/"]}, "tests/test_z.sh": {"inputs": ["data/"]}}}\n' > "$R4/config/gate_inputs_map.json"
git init -q "$R4" && gitc "$R4" add -A && gitc "$R4" commit -q -m init
env -i PATH=/usr/bin:/bin HOME="$T" bash "$ENG/scripts/run_full_suite.sh" --root "$R4" --generate-manifest --write >/dev/null 2>&1 || exit 2
gitc "$R4" add -A && gitc "$R4" commit -q -m manifest
printf 'o2\n' > "$R4/other.txt"   # a change no declared input covers
rr4(){ local o=$1; shift; env -i PATH=/usr/bin:/bin HOME="$T" nice -n 15 bash "$ENG/scripts/run_full_suite.sh" --root "$R4" --out "$T/$o" --allow-topology-gaps "$@" >"$T/$o.txt" 2>&1; RC=$?; RESULT=$(grep '^RESULT:' "$T/$o.txt" | sed 's/head=.*//'); }
rr4 a_off; A_RC=$RC; A_RES=$RESULT; A_V=$(verdicts a_off)
rr4 a_sh --cache shadow --cache-dir "$T/a_cache" --affected-base HEAD
[ "$RC" = "$A_RC" ] && [ "$RESULT" = "$A_RES" ] && [ "$(verdicts a_sh)" = "$A_V" ] && ok "affected shadow: same exit status, RESULT line and verdicts as without it" || ko "affected shadow changed the result (rc $RC vs $A_RC)"
grep -q 'affected\[shadow\]: units=2 would-run=0 would-skip=2 affected-disagreements=1' "$T/a_sh.txt" && ok "affected shadow: both units would be skipped; the failing one is the recorded disagreement" || ko "affected shadow summary: $(grep 'affected\[' "$T/a_sh.txt")"
rr4 a_ve --cache verify --cache-dir "$T/a_cache2" --affected-base HEAD
[ "$RC" = 1 ] && case "$RESULT" in "RESULT: FAIL (verdict-cache verify:"*affected-set*) true;; *) false;; esac && ok "affected verify: a would-skip unit that FAILs fresh fails the run" || ko "affected verify (rc $RC; $RESULT)"
: > "$T/flag4"
rr4 a_ok --cache shadow --cache-dir "$T/a_cache3" --affected-base HEAD
grep -q 'would-skip=2 affected-disagreements=0' "$T/a_ok.txt" && ok "affected shadow: zero disagreements when the skipped units pass fresh" || ko "affected shadow zero-disagreement case"
printf 'a2\n' > "$R4/data/a.txt"   # now a declared input changed
rr4 a_in --cache shadow --cache-dir "$T/a_cache3" --affected-base HEAD
grep -q 'would-run=2 would-skip=0' "$T/a_in.txt" && ok "affected shadow: a change inside a declared input makes both units would-run" || ko "affected shadow input change: $(grep 'affected\[' "$T/a_in.txt")"
gitc "$R4" checkout -q -- data/a.txt; printf 'n\n' > "$R4/data/new.txt"   # only an UNTRACKED file inside a declared input dir
rr4 a_un --cache shadow --cache-dir "$T/a_cache3" --affected-base HEAD
grep -q 'would-run=2 would-skip=0' "$T/a_un.txt" && ok "affected shadow: an untracked file inside a declared input makes both units would-run" || ko "affected shadow untracked file: $(grep 'affected\[' "$T/a_un.txt")"

rm -f "$R4/data/new.txt"
gitc "$R4" mv data/a.txt moved_a.txt   # a RENAME out of a declared input: git lists only the new path unless told otherwise
rr4 a_rn --cache shadow --cache-dir "$T/a_cache3" --affected-base HEAD
grep -q 'would-run=2 would-skip=0' "$T/a_rn.txt" && ok "affected shadow: a rename out of a declared input makes both units would-run (--no-renames)" || ko "affected shadow rename: $(grep 'affected\[' "$T/a_rn.txt")"
gitc "$R4" mv moved_a.txt data/a.txt
rr4 a_snap --snapshot --cache shadow --cache-dir "$T/a_cache4" --affected-base HEAD
[ "$RC" = 2 ] && grep -q 'affected-base cannot be combined with --snapshot' "$T/a_snap.txt" && [ ! -s "$T/a_snap/results.jsonl" ] && ok "--affected-base with --snapshot is refused (exit 2), no unit ran" || ko "--snapshot with --affected-base (rc $RC)"
rr4 a_esc --cache shadow --cache-dir "$T/a_cache5" --affected-base HEAD --include-heavy
[ "$RC" = 2 ] && [ ! -s "$T/a_esc/results.jsonl" ] && ok "release path with cache flags still refused (exit 2)" || ko "release path accepted cache flags (rc $RC)"

# ---- review R2-1 (round 2): the changed set must not be hidden by the work-tree config or by a submodule / symlink shape.
# A fresh root R5: unit tests/test_x.sh declares data/ ; every shape below must leave BOTH units would-run (a would-skip is the bug).
SUBSRC=$T/subsrc; mkdir -p "$SUBSRC"; printf 's\n' > "$SUBSRC/lib.txt"; git init -q "$SUBSRC" && gitc "$SUBSRC" add -A && gitc "$SUBSRC" commit -q -m s
R5=$T/r5; mkdir -p "$R5/tests" "$R5/config" "$R5/data"
printf 'ceiling=0\nadopted_rows=0\n' > "$R5/config/full_suite_excluded_ratchet_baseline.txt"
printf '#!/bin/sh\nexit 0\n' > "$R5/tests/test_x.sh"; chmod 644 "$R5/tests/test_x.sh"
printf '#!/bin/sh\nexit 0\n' > "$R5/tests/test_z.sh"
printf 'a\n' > "$R5/data/a.txt"; printf 'o\n' > "$R5/other.txt"; printf 't\n' > "$R5/target.txt"; ln -s target.txt "$R5/lnk.txt"; ln -s data "$R5/lnkdir"
git init -q "$R5"; git -C "$R5" -c protocol.file.allow=always submodule add -q "$SUBSRC" sub >/dev/null 2>&1 || exit 2
printf '{"schema": 1, "units": {"tests/test_x.sh": {"inputs": ["lnk.txt", "sub/lib.txt"]}, "tests/test_z.sh": {"inputs": ["lnkdir", "sub/lib.txt"]}}}\n' > "$R5/config/gate_inputs_map.json"
gitc "$R5" add -A && gitc "$R5" commit -q -m init
env -i PATH=/usr/bin:/bin HOME="$T" bash "$ENG/scripts/run_full_suite.sh" --root "$R5" --generate-manifest --write >/dev/null 2>&1 || exit 2
gitc "$R5" add -A && gitc "$R5" commit -q -m manifest
rr5(){ local o=$1; shift; env -i PATH=/usr/bin:/bin HOME="$T" nice -n 15 bash "$ENG/scripts/run_full_suite.sh" --root "$R5" --out "$T/$o" --allow-topology-gaps --cache shadow --cache-dir "$T/$o.cache" --affected-base HEAD "$@" >"$T/$o.txt" 2>&1; RC=$?; }
rr5 b_ctl   # control: nothing changed -> both would-skip (the instrument can see a would-skip at all)
grep -q 'would-run=0 would-skip=2' "$T/b_ctl.txt" && ok "R2 control: an unchanged tree is would-skip for both units" || ko "R2 control: $(grep 'affected\[' "$T/b_ctl.txt")"
printf 't2\n' > "$R5/target.txt"   # the symlink TARGET of declared input lnk.txt
rr5 b_ln
grep -q 'would-run=1 would-skip=1' "$T/b_ln.txt" && ok "R2-1: editing the target of a symlinked declared input makes that unit would-run" || ko "R2-1 symlink target: $(grep 'affected\[' "$T/b_ln.txt")"
gitc "$R5" checkout -q -- target.txt
printf 'a2\n' > "$R5/data/a.txt"   # a file inside the directory that declared input lnkdir points at
rr5 b_ld
grep -q 'would-run=1 would-skip=1' "$T/b_ld.txt" && ok "R2-1: editing a file under the target of a symlinked declared directory makes that unit would-run" || ko "R2-1 symlink dir: $(grep 'affected\[' "$T/b_ld.txt")"
gitc "$R5" checkout -q -- data/a.txt
printf 'u\n' > "$R5/sub/untracked_in_sub.txt"   # a new UNTRACKED file in the submodule that holds a declared input
rr5 b_su
grep -q 'would-run=2 would-skip=0' "$T/b_su.txt" && ok "R2-1: a new untracked file in a submodule holding a declared input makes both units would-run" || ko "R2-1 submodule untracked: $(grep 'affected\[' "$T/b_su.txt")"
rm -f "$R5/sub/untracked_in_sub.txt"
gitc "$R5" config -f .gitmodules submodule.sub.ignore all; gitc "$R5" config submodule.sub.ignore all   # ignore=all hides a dirty submodule from a plain git status
printf 'u\n' > "$R5/sub/untracked_in_sub.txt"; printf 'm\n' >> "$R5/sub/lib.txt"
rr5 b_ig
grep -q 'would-run=2 would-skip=0' "$T/b_ig.txt" && ok "R2-1: submodule.<name>.ignore=all does not hide a changed submodule (--ignore-submodules=none)" || ko "R2-1 ignore=all: $(grep 'affected\[' "$T/b_ig.txt")"
git -C "$R5/sub" checkout -q -- lib.txt; rm -f "$R5/sub/untracked_in_sub.txt"
gitc "$R5" config --unset submodule.sub.ignore; gitc "$R5" checkout -q -- .gitmodules
gitc "$R5" config core.fileMode false; chmod 755 "$R5/tests/test_x.sh"   # an exec-bit flip is invisible while core.fileMode=false
rr5 b_fm
grep -q 'would-run=1 would-skip=1' "$T/b_fm.txt" && ok "R2-1: core.fileMode=false does not hide an exec-bit change of a unit script (-c core.fileMode=true)" || ko "R2-1 fileMode: $(grep 'affected\[' "$T/b_fm.txt")"
chmod 644 "$R5/tests/test_x.sh"; gitc "$R5" config --unset core.fileMode
# refusal ordering (round 2): the release-path refusal comes first, then the missing --cache, then the ref check
runner --out "$T/o1" --include-heavy --affected-base no-such-ref-zz --allow-topology-gaps >"$T/o1.txt" 2>&1; XRC=$?
[ "$XRC" = 2 ] && grep -q 'release' "$T/o1.txt" && ! grep -q 'does not resolve' "$T/o1.txt" && ok "refusal order: --include-heavy + a bad ref is refused for the release path, before the ref is looked at" || ko "refusal order heavy (rc $XRC): $(head -3 "$T/o1.txt")"
runner --out "$T/o2" --affected-base no-such-ref-zz --allow-topology-gaps >"$T/o2.txt" 2>&1; XRC=$?
[ "$XRC" = 2 ] && grep -q 'needs --cache' "$T/o2.txt" && ! grep -q 'does not resolve' "$T/o2.txt" && ok "refusal order: --affected-base without --cache + a bad ref is refused for the missing --cache, before the ref is looked at" || ko "refusal order cache (rc $XRC): $(head -3 "$T/o2.txt")"
runner --out "$T/o3" --cache shadow --cache-dir "$T/o3c" --affected-base no-such-ref-zz --allow-topology-gaps >"$T/o3.txt" 2>&1; XRC=$?
[ "$XRC" = 2 ] && grep -q 'does not resolve' "$T/o3.txt" && [ ! -s "$T/o3/results.jsonl" ] && ok "refusal order: with the cache flags valid, a bad ref is refused (exit 2), no unit ran" || ko "refusal order ref (rc $XRC)"

echo "passed=$pass failed=$fail"
[ "$fail" = 0 ]
