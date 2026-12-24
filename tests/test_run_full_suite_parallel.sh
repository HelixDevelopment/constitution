#!/usr/bin/env bash
# tests/test_run_full_suite_parallel.sh -- the parallel worker pool of scripts/full_suite/run_full_suite.py
# (--jobs auto|N, config/full_suite_parallel_lanes.tsv; CON-PENDING-PARALLEL-RETEST).
#
# Oracle strategy: SPECIFIED + DERIVED. Specification: the runner guide section "Parallel pool" (units are committed in
# manifest order whatever finishes first; a unit without a `parallel` lane row runs ALONE; --jobs 1 and --jobs N end in
# the same RESULT; a FAIL, a TIMEOUT and a tree mutation are never masked). Derived oracle: every fixture unit records its
# own wall-clock interval (date +%s.%N before and after a sleep) in a file outside the repository, so overlap and
# isolation are read from the clock the units themselves wrote, never from the runner's own report. The worker-count
# quadrants are checked against the arithmetic of scripts/lib/host_capacity.sh hc_derive_jobs (ceiling = 60% of RAM,
# reserve cores = max(1, cores / 8)). Every case builds a synthetic git root under mktemp and runs the REAL runner
# against it (section 11.4.289: the fixture units are inputs to the real runner, not doubles of it).
# Paired mutations: tests/test_run_full_suite_parallel_mutations.sh (FSR_RUNNER selects the runner under test).
# Every failing check prints a line that starts with `FAIL `.
set -u
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
R=${FSR_RUNNER:-$HERE/scripts/run_full_suite.sh}
T=$(mktemp -d "${TMPDIR:-/tmp}/rfs_parallel.XXXXXX") || exit 2
: "${T:?}"
export FULL_SUITE_TMPDIR="$T"
export FULL_SUITE_PER_JOB_KB=65536   # fixture units are tiny: let the memory bound allow several workers
. "$HERE/scripts/lib/safe_rm.sh" || exit 2
cleanup() { TMPDIR="$(dirname "$T")" safe_rm_rf "${T:?}" >/dev/null 2>&1; }
trap cleanup EXIT
pass=0; fail=0
ok(){ pass=$((pass+1)); echo "ok   $1"; }
ko(){ fail=$((fail+1)); echo "FAIL $1"; }
chk(){ if [ "$2" = "$3" ]; then ok "$1"; else ko "$1 (want '$3' got '$2')"; fi; }
has(){ if grep -qE -- "$2" "$3" 2>/dev/null; then ok "$1"; else ko "$1 (no /$2/ in $3)"; fi; }
hasnt(){ if grep -qE -- "$2" "$3" 2>/dev/null; then ko "$1 (unexpected /$2/ in $3)"; else ok "$1"; fi; }
gitc(){ git -C "$1" -c user.email=a@b -c user.name=t "${@:2}"; }
mkroot(){ # $1 dir: git repo with the declared excluded-set ceiling every scratch root needs
  mkdir -p "$1/tests/a" "$1/config"
  printf 'ceiling=2\nadopted_rows=2\n' > "$1/config/full_suite_excluded_ratchet_baseline.txt"
  git init -q "$1" && gitc "$1" add -A && gitc "$1" commit -q -m init
}
sut(){ local f="$1/$2"; mkdir -p "$(dirname "$f")"; shift 2; { echo '#!/usr/bin/env bash'; printf '%s\n' "$@"; } > "$f"; }
gen(){ bash "$R" --root "$1" --generate-manifest --write >/dev/null 2>&1; }
commit(){ gitc "$1" add -A && gitc "$1" commit -q -m "$2"; }
run(){ local r=$1 o=$2; shift 2; bash "$R" --root "$r" --out "$o" "$@" >"$o.log" 2>&1; RC=$?; }
lanes(){ local f="$1/config/full_suite_parallel_lanes.tsv"; shift; : > "$f"; local l; for l in "$@"; do printf '%s\n' "${l//|/$'\t'}" >> "$f"; done; }
vfy(){ bash "$R" --root "$1" --verify-manifest >"$2" 2>&1; RC=$?; }
field(){ python3 -I -c 'import json,sys
v=""
for l in open(sys.argv[1]+"/results.jsonl"):
    o=json.loads(l)
    if o.get("path")==sys.argv[2]: v=str(o.get(sys.argv[3]))
print(v)' "$1" "$2" "$3" 2>/dev/null; }
order(){ python3 -I -c 'import json,sys
print(" ".join(json.loads(l)["path"].rsplit("/",1)[-1] for l in open(sys.argv[1]+"/results.jsonl")))' "$1"; }
# norm(): the console of a run without timings, workers lines and the out path: what must be equal between --jobs 1 and N
norm(){ sed -E 's/ [0-9]+(\.[0-9]+)?s( leaked=[0-9]+)?$//; /^jobs: /d; /^full-suite runner /d' "$1"; }
# overlap A B DIR: prints yes when the recorded intervals of units A and B overlap
overlap(){ python3 -I -c 'import sys
def iv(n):
    s,e=open(sys.argv[3]+"/"+n).read().split()[1:3]; return float(s),float(e)
a,b=iv(sys.argv[1]),iv(sys.argv[2])
print("yes" if a[0]<b[1] and b[0]<a[1] else "no")' "$1" "$2" "$3"; }

# a calm pressure reading for every run that is not about pressure: the real host PSI would make the pool pause and
# serialise the fixture units on a loaded host, which would make the overlap checks depend on the load of the day
CALM="$T/psi_calm"; mkdir -p "$CALM"
printf 'some avg10=0.00 avg60=0.00 avg300=0.00 total=1\nfull avg10=0.00 avg60=0.00 avg300=0.00 total=1\n' > "$CALM/memory"
printf 'some avg10=0.00 avg60=0.00 avg300=0.00 total=1\nfull avg10=0.00 avg60=0.00 avg300=0.00 total=1\n' > "$CALM/io"
export FULL_SUITE_PSI_DIR="$CALM"
MARKS="$T/marks"; mkdir -p "$MARKS"
# a timed unit: records "<name> <start> <end>" outside the repository, sleeps $2 s, passes
tsut(){ # tsut <root> <rel> <name> <seconds>
  # host-limit: test-fixture fixture unit sleeps a few seconds so overlap of units can be read from its own clock
  sut "$1" "$2" 's=$(date +%s.%N)' "sleep $4" 'e=$(date +%s.%N)' "echo \"$3 \$s \$e\" > \"$MARKS/$3\"" 'echo "passed=1 failed=0"'
}

# ---------------------------------------------------------------- 1 worker-count derivation (pure, four quadrants)
q=$(python3 -I - "$(cd "$(dirname "$R")/.." && pwd)" <<'PY'
import importlib.util, sys
p = sys.argv[1] + "/scripts/full_suite/run_full_suite.py"  # the runner tree under test
spec = importlib.util.spec_from_file_location("rfs", p)
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
if not hasattr(m, "derive_workers"):
    print("NO-derive_workers"); sys.exit(0)
GIB = 1048576
def d(cores, avail_gib, total_gib, per_job_gib=2, nproc="unlimited", used=100, pids="max"):
    h = dict(cores=cores, mem_avail_kb=avail_gib * GIB, mem_total_kb=total_gib * GIB, nproc_limit=nproc,
             threads_used=used, pids=pids)
    return m.derive_workers(h, per_job_gib * GIB)[0]
r = {
  "many_cores_much_ram": d(64, 400, 512),     # reserve 8 -> 56 cores; ceiling 60% of 512 = 307 GiB / 2 = 153 -> 56
  "many_cores_little_ram": d(64, 8, 10),      # ceiling 6 GiB; min(8, 6) / 2 = 3
  "few_cores_much_ram": d(2, 400, 512),       # reserve 1 -> 1 core
  "few_cores_little_ram": d(2, 1, 2),         # memory bound 0 -> floor 1
  "thread_bound": d(64, 400, 512, nproc=1000, used=400),   # thread headroom bounds it below the core bound
  "unmeasurable": m.derive_workers(dict(cores=None, mem_avail_kb=1, mem_total_kb=1, nproc_limit="unlimited", threads_used=1, pids="max"), GIB)[0],
}
print(" ".join(f"{k}={v}" for k, v in r.items()))
# pressure: memory PSI above the section 11.4.277(E)(3) values, IO PSI full above the declared value, unmeasurable
def pr(**k):
    base = dict(psi_mem_some=0.0, psi_mem_full=0.0, psi_io_full=0.0)
    base.update(k); return m.pressure(base) is not None
print("pressure calm=%s mem_some=%s mem_full=%s io=%s unknown=%s" % (
    pr(), pr(psi_mem_some=11.0), pr(psi_mem_full=2.5), pr(psi_io_full=95.0), m.pressure(dict(psi_mem_some=None, psi_mem_full=0.0, psi_io_full=0.0)) is not None))
PY
)
chk "workers: many cores, much RAM -> core bound (cores - reserve)" "$(printf '%s' "$q" | head -1 | tr ' ' '\n' | grep '^many_cores_much_ram=')" "many_cores_much_ram=56"
chk "workers: many cores, little RAM -> memory bound (ceiling 60%)" "$(printf '%s' "$q" | head -1 | tr ' ' '\n' | grep '^many_cores_little_ram=')" "many_cores_little_ram=3"
chk "workers: few cores, much RAM -> core bound 1" "$(printf '%s' "$q" | head -1 | tr ' ' '\n' | grep '^few_cores_much_ram=')" "few_cores_much_ram=1"
chk "workers: few cores, little RAM -> floor 1, never 0" "$(printf '%s' "$q" | head -1 | tr ' ' '\n' | grep '^few_cores_little_ram=')" "few_cores_little_ram=1"
n=$(printf '%s' "$q" | head -1 | tr ' ' '\n' | grep '^thread_bound=' | cut -d= -f2)
if [ -n "$n" ] && [ "$n" -ge 1 ] && [ "$n" -lt 56 ]; then ok "workers: RLIMIT_NPROC headroom binds below the core bound ($n)"; else ko "workers: thread bound (got '$n')"; fi
chk "workers: an unmeasurable capacity gives 1 (fail-safe)" "$(printf '%s' "$q" | head -1 | tr ' ' '\n' | grep '^unmeasurable=')" "unmeasurable=1"
chk "pressure: calm / mem some / mem full / io / unmeasurable" "$(printf '%s' "$q" | sed -n 2p)" "pressure calm=False mem_some=True mem_full=True io=True unknown=True"

# ---------------------------------------------------------------- fixture: 4 parallel-lane units, 1 serial, 1 unlisted
B="$T/b"; mkroot "$B"
tsut "$B" tests/a/test_p1.sh p1 8
tsut "$B" tests/a/test_p2.sh p2 8
tsut "$B" tests/a/test_p3.sh p3 8
tsut "$B" tests/a/test_p4.sh p4 8
tsut "$B" tests/a/test_a1_s1.sh s1 2
tsut "$B" tests/a/test_p5_u1.sh u1 2
gen "$B"
lanes "$B" 'tests/a/test_p1.sh|parallel|fixture: private scratch only' 'tests/a/test_p2.sh|parallel|fixture: private scratch only' \
  'tests/a/test_p3.sh|parallel|fixture: private scratch only' 'tests/a/test_p4.sh|parallel|fixture: private scratch only' \
  'tests/a/test_a1_s1.sh|serial|fixture: declared serial'
commit "$B" fixture
vfy "$B" "$T/v_ok.log"; chk "valid lanes table: --verify-manifest rc 0" "$RC" "0"

run "$B" "$T/o1" --include-heavy --jobs 1; RC1=$RC
run "$B" "$T/o4" --include-heavy --jobs 4; RC4=$RC
chk "jobs 1: RESULT PASS-FULL (rc 0)" "$RC1" "0"
chk "jobs 4: RESULT PASS-FULL (rc 0)" "$RC4" "0"
has "jobs 4 console names the requested, derived and effective workers" '^jobs: requested=4 derived=[0-9]+ effective=[0-9]+' "$T/o4.log"
W=$(sed -n 's/^jobs: requested=4 derived=[0-9]* effective=\([0-9]*\).*/\1/p' "$T/o4.log")
# the order of results.jsonl is the manifest order, whatever finished first
chk "jobs 4: results are committed in manifest order" "$(order "$T/o4")" "$(order "$T/o1")"
chk "jobs 4 and jobs 1 print the same console (timings, jobs line and out path removed)" "$(norm "$T/o4.log")" "$(norm "$T/o1.log")"
chk "jobs 4 and jobs 1 end in the same RESULT line" "$(grep '^RESULT:' "$T/o4.log")" "$(grep '^RESULT:' "$T/o1.log")"
# isolation read from the units' own clocks (the jobs 4 run is the last writer of $MARKS)
if [ -n "$W" ] && [ "$W" -ge 2 ]; then
  chk "parallel lane: two parallel-lane units really overlap" "$(overlap p1 p2 "$MARKS")" "yes"
else ko "parallel lane: effective workers '$W' < 2, overlap not exercised"; fi
chk "serial lane: the declared serial unit overlaps no other unit" "$(for x in p1 p2 p3 p4 u1; do overlap s1 $x "$MARKS"; done | sort -u | tr '\n' ' ')" "no "
chk "unknown class: the unlisted unit overlaps no other unit (fail-safe serial)" "$(for x in p1 p2 p3 p4 s1; do overlap u1 $x "$MARKS"; done | sort -u | tr '\n' ' ')" "no "
has "jobs 4 console states the lane census" '^jobs: .*lanes: parallel=4 serial=2' "$T/o4.log"
# the requested count is a cap: with --jobs 2 no third unit starts while two run (marks are rewritten by this run)
run "$B" "$T/o2" --include-heavy --jobs 2
chk "jobs 2: RESULT PASS-FULL (rc 0)" "$RC" "0"
chk "jobs 2: the third parallel-lane unit starts only after one of the first two ended" "$(overlap p3 p1 "$MARKS") $(overlap p3 p2 "$MARKS")" "no no"
chk "jobs 2: a serial unit in the middle of the manifest is still alone, and the units after it still run" "$(for x in p1 p2 p3 p4 u1; do overlap s1 $x "$MARKS"; done | sort -u | tr '\n' ' ')" "no "

# ---------------------------------------------------------------- a FAIL is never masked, a TIMEOUT is recorded
F="$T/f"; mkroot "$F"
tsut "$F" tests/a/test_ok1.sh ok1 1
sut "$F" tests/a/test_bad.sh 'sleep 1' 'echo "passed=0 failed=1"' 'exit 1'
tsut "$F" tests/a/test_ok2.sh ok2 1
# host-limit: test-fixture fixture unit sleeps 30 s so the 3 s timer ends it
sut "$F" tests/a/test_hang.sh 'sleep 30'
gen "$F"
lanes "$F" 'tests/a/test_ok1.sh|parallel|fixture' 'tests/a/test_bad.sh|parallel|fixture' 'tests/a/test_ok2.sh|parallel|fixture' 'tests/a/test_hang.sh|parallel|fixture'
commit "$F" fixture
# host-limit: test-fixture runner timeout argument of 3 s handed to the unit under test, picked to force its timeout verdict
run "$F" "$T/of" --include-heavy --jobs 4 --timeout 3; RCF=$RC
chk "failing unit in the pool: RESULT FAIL (rc 1)" "$RCF" "1"
has "failing unit: RESULT: FAIL line" '^RESULT: FAIL ' "$T/of.log"
chk "failing unit: its verdict is FAIL" "$(field "$T/of" tests/a/test_bad.sh verdict)" "FAIL"
chk "passing siblings are still PASS" "$(field "$T/of" tests/a/test_ok1.sh verdict)$(field "$T/of" tests/a/test_ok2.sh verdict)" "PASSPASS"
chk "hanging unit in the pool: TIMEOUT recorded" "$(field "$T/of" tests/a/test_hang.sh verdict)" "TIMEOUT"
has "TIMEOUT report names the unit, its duration and that no verdict exists" 'TIMEOUT: no verdict exists for tests/a/test_hang.sh; it ran [0-9.]+ s of its 3 s timer' "$T/of.log"

# ---------------------------------------------------------------- a tree mutation aborts the run and names the unit and the path
M="$T/m"; mkroot "$M"
tsut "$M" tests/a/test_m1.sh m1 1
sut "$M" tests/a/test_m2_writer.sh 'echo changed > mutated_by_unit.txt' 'echo "passed=1 failed=0"'
tsut "$M" tests/a/test_m3.sh m3 1
gen "$M"
lanes "$M" 'tests/a/test_m1.sh|parallel|fixture' 'tests/a/test_m2_writer.sh|serial|fixture: writer, declared serial' 'tests/a/test_m3.sh|parallel|fixture'
commit "$M" fixture
run "$M" "$T/om" --include-heavy --jobs 4; RCM=$RC
chk "tree mutation: RESULT FAIL (rc 1)" "$RCM" "1"
has "tree mutation: the identity-changed line names the offending unit" 'IDENTITY CHANGED (after|before) unit tests/a/test_m2_writer.sh' "$T/om.log"
has "tree mutation: the changed path is named" 'mutated_by_unit\.txt' "$T/om.log"
has "tree mutation: RESULT says the repository tree changed" '^RESULT: FAIL \(repository tree changed during the run' "$T/om.log"
rm -f "$M/mutated_by_unit.txt"

# ---------------------------------------------------------------- completion order is NOT manifest order, the commit order is
O="$T/ord"; mkroot "$O"
tsut "$O" tests/a/test_o1_slow.sh o1 10
tsut "$O" tests/a/test_o2_fast.sh o2 1
tsut "$O" tests/a/test_o3_fast.sh o3 1
gen "$O"; lanes "$O" 'tests/a/test_o*|parallel|fixture'; commit "$O" fx
run "$O" "$T/oo" --include-heavy --jobs 4
chk "ordering fixture: PASS-FULL" "$RC" "0"
chk "the slow first unit really ended AFTER the fast later ones (completion order differs)" "$(python3 -I -c 'import sys
e=lambda n: float(open(sys.argv[1]+"/"+n).read().split()[2])
print("yes" if e("o1")>e("o2") and e("o1")>e("o3") else "no")' "$MARKS")" "yes"
chk "results.jsonl and the console still list the units in manifest order" "$(order "$T/oo")|$(grep -o 'test_o[0-9]_[a-z]*\.sh' "$T/oo.log" | grep -v '^$' | awk '!s[$0]++' | tr '\n' ' ')" "test_o1_slow.sh test_o2_fast.sh test_o3_fast.sh|test_o1_slow.sh test_o2_fast.sh test_o3_fast.sh "

# ---------------------------------------------------------------- host pressure pauses dispatch but never stops the run
PS="$T/psi"; mkdir -p "$PS"
printf 'some avg10=55.00 avg60=1.00 avg300=1.00 total=1\nfull avg10=0.00 avg60=0.00 avg300=0.00 total=1\n' > "$PS/memory"
printf 'some avg10=0.00 avg60=0.00 avg300=0.00 total=1\nfull avg10=0.00 avg60=0.00 avg300=0.00 total=1\n' > "$PS/io"
FULL_SUITE_PSI_DIR="$PS" run "$B" "$T/op" --include-heavy --jobs 4
chk "under memory pressure the run still completes (rc 0): one unit always makes progress" "$RC" "0"
chk "under memory pressure no two parallel-lane units overlap" "$(for x in "p1 p2" "p2 p3" "p3 p4" "p1 p4"; do overlap $x "$MARKS"; done | sort -u | tr '\n' ' ')" "no "
printf 'some avg10=0.00 avg60=0.00 avg300=0.00 total=1\nfull avg10=0.00 avg60=0.00 avg300=0.00 total=1\n' > "$PS/memory"
FULL_SUITE_PSI_DIR="$PS" run "$B" "$T/oq" --include-heavy --jobs 4
chk "calm PSI fixture: the same units overlap again" "$(overlap p1 p2 "$MARKS")" "yes"
rm -f "$PS/io"
FULL_SUITE_PSI_DIR="$PS" run "$B" "$T/or" --include-heavy --jobs 4
chk "unreadable PSI (no io file): fail-safe, no overlap, run completes" "$RC$(overlap p1 p2 "$MARKS")" "0no"

# ---------------------------------------------------------------- the lanes table is validated like the timeout table
tab_bad(){ lanes "$B" "$@"; commit "$B" lanes; vfy "$B" "$T/v_bad.log"; }
tab_bad 'tests/a/test_p1.sh|turbo|a lane that does not exist'; chk "unknown lane word is refused (rc 3)" "$RC" "3"
tab_bad 'tests/a/test_p1.sh|parallel|e' 'tests/a/test_p1.sh|serial|dup'; chk "duplicate path is refused (rc 3)" "$RC" "3"
tab_bad 'tests/a/test_p1.sh|parallel|'; chk "an empty evidence cell is refused (rc 3)" "$RC" "3"
tab_bad 'tests/zzz/test_gone.sh|parallel|a path that is no entry row'; chk "a path that is not an entry row is refused (rc 3)" "$RC" "3"
tab_bad 'tests/a/*|parallel|a glob that covers entry rows is accepted'; chk "a glob row is accepted (rc 0)" "$RC" "0"
# a run_all.sh unit is never parallel, even when the table says so (fail-safe)
R2="$T/r2"; mkroot "$R2"; mkdir -p "$R2/tests/b"
tsut "$R2" tests/b/run_all.sh ra 1
tsut "$R2" tests/a/test_x.sh x 1
gen "$R2"; lanes "$R2" 'tests/b/run_all.sh|parallel|attempt to force a run_all unit parallel' 'tests/a/test_x.sh|parallel|fixture'; commit "$R2" fx
run "$R2" "$T/o_r2" --include-heavy --jobs 4
has "a run_all.sh unit is forced to the serial lane whatever the table says" 'lanes: parallel=1 serial=1' "$T/o_r2.log"

echo "passed=$pass failed=$fail"
[ "$fail" = 0 ]
