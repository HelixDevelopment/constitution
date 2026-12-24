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
else echo "SKIP parallel lane: effective workers '$W' < 2 on this host, overlap not exercised (reason: topology_unsupported)"; fi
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


# ---------------------------------------------------------------- review round 1 (PR 136): identity, worker death, interrupt
# A driver that runs the REAL engine main() with ONE patch: cheap_ident() changes the tree (a real file, seen by real git) on
# its Nth call, before reading. That is how a change "between the start identity and the loop" and "between two units, after
# the clean check" is made deterministic. Nothing else of the engine is replaced.
DRV="$T/drv_idchange.py"
cat > "$DRV" <<'PYEOF'
import importlib.util, os, sys
engine, root, nth, name = sys.argv[1], sys.argv[2], int(sys.argv[3]), sys.argv[4]
spec = importlib.util.spec_from_file_location("rfs", engine)
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
orig, n = m.cheap_ident, [0]
def patched(r, subs):
    n[0] += 1
    if n[0] == nth:
        with open(os.path.join(root, name), "w") as fh:
            fh.write("moved\n")
    return orig(r, subs)
m.cheap_ident = patched
sys.exit(m.main(sys.argv[5:]))
PYEOF
ENG="$(cd "$(dirname "$R")" && pwd)/full_suite/run_full_suite.py"
drv(){ local r=$1 o=$2 nth=$3 nm=$4; shift 4; python3 -I -B "$DRV" "$ENG" "$r" "$nth" "$nm" --root "$r" --out "$o" "$@" >"$o.log" 2>&1; RC=$?; }
nrec(){ if [ -f "$1/results.jsonl" ]; then wc -l < "$1/results.jsonl" | tr -d ' '; else echo 0; fi; }
homes(){ find "$T" -maxdepth 4 -name 'fsr_home.*' 2>/dev/null | wc -l | tr -d ' '; }
I1="$T/id1"; mkroot "$I1"; sut "$I1" tests/a/test_a.sh 'echo "passed=1 failed=0"'; sut "$I1" tests/a/test_b.sh 'echo "passed=1 failed=0"'
gen "$I1"; lanes "$I1" 'tests/a/*|parallel|fixture: reads nothing'; commit "$I1" fx
# B1: the tree moves after the start identity and before the first unit (patched call 1 = the loop-start reading)
for J in "--jobs 1" "--jobs 4"; do
  tag=$(printf '%s' "$J" | tr -d ' -')
  drv "$I1" "$T/oi1$tag" 1 moved_before_first.txt --include-heavy $J
  chk "B1 ($J): a tree change before the first unit -> rc 1" "$RC" "1"
  has "B1 ($J): named as an identity change BEFORE the first unit" '^IDENTITY CHANGED before unit tests/a/test_a.sh' "$T/oi1$tag.log"
  chk "B1 ($J): no verdict of the moved tree is recorded under the old key" "$(nrec "$T/oi1$tag")" "0"
  rm -f "$I1/moved_before_first.txt"
  run "$I1" "$T/oi1$tag" --include-heavy $J
  hasnt "B1 ($J): the rerun with the same --out resumes nothing from the moved tree" '^\[[0-9]+/[0-9]+\] resumed' "$T/oi1$tag.log"
  chk "B1 ($J): the rerun on the restored tree runs the units fresh and passes" "$RC" "0"
done
# the default serial mode (no --jobs at all) is the case the guide promises is "exactly as before"
drv "$I1" "$T/oi1d" 1 moved_before_first.txt --include-heavy
chk "B1 (no --jobs): a tree change before the first unit -> rc 1, nothing recorded" "$RC$(nrec "$T/oi1d")" "10"
rm -f "$I1/moved_before_first.txt"
# RM3: the check before a unit on an idle pool (patched call 3 = the check before the second serial unit; call 2 is the
# check after the first one, which is clean)
I3="$T/id3"; mkroot "$I3"; sut "$I3" tests/a/test_a.sh 'echo "passed=1 failed=0"'; sut "$I3" tests/a/test_b.sh 'echo "passed=1 failed=0"'
gen "$I3"; commit "$I3" fx
drv "$I3" "$T/oi3" 3 moved_between.txt --include-heavy
chk "RM3: a change between two units -> rc 1" "$RC" "1"
has "RM3: named as BEFORE the second unit" '^IDENTITY CHANGED before unit tests/a/test_b.sh' "$T/oi3.log"
chk "RM3: the second unit did not run (one record only)" "$(nrec "$T/oi3")" "1"
rm -f "$I3/moved_between.txt"

# RM2: the identity changes while a sibling runs; the sibling must be ended, not left to finish
S2="$T/s2"; mkroot "$S2"
sut "$S2" tests/a/test_w.sh 'sleep 1' 'echo changed > mutated_by_sibling.txt' 'echo "passed=1 failed=0"'
# host-limit: test-fixture fixture sibling sleeps 12 s; it is killed when the tree change is seen after about 2 s
sut "$S2" tests/a/test_l.sh 'sleep 12' "echo done > \"$MARKS/l_done\"" 'echo "passed=1 failed=0"'
gen "$S2"; lanes "$S2" 'tests/a/*|parallel|fixture'; commit "$S2" fx
rm -f "$MARKS/l_done"
run "$S2" "$T/os2" --include-heavy --jobs 4
chk "RM2: a change while a sibling runs -> rc 1" "$RC" "1"
has "RM2: names a unit of the window and the changed path" 'IDENTITY CHANGED after unit tests/a/test_[lw].sh.*mutated_by_sibling' "$T/os2.log"
# host-limit: test-fixture waits past the sibling's 12 s so a surviving orphan would have written its marker
sleep 13
chk "RM2: the running sibling was ended by the runner (it never finished)" "$([ -e "$MARKS/l_done" ] && echo done || echo none)" "none"
chk "RM2: no unit home is left behind" "$(homes)" "0"
rm -f "$S2/mutated_by_sibling.txt"

# RM5: an mtime-only change of a tracked generated file is invisible to git status; only the generated-set fingerprint sees it
G5="$T/g5"; mkroot "$G5"; mkdir -p "$G5/plugins/helix/commands" "$G5/actions/generated"
echo cmd > "$G5/plugins/helix/commands/x.md"; echo readme > "$G5/actions/generated/README.md"; echo top > "$G5/plugins/helix/README.md"
sut "$G5" tests/a/test_t.sh "touch -d '2001-01-01' '$G5/plugins/helix/commands/x.md'" 'echo "passed=1 failed=0"'
tsut "$G5" tests/a/test_u.sh g5u 1
gen "$G5"; lanes "$G5" 'tests/a/*|parallel|fixture'; gitc "$G5" add -A; gitc "$G5" commit -q -m g
run "$G5" "$T/og5" --include-heavy --jobs 4
chk "RM5: an mtime-only change of a generated set in the pool -> rc 1" "$RC" "1"
has "RM5: named as a generated-sets change" '^IDENTITY CHANGED .*gen' "$T/og5.log"

# RM8: a unit that overflows the log cap is an ERROR log_overflow in the pool too
V8="$T/v8"; mkroot "$V8"
sut "$V8" tests/a/test_chatty.sh 'head -c 3000000 /dev/zero | tr "\0" "x"; echo' 'echo "passed=1 failed=0"'
tsut "$V8" tests/a/test_q.sh v8q 1
gen "$V8"; lanes "$V8" 'tests/a/*|parallel|fixture'; commit "$V8" fx
run "$V8" "$T/ov8" --include-heavy --jobs 4 --log-cap-mb 1
chk "RM8: the overflowing unit is ERROR in the pool" "$(field "$T/ov8" tests/a/test_chatty.sh verdict)|$(field "$T/ov8" tests/a/test_chatty.sh reason)" "ERROR|log_overflow"
chk "RM8: the run is rc 1" "$RC" "1"

# RM1 + B4a: a worker that dies without a report is ERROR (never PASS) and its unit is ended before the next unit starts
D1="$T/d1"; mkroot "$D1"
# the unit kills its own worker (its parent: nice and ionice exec, so PPID is the forked worker) and then would go on writing
sut "$D1" tests/a/test_a1_die.sh 'kill -9 $PPID' 'sleep 6' "echo alive > \"$MARKS/orphan_alive\"" 'echo "passed=1 failed=0"'
# host-limit: test-fixture serial unit after the dying one sleeps 9 s, longer than the orphan's 6 s
tsut "$D1" tests/a/test_a2_next.sh d1n 9
gen "$D1"; commit "$D1" fx
rm -f "$MARKS/orphan_alive"
run "$D1" "$T/od1" --include-heavy
chk "RM1: a worker that dies without a report -> verdict ERROR, never PASS" "$(field "$T/od1" tests/a/test_a1_die.sh verdict)|$(field "$T/od1" tests/a/test_a1_die.sh reason)" "ERROR|pool_worker_failed"
chk "RM1: the run is rc 1" "$RC" "1"
chk "B4a: the orphaned unit was ended with its worker (it never wrote after the next unit ran)" "$([ -e "$MARKS/orphan_alive" ] && echo alive || echo none)" "none"
chk "B4a: the next unit still ran and passed" "$(field "$T/od1" tests/a/test_a2_next.sh verdict)" "PASS"
chk "B4a: no unit home is left behind" "$(homes)" "0"

# B3 + B4b: --jobs 2, unit 2 FAILs while unit 1 still runs, then the runner gets a signal (Ctrl-C reaches it the same way)
K="$T/k"; mkroot "$K"
# host-limit: test-fixture slow first unit sleeps 25 s; the runner is stopped after the second unit finished
sut "$K" tests/a/test_k1_slow.sh 'setsid bash -c "sleep 8; echo late > '"$MARKS"'/gc_late" >/dev/null 2>&1 &' 'sleep 25' 'echo "passed=1 failed=0"'
sut "$K" tests/a/test_k2_bad.sh "echo bad > \"$MARKS/k2_done\"" 'echo "passed=0 failed=1"' 'exit 1'
sut "$K" tests/a/test_k3_bad.sh 'echo "passed=0 failed=1"' 'exit 1'  # a second finished result held back at the interrupt (RD)
gen "$K"; lanes "$K" 'tests/a/*|parallel|fixture'; commit "$K" fx
rm -f "$MARKS/k2_done" "$MARKS/gc_late"
intr(){ # intr <sig> <group:0|1> <out>: start the runner, wait for unit 2 to finish, signal, wait for the runner to end
  local sig=$1 grp=$2 o=$3 pid i
  # a background job of a script has SIGINT ignored (and an ignored SIGINT survives exec, so python would never raise
  # KeyboardInterrupt): the launcher resets it, which is the state of a runner started from a terminal
  if [ "$grp" = 1 ]; then setsid python3 -I -c 'import os, signal, sys; signal.signal(signal.SIGINT, signal.SIG_DFL); os.execvp("bash", ["bash"] + sys.argv[1:])' "$R" --root "$K" --out "$o" --include-heavy --jobs 2 >"$o.log" 2>&1 & else bash "$R" --root "$K" --out "$o" --include-heavy --jobs 2 >"$o.log" 2>&1 & fi
  pid=$!
  for i in $(seq 1 60); do [ -e "$MARKS/k2_done" ] && break; sleep 0.5; done
  sleep 3   # host-limit: test-fixture lets the scheduler poll the finished unit once, so its result is held back for manifest order
  if [ "$pid" -gt 1 ]; then if [ "$grp" = 1 ]; then kill -"$sig" -- "-$pid"; else kill -"$sig" "$pid"; fi; fi
  wait "$pid"; IRC=$?
}
intr TERM 0 "$T/ok1"
chk "B3: after SIGTERM the finished FAIL of unit 2 is recorded" "$(field "$T/ok1" tests/a/test_k2_bad.sh verdict)" "FAIL"
chk "B3: both held-back results are recorded, in manifest order" "$(order "$T/ok1")" "test_k2_bad.sh test_k3_bad.sh"
has "B3: the interrupted run says so" '^INTERRUPTED' "$T/ok1.log"
chk "B3: the interrupted run is not a pass (rc != 0)" "$([ "$IRC" != 0 ] && echo nonzero || echo zero)" "nonzero"
# host-limit: test-fixture past the 8 s the setsid grandchild sleeps
sleep 9
chk "B4b: the setsid grandchild of the killed unit was ended" "$([ -e "$MARKS/gc_late" ] && echo late || echo none)" "none"
chk "B4b: the unit home of the killed unit is gone" "$(homes)" "0"
# the rerun with the same --out: the recorded FAIL is resumed, so the final RESULT is not PASS-FULL
# host-limit: test-fixture rerun with the slow unit shortened by a timer of 3 s
bash "$R" --root "$K" --out "$T/ok1" --include-heavy --jobs 2 --timeout 3 >"$T/ok1b.log" 2>&1
has "B3: the rerun resumes the recorded FAIL" 'resumed tests/a/test_k2_bad.sh \(FAIL\)' "$T/ok1b.log"
hasnt "B3: the rerun never ends PASS-FULL" '^RESULT: PASS-FULL' "$T/ok1b.log"
rm -f "$MARKS/k2_done" "$MARKS/gc_late"
# SIGINT to the whole process group (what Ctrl-C does): the same cleanup, not interrupted by a second signal
intr INT 1 "$T/ok2"
chk "B4b: SIGINT to the group: the finished FAIL is recorded" "$(field "$T/ok2" tests/a/test_k2_bad.sh verdict)" "FAIL"
# host-limit: test-fixture past the 8 s the setsid grandchild sleeps
sleep 9
chk "B4b: SIGINT to the group: the setsid grandchild was ended" "$([ -e "$MARKS/gc_late" ] && echo late || echo none)" "none"
chk "B4b: SIGINT to the group: the unit home is gone" "$(homes)" "0"

# B4c: an exception in the parent ends the running workers (finally: kill_all); here the first record append raises
X4="$T/x4"; mkroot "$X4"
# host-limit: test-fixture slow unit sleeps 20 s; the patched append raises after the fast one, the runner must not wait for it
sut "$X4" tests/a/test_x2_slow.sh 'sleep 20' "echo done > \"$MARKS/x1_done\"" 'echo "passed=1 failed=0"'
sut "$X4" tests/a/test_x1_fast.sh 'echo "passed=1 failed=0"'
gen "$X4"; lanes "$X4" 'tests/a/*|parallel|fixture'; commit "$X4" fx
rm -f "$MARKS/x1_done"
cat > "$T/drv_raise.py" <<'PYEOF'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("rfs", sys.argv[1])
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
def boom(*a, **k): raise RuntimeError("injected failure in the parent")
m.Results.append = boom
sys.exit(m.main(sys.argv[2:]))
PYEOF
t0=$(date +%s)
python3 -I -B "$T/drv_raise.py" "$ENG" --root "$X4" --out "$T/ox4" --include-heavy --jobs 4 >"$T/ox4.log" 2>&1; RCX=$?
t1=$(date +%s)
chk "B4c: an exception in the parent ends the run quickly (the 20 s unit is ended, not awaited)" "$([ $((t1-t0)) -lt 15 ] && echo quick || echo slow)" "quick"
chk "B4c: the exception is not hidden (rc != 0)" "$([ "$RCX" != 0 ] && echo nonzero || echo zero)" "nonzero"
# host-limit: test-fixture past the slow unit's 20 s from its start
sleep 5
chk "B4c: the slow unit never finished" "$([ -e "$MARKS/x1_done" ] && echo done || echo none)" "none"

# ---------------------------------------------------------------- F1 (review r2): a unit that ran on a moved tree is never stored
# N1: the tree moves while three units run side by side. Two of them pass only because of the change (the flag file).
# The moved run ends rc 1; a rerun with the SAME --out on the restored tree must run them again (here: FAIL), never resume
# a PASS from the moved tree and never end PASS-FULL.
N1="$T/n1"; mkroot "$N1"
# host-limit: test-fixture units sleep 4 to 6 s so the change at about 2.5 s lands while all three run
sut "$N1" tests/a/test_a.sh 'sleep 6' 'echo "passed=1 failed=0"'
sut "$N1" tests/a/test_b.sh 'sleep 5' "if [ -e \"$N1/flag\" ]; then echo 'passed=1 failed=0'; else echo 'passed=0 failed=1'; exit 1; fi"
sut "$N1" tests/a/test_c.sh 'sleep 4' "if [ -e \"$N1/flag\" ]; then echo 'passed=1 failed=0'; else echo 'passed=0 failed=1'; exit 1; fi"
gen "$N1"; lanes "$N1" 'tests/a/*|parallel|fixture'; commit "$N1" fx
( sleep 2.5; touch "$N1/flag" ) &
run "$N1" "$T/on1" --include-heavy --jobs 4
wait
chk "N1: the moved run ends rc 1" "$RC" "1"
has "N1: the change is named" '^IDENTITY CHANGED' "$T/on1.log"
chk "N1: no verdict of a unit that ran on the moved tree is stored" "$(grep -c '"verdict": "PASS"' "$T/on1/results.jsonl" 2>/dev/null || echo 0)" "0"
rm -f "$N1/flag"
run "$N1" "$T/on1" --include-heavy --jobs 4
chk "N1: the rerun with the same --out is not PASS-FULL (rc 1)" "$RC" "1"
hasnt "N1: the rerun resumes no unit of the moved run" '^\[[0-9]+/[0-9]+\] resumed' "$T/on1.log"
has "N1: the unit that passes only on the moved tree FAILs when run again" 'FAIL.* tests/a/test_b.sh' "$T/on1.log"

# START-AFTER: a unit that STARTS after the tree moved, while another unit still runs. The pool is paused by memory pressure
# when the run begins, so the second unit waits; the change happens during the pause; the pause lifts (re-derived every
# REDERIVE_EVERY_S) while the first unit runs; the second unit must not start on the moved tree.
SA="$T/sa"; mkroot "$SA"; PSA="$T/psi_sa"; mkdir -p "$PSA"
printf 'some avg10=55.00 avg60=1.00 avg300=1.00 total=1\nfull avg10=0.00 avg60=0.00 avg300=0.00 total=1\n' > "$PSA/memory"
cp "$CALM/io" "$PSA/io"
# host-limit: test-fixture first unit runs 24 s so the pressure pause (re-derived every 15 s) lifts while it still runs
sut "$SA" tests/a/test_a.sh 'sleep 24' 'echo "passed=1 failed=0"'
sut "$SA" tests/a/test_b.sh "if [ -e \"$SA/flag\" ]; then echo 'passed=1 failed=0'; else echo 'passed=0 failed=1'; exit 1; fi"
gen "$SA"; lanes "$SA" 'tests/a/*|parallel|fixture'; commit "$SA" fx
( sleep 3; touch "$SA/flag"; sleep 1; cp "$CALM/memory" "$PSA/memory" ) &
FULL_SUITE_PSI_DIR="$PSA" run "$SA" "$T/osa" --include-heavy --jobs 2
wait
chk "START-AFTER: the moved run ends rc 1" "$RC" "1"
has "START-AFTER: named as a change BEFORE the second unit" '^IDENTITY CHANGED before unit .*test_b\.sh' "$T/osa.log"
chk "START-AFTER: the unit that would start on the moved tree is not stored" "$(grep -c 'test_b.sh' "$T/osa/results.jsonl" 2>/dev/null || echo 0)" "0"
rm -f "$SA/flag"
FULL_SUITE_PSI_DIR="$CALM" run "$SA" "$T/osa" --include-heavy --jobs 2
chk "START-AFTER: the rerun with the same --out is not PASS-FULL (rc 1)" "$RC" "1"
hasnt "START-AFTER: the rerun resumes nothing from the moved run" '^\[[0-9]+/[0-9]+\] resumed' "$T/osa.log"
chk "START-AFTER: no unit home is left behind" "$(homes)" "0"

echo "passed=$pass failed=$fail"
[ "$fail" = 0 ]
