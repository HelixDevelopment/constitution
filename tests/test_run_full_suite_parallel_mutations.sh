#!/usr/bin/env bash
# tests/test_run_full_suite_parallel_mutations.sh -- paired mutation test (section 1.1) for the worker pool of
# scripts/full_suite/run_full_suite.py (--jobs, lane table, ordered commit, batched identity check, pressure pause),
# run through tests/test_run_full_suite_parallel.sh (selected with FSR_RUNNER).
#
# Each mutant is ONE exact text replacement in a COPY of the runner tree (scripts/run_full_suite.sh, scripts/full_suite/,
# scripts/lib/, config/). The replaced text must occur exactly once (a stale mutant fails the test). A mutant counts as
# killed only when ALL hold: the mutated engine compiles (py_compile, so a syntax error is never a kill), the suite
# exits non-zero, and its log has a line that starts with `FAIL `. The control (unmutated copy) must pass, and the
# NO-OP mutant (a comment appended) must also pass: it must NOT be killed.
# ENV  RFS_PAR_MUT_JOBS  parallel mutants (default 2)   RFS_PAR_MUT_ONLY  comma separated ids
# EXIT 0 every mutant killed as declared and both controls pass; 1 otherwise; 2 setup error.
# EVIDENCE CLASS  gate-logic only (section 11.4.289).
set -u
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd) || exit 2
root=$(cd "$here/.." && pwd) || exit 2
suite=$here/test_run_full_suite_parallel.sh
[ -f "$suite" ] && [ -f "$root/scripts/full_suite/run_full_suite.py" ] || { echo "setup: suite or engine missing" >&2; exit 2; }
# shellcheck source=../scripts/lib/safe_rm.sh
. "$root/scripts/lib/safe_rm.sh" || exit 2
tmp=$(mktemp -d) || exit 2
cleanup() { local st=$?; if ! safe_rm_rf "${tmp:?}"; then echo "CLEANUP REFUSED: $tmp" >&2; exit 2; fi; exit "$st"; }
trap cleanup EXIT
# host-limit: override mutants run at once; default 2 keeps the load low on a shared host
jobs=${RFS_PAR_MUT_JOBS:-2}
case "$jobs" in ''|*[!0-9]*|0) echo "setup: RFS_PAR_MUT_JOBS must be a positive integer" >&2; exit 2 ;; esac

# id | expected (killed|survives) | old ||| new     (old and new are split at the first "|||")
mutants=(
  'PL1 a unit with no lane row runs in parallel (fail-safe default dropped)|killed|            return lane
    return LANE_SERIAL|||            return lane
    return LANE_PARALLEL'
  'PL2 a run_all.sh unit may run in parallel|killed|    if u.get("alone") or u["path"].endswith("run_all.sh") or u["runner"] in ("-",):|||    if u.get("alone") or u["runner"] in ("-",):'
  'PL3 a serial-lane unit starts while others run|killed|                        if serial_now or any(lanes_of[j] == LANE_SERIAL for j in running):|||                        if any(lanes_of[j] == LANE_SERIAL for j in running):'
  'PL4 a unit starts while a serial-lane unit runs|killed|                        if serial_now or any(lanes_of[j] == LANE_SERIAL for j in running):|||                        if serial_now:'
  'PL5 host pressure no longer pauses dispatch|killed|                        if len(running) >= limit or pause is not None:|||                        if len(running) >= limit:'
  'PL6 the worker limit is ignored (all parallel units start at once)|killed|                        if len(running) >= limit or pause is not None:|||                        if pause is not None:'
  'PL7 results are committed in completion order, not manifest order|killed|            k = next_commit
            return k if k < total and committable(k) and (not stop or k < next_start) else None|||            for k in range(next_commit, next_start):
                if k not in committed and committable(k):
                    return k
            return None'
  'PL8 the identity check never reports a change|killed|            if q == qc0 and not ident_unknown(q):|||            if True:'
  'PL9 the identity message names no path|killed|            gone = sorted((set(status_paths(st)) ^ set(status_paths(stat0))))[:8]|||            gone = []'
  'PL10 the TIMEOUT note (no verdict exists) is not printed|killed|TIMEOUT: no verdict exists for|||TIMEOUT for'
  'PL11 unreadable PSI no longer makes dispatch wait|killed|        return "pressure (PSI) unreadable"|||        return None'
  'PL12 an unmeasurable host gives 2 workers instead of 1|killed|        return 1, "capacity unmeasurable (|||        return 2, "capacity unmeasurable ('
  'PL13 a FAIL exit is judged PASS in the pool worker|killed|judge(rc, timed_out, tail, u["runner"])|||("PASS", "", "exit-code", None) if rc == 1 else judge(rc, timed_out, tail, u["runner"])'
  'PL14 an unknown lane word is accepted in the lane table|killed|        if c[1] not in (LANE_PARALLEL, LANE_SERIAL):|||        if False:'
  'PL15 a duplicate lane pattern is accepted|killed|        if c[0] in seen:|||        if False:'
  'PL16 a lane pattern that matches no entry row is accepted|killed|        if not any(fnmatch.fnmatchcase(e, c[0]) for e in entries):|||        if False:'
  'PL17 a worker that dies without a report is recorded PASS (review r1 RM1)|killed|"ERROR", "pool_worker_failed", "runner-pool", -1, 0|||"PASS", "", "runner-pool", 0, 0'
  'PL18 no kill_all in the identity-change branch: EQUIVALENT, the finally kill_all runs right after the loop break and ends the same workers (measured: suite passes; RM2 itself is guarded by the finally, see PL21)|survives|pool.kill_all()\n                        drop_pending(running)|||drop_pending(running)'
  'PL19 no identity check before a unit on a started pool (RM3)|killed|                    if started_any:  # before EVERY start|||                    if False:  # before EVERY start'
  'PL20 the generated-set fingerprint is dropped from the batch check (RM5)|killed|status, gen_fingerprint(root)), (st.stdout|||status, ""), (st.stdout'
  'PL21 no finally kill_all: an exception leaves workers and units (B4c)|killed|        if pool is not None:\n            pool.kill_all()  # idempotent|||        if False:\n            pool.kill_all()  # idempotent'
  'PL22 the log-overflow ERROR is dropped in the pool worker (RM8)|killed|        if overflow and not timed_out:|||        if False:'
  'PL23 the loop-start identity is not compared with the start identity (B1)|killed|if first_run is not None and (qc0 != qid0 or ident_unknown(qc0)):|||if False:'
  'PL24 a finished FAIL is not recorded on interrupt (B3)|killed|if k not in committed and k != committing and commit is not None and todo[k][0] == "run":|||if False:'
  'PL25 the unit of a dead worker is not reaped (B4a)|killed|self._reap(token, home)  # a worker that died without a report: its unit must not run on beside the next one|||pass'
  'PL26 the held-back results are recorded in reverse order on an interrupt (review r2 RD)|killed|            for k in sorted(done_res):|||            for k in sorted(done_res, reverse=True):'
  'PL27 a unit that ran on a moved tree is stored (the taint skip is removed) (review r2 F1)|killed|            elif kind == "run" and k in tainted:|||            elif False:'
  'PL28 the identity is checked before a start only on an idle pool (review r2 F1)|killed|                    if started_any:  # before EVERY start|||                    if started_any and not running:  # before EVERY start'
  'PL29 the window units are not marked tainted when the check fails (review r2 F1)|killed|            tainted.update(names)|||            pass'
  'PL0 no-op: a comment appended to the engine (must NOT be killed)|survives|def lane_of(u, table):|||def lane_of(u, table):  # no-op'
)

mkcopy() { # mkcopy <dest-root> : the runner tree
  mkdir -p "$1/scripts" || return 1
  cp "$root/scripts/run_full_suite.sh" "$1/scripts/" && cp -R "$root/scripts/full_suite" "$1/scripts/full_suite" && cp -R "$root/scripts/lib" "$1/scripts/lib"
}
apply() { # apply <engine> <old> <new>: exactly one occurrence
  python3 -I - "$1" "$2" "$3" <<'PY'
import sys
p, old, new = sys.argv[1:4]
old, new = old.replace("\\n", "\n"), new.replace("\\n", "\n")  # a literal backslash-n in a row is a line break
s = open(p).read()
n = s.count(old)
if n != 1:
    sys.stderr.write("stale mutant: %d matches for %r\n" % (n, old[:70])); sys.exit(1)
open(p, "w").write(s.replace(old, new))
PY
}
one_mutant() {
  local i=$1 m id rest want old new d a pc fl verdict
  m=${mutants[$i]}; id=${m%% *}
  rest=${m#*|}; want=${rest%%|*}; rest=${rest#*|}; old=${rest%%|||*}; new=${rest#*|||}
  d=$tmp/m$i; mkcopy "$d" || { echo "FAIL $id: no copy"; return; }
  if ! apply "$d/scripts/full_suite/run_full_suite.py" "$old" "$new" 2>"$d/err"; then echo "FAIL $id: $(cat "$d/err")"; return; fi
  python3 -I -m py_compile "$d/scripts/full_suite/run_full_suite.py" 2>"$d/pc" && pc=ok || pc=BROKEN
  FSR_RUNNER=$d/scripts/run_full_suite.sh bash "$suite" >"$d/log" 2>&1; a=$?
  grep -q '^FAIL ' "$d/log" && fl=yes || fl=no
  verdict=PASS
  if [ "$pc" != ok ]; then verdict=FAIL
  elif [ "$want" = killed ] && { [ "$a" = 0 ] || [ "$fl" != yes ]; }; then verdict=FAIL
  elif [ "$want" = survives ] && [ "$a" != 0 ]; then verdict=FAIL; fi
  echo "$verdict $id: compiles=$pc suite-rc=$a fail-line=$fl (expected $want) first-failure=$(grep -m1 '^FAIL' "$d/log" | cut -c6-80)"
}
fail=0
mkcopy "$tmp/ctl" || exit 2
FSR_RUNNER=$tmp/ctl/scripts/run_full_suite.sh bash "$suite" >"$tmp/ctl.log" 2>&1; a=$?
if [ "$a" = 0 ]; then echo "PASS control: the unmutated runner copy passes the suite"; else echo "FAIL control: suite rc=$a: $(grep -m1 '^FAIL' "$tmp/ctl.log")"; fail=1; fi
sel=()
for i in "${!mutants[@]}"; do
  id=${mutants[$i]%% *}
  if [ -n "${RFS_PAR_MUT_ONLY:-}" ]; then case ",$RFS_PAR_MUT_ONLY," in *",$id,"*) ;; *) continue ;; esac; fi
  sel+=("$i")
done
export -f one_mutant mkcopy apply
export tmp root suite
printf '%s\0' "${mutants[@]}" >"$tmp/mutants.bin"
printf '%s\n' "${sel[@]}" | xargs -P "$jobs" -I{} bash -c 'mapfile -d "" -t mutants <"$tmp/mutants.bin"; one_mutant "$1" >"$tmp/v$1"' _ {}
for i in "${sel[@]}"; do
  if [ -f "$tmp/v$i" ]; then cat "$tmp/v$i"; grep -q '^PASS' "$tmp/v$i" || fail=1
  else echo "FAIL ${mutants[$i]%% *}: no verdict"; fail=1; fi
done
echo "RESULT: mutants=${#sel[@]} $([ "$fail" = 0 ] && echo 'all as declared' || echo 'FAILED')"
[ "$fail" = 0 ]
