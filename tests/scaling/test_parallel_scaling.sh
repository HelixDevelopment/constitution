#!/usr/bin/env bash
# tests/scaling/test_parallel_scaling.sh -- scaling: a REAL, hermetic parallel-scaling assertion.
#
# Purpose
#   Close the §11.4.27 `scaling` test-type gap with an entry point that ramps PARALLELISM against local
#   CPU work and measures the wall-clock curve. It asserts a DEFENSIBLE property -- that raising
#   parallelism from 1 to 4 does not make the same bounded batch of work slower -- not a fantasy speedup
#   number. There is no network, no gateway, no provider key and no external service in the path: the
#   work units are real processes doing real CPU work (§11.4.289).
#
# Usage
#   bash tests/scaling/test_parallel_scaling.sh
#   Exit 0 = PASS, 1 = FAIL, 77 = SKIP (honest skip, reason on one line), 2 = config error.
#
# Inputs
#   Env (all optional, all bounded):
#     SCALING_UNITS      work units per level (fixed batch size)     (default 16)
#     SCALING_REPS       repetitions per level, median is taken      (default 3)
#     SCALING_LOOP_N     inner loop iterations per unit (CPU work)   (default 1000000)
#     SCALING_TOLERANCE  allowed P4/P1 ratio in percent for NON-REGRESSION (default 110)
#     SCALING_SPEEDUP_PCT minimum speedup P4 must reach, in percent of P1 (default 75)
#   No repository file is read or modified.
#
# Outputs
#   - one `ok`/`FAIL` line per assertion;
#   - a MEASURED CURVE table: per level, the three repetitions, the median, and the speedup vs P1;
#   - the host load average at start and end (so a reader can judge the environment);
#   - a final `RESULT: PASS|FAIL|SKIP` line.
#
# Side-effects
#   Spawns up to SCALING_UNITS concurrent python3 processes per level inside one mktemp -d sandbox,
#   destroyed by the EXIT trap (guarded ${SB:?}, §11.4.287). Nothing outside the sandbox is written.
#
# Dependencies
#   bash, python3 (the real CPU work unit), xargs (bounded -P parallelism), date (monotonic +%s%N),
#   sort, awk, seq, mktemp. Missing python3 or xargs => SKIP 77, never a fake PASS.
#
# Cross-references
#   §11.4.27 (test-type coverage) / §11.4.50 (determinism: 3 repetitions, median, bounded) /
#   §11.4.273 (instrument honesty: monotonic clock, median not mean, load reported) / §11.4.289 (live,
#   no mock: the work is really executed) / §11.4.6 (an untrustworthy measurement is SKIPPED, never
#   asserted) / §11.4.18 (this block) / §11.4.287 (guarded cleanup) / §11.4.3 (SKIP carries a reason).
#
# The properties, and WHY the tolerances are 10 % (non-regression) and 25 % (anti-serialisation)
#   ASSERT 1: every level exits 0 and every level really ran SCALING_UNITS units (a level that ran zero
#             units would otherwise look infinitely fast -- the §11.4.201 false-PASS shape).
#   ASSERT 2 (NON-REGRESSION, the requested property): median_wall(P4) <= median_wall(P1) * 110 / 100.
#   ASSERT 3 (ANTI-SERIALISATION): median_wall(P4) <= median_wall(P1) * 75 / 100, i.e. at least a 1.33x
#             speedup -- only checked when nproc >= 2 (a uniprocessor SKIPs, see below).
#   ASSERT 2 ALONE IS NOT ENOUGH and saying so is the point: a runner that silently IGNORES the
#   parallel flag executes 16 units serially at every level, so P4 wall == P1 wall and a 110 % band
#   PASSES it. Assertion 3 is what makes a serialised run FAIL, so the test guards the real failure mode
#   rather than only the pathological slowdown. Both bands are wide relative to the measured gap:
#   MEASURED on a 16-core host at load ~15-16.7 (already saturated, deliberately included):
#     P1 median 3395 ms, P2 2043 ms (1.66x), P4 1441 ms (2.36x, ratio 0.42), P8 890 ms (3.81x).
#   Physics on an idle >=4-core host predicts ~4x, so a 1.33x floor is a low bar a working parallel path
#   clears with ~3x of margin, while a serialised one (ratio 1.00) cannot clear it. 10 % / 25 % absorb
#   scheduler jitter and process-spawn skew on a shared host without hiding a regression. This test still
#   asserts DIRECTION and the absence of serialisation, NOT a throughput claim.
#
#   SKIP (exit 77) instead of asserting when the environment cannot support a meaningful measurement:
#     - the tooling is absent;
#     - nproc < 2: no parallelism is possible, so a speedup assertion would be measuring the hardware;
#     - loadavg(1m) > 2 x nproc, i.e. the host is thrashing so hard that wall-clock is measuring the
#       scheduler, not this test's parallelism. (Bounded and stated rather than guessed: at load == nproc
#       the measurement was MEASURED above to still be decisive, so the skip only fires well above that.)
set -u
# git-env-hermetic: clear the caller's repository-locating git variables (list = CL_GIT_SCRUB_VARS of
# scripts/lib/constitution_layout.sh) so this test behaves identically under a hook.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v

T_NAME=test_parallel_scaling
UNITS="${SCALING_UNITS:-16}"
REPS="${SCALING_REPS:-3}"
# A measurement this noisy cannot support a claim either way. When the same level's repetitions spread by
# more than this percentage of its median, the host was too contended to measure and the test SKIPS with a
# reason (§11.4.3) instead of asserting on noise — measured 2026-12-04: the same suite returned PASS alone and
# FAIL immediately after another test, because one P8 repetition was starved (611 / 1861 / 610 ms). A test
# that flips on host load is a defect in the TEST (§11.4.50), not bad luck.
NOISE_PCT="${SCALING_NOISE_PCT:-60}"
LOOP_N="${SCALING_LOOP_N:-1000000}"
TOL_PCT="${SCALING_TOLERANCE:-110}"
SPEEDUP_PCT="${SCALING_SPEEDUP_PCT:-75}"
LEVELS=(1 2 4 8)

PASS=0; FAIL=0
ok()   { PASS=$((PASS + 1)); printf 'ok   %s\n' "$1"; }
nok()  { FAIL=$((FAIL + 1)); printf 'FAIL %s\n' "$1"; }
skip() { # skip <detail> [<closed-reason-code>] -- CON-661: the runner reads exactly one line,
  # `SKIP reason=<code>` as the LAST non-empty line, plus exit 77 (scripts/run_full_suite.sh). The old
  # helper printed `RESULT: SKIP` last, so every skip was read as a FAIL (section 11.4.201(1)).
  printf 'SKIP %s\n' "$1"
  printf 'SKIP reason=%s\n' "${2:-hardware_not_present}"
  exit 77
}
die()  { printf 'CONFIG-ERROR %s\nRESULT: CONFIG-ERROR\n' "$1" >&2; exit 2; }

case "$UNITS" in ''|*[!0-9]*) die "SCALING_UNITS must be a positive integer";; esac
case "$REPS" in ''|*[!0-9]*) die "SCALING_REPS must be a positive integer";; esac

SB="$(mktemp -d "${TMPDIR:-/tmp}/scaling.XXXXXX")" || die "mktemp -d failed"
cleanup() { [ -n "${SB:-}" ] && [ -d "$SB" ] && rm -rf -- "${SB:?}"; }
trap cleanup EXIT INT TERM

echo "== $T_NAME (sandbox $SB)"
echo "   units=$UNITS reps=$REPS loop_n=$LOOP_N levels=${LEVELS[*]} tolerance=${TOL_PCT}% speedup_floor=${SPEEDUP_PCT}%"

# --- pre-flight ------------------------------------------------------------------------------------
command -v python3 >/dev/null 2>&1 || skip "reason=missing_tool:python3 (no real CPU work unit available)" topology_unsupported
command -v xargs   >/dev/null 2>&1 || skip "reason=missing_tool:xargs (no bounded parallel runner)" topology_unsupported
case "$(date +%s%N)" in *[!0-9]*|"") skip "reason=missing_capability:nanosecond-clock (date +%s%N unusable)" hardware_not_present;; esac
NPROC=$(getconf _NPROCESSORS_ONLN 2>/dev/null || nproc 2>/dev/null || echo 1)
case "$NPROC" in ''|*[!0-9]*) NPROC=1;; esac
[ "$NPROC" -ge 2 ] || skip "reason=uniprocessor:nproc=$NPROC -- no parallelism is possible, a speedup assertion would be measuring the hardware, not this test" hardware_not_present
LOAD1=$(cut -d' ' -f1 /proc/loadavg 2>/dev/null || echo 0)
LOAD1_SANE=$(awk -v a="$LOAD1" -v n="$NPROC" 'BEGIN{ if (a ~ /^[0-9]+\.?[0-9]*$/ && a > 2*n) print "no"; else print "yes" }')
if [ "$LOAD1_SANE" = "no" ]; then
  skip "reason=host_saturated:loadavg1=$LOAD1 > 2*nproc=$((2 * NPROC)) -- wall-clock would measure the scheduler, not this test's parallelism" hardware_not_present
fi

# --- the real work unit: genuine CPU work, one marker file per invocation -----------------------------
# The marker file is what proves the level really executed UNITS units (a level that silently ran zero
# units would otherwise look infinitely fast -- the §11.4.201 false-PASS shape).
cat >"$SB/unit.sh" <<'UNIT'
loop_n="$1"; marker="$2"
python3 -c "
s = 0
for i in range($loop_n): s += i * i
raise SystemExit(0 if s > 0 else 1)" || exit 1
: >"$marker"
UNIT
chmod +x "$SB/unit.sh"

now_ms() { date +%s%3N; }

declare -A MED
: >"$SB/curve.tsv"
printf 'level\trep\twall_ms\tunits_ran\tworst_rc\n' >"$SB/curve.tsv"

for P in "${LEVELS[@]}"; do
  for rep in $(seq 1 "$REPS"); do
    rm -f "$SB"/m-"$P"-*.marker
    t0="$(now_ms)"
    seq 1 "$UNITS" | xargs -P "$P" -I{} "$SB/unit.sh" "$LOOP_N" "$SB/m-$P-{}.marker" 2>"$SB/err-$P-$rep.log"
    rc=$?
    t1="$(now_ms)"
    ran=$(grep -c '' <(ls "$SB"/m-"$P"-*.marker 2>/dev/null) 2>/dev/null)
    [ -n "$ran" ] || ran=0
    printf '%s\t%s\t%s\t%s\t%s\n' "$P" "$rep" "$((t1 - t0))" "$ran" "$rc" >>"$SB/curve.tsv"
    [ "$rc" -eq 0 ] || nok "level P$P rep $rep: work units exited non-zero (rc=$rc) -- scaling measured over failures proves nothing"
    [ "$ran" -eq "$UNITS" ] || nok "level P$P rep $rep: only $ran/$UNITS units produced a marker -- the level did not really run the batch"
  done
  # median of the repetitions (median, not mean: one descheduled rep must not move the verdict, §11.4.273)
  MED[$P]="$(awk -F'\t' -v p="$P" '$1==p{print $3}' "$SB/curve.tsv" | sort -n | awk '{a[NR]=$1} END{ if (NR==0) {print ""} else if (NR%2) {print a[(NR+1)/2]} else {print int((a[NR/2]+a[NR/2+1])/2)} }')"
  [ -n "${MED[$P]}" ] || die "no measurements recorded for level P$P"
done

[ "$FAIL" -eq 0 ] && ok "no level errored and every level executed all $UNITS units ($(( ${#LEVELS[@]} * REPS )) runs)"

# --- determinism gate: refuse to assert on a host too noisy to measure --------------------------------
_noisy=""
for P in "${LEVELS[@]}"; do
  read -r _min _max <<EOF2
$(awk -F'\t' -v p="$P" '$1==p{print $3}' "$SB/curve.tsv" | sort -n | awk 'NR==1{min=$1} {max=$1} END{print min, max}')
EOF2
  if [ "${MED[$P]:-0}" -gt 0 ] && [ -n "${_min:-}" ] && [ -n "${_max:-}" ]; then
    _spread=$(( (_max - _min) * 100 / MED[$P] ))
    [ "$_spread" -gt "$NOISE_PCT" ] && _noisy="$_noisy P$P(${_spread}%)"
  fi
done
if [ -n "$_noisy" ]; then
  printf '   SKIP reason=host_noise: repetitions of the same level varied by more than %s%% of their median:%s\n' \
      "$NOISE_PCT" "$_noisy"
  printf '   The host was too contended to measure scaling. This is NOT a pass and NOT a failure (§11.4.3).\n'
  exit 77
fi

# --- the assertion: P4 must be no slower than P1 + tolerance -----------------------------------------
ALLOW_MS=$(( MED[1] * TOL_PCT / 100 ))
if [ "${MED[4]}" -le "$ALLOW_MS" ]; then
  ok "P4 median ${MED[4]} ms <= P1 median ${MED[1]} ms x ${TOL_PCT}% (= ${ALLOW_MS} ms) -- parallelism does not regress the batch"
else
  nok "P4 median ${MED[4]} ms > P1 median ${MED[1]} ms x ${TOL_PCT}% (= ${ALLOW_MS} ms) -- raising parallelism made the same work SLOWER"
fi

# --- the anti-serialisation assertion: a runner that IGNORES parallelism must not pass -----------------
# Without this, a level flag that is silently ignored scores P4 == P1 and clears the non-regression band.
FLOOR_MS=$(( MED[1] * SPEEDUP_PCT / 100 ))
if [ "${MED[4]}" -le "$FLOOR_MS" ]; then
  ok "P4 median ${MED[4]} ms <= P1 median ${MED[1]} ms x ${SPEEDUP_PCT}% (= ${FLOOR_MS} ms) -- real speedup, so parallelism is genuinely applied (not silently serialised)"
else
  nok "P4 median ${MED[4]} ms > P1 median ${MED[1]} ms x ${SPEEDUP_PCT}% (= ${FLOOR_MS} ms) -- no real speedup: the parallel flag is effectively ignored or the work is serialised"
fi

# --- evidence: the curve, printed so a human can see the shape ---------------------------------------
speedup() { awk -v p1="${MED[1]}" -v pn="$2" 'BEGIN{ if (pn+0 <= 0) {print "n/a"} else if (pn+0 > p1+0) {printf "%.2fx SLOWER", p1/pn} else {printf "%.2fx", p1/pn} }'; }
echo "-- EVIDENCE ($T_NAME): measured curve (median of $REPS reps; host load: start $LOAD1, now $(cut -d' ' -f1 /proc/loadavg 2>/dev/null || echo n/a), nproc $NPROC)"
printf '   %-8s %14s %10s   %s\n' "level" "reps (ms)" "median" "speedup vs P1"
for P in "${LEVELS[@]}"; do
  reps="$(awk -F'\t' -v p="$P" '$1==p{printf "%s%s", (n++?" / ":""), $3}' "$SB/curve.tsv")"
  printf '   %-8s %14s %10s   %s\n' "P$P" "$reps" "${MED[$P]}" "$(speedup 0 "${MED[$P]}")"
done
printf '   %-8s %14s %10s   %s\n' "verdict" "" "" "P4 allowed <= ${ALLOW_MS} ms (non-regression), <= ${FLOOR_MS} ms (speedup floor); measured ${MED[4]} ms"
[ "$FAIL" -eq 0 ] && printf '   %s\n' "note: this asserts DIRECTION (no regression), not a throughput claim; see the tolerance rationale in the header."
printf '   total assertions: %s passed, %s failed\n' "$PASS" "$FAIL"

if [ "$FAIL" -eq 0 ]; then printf 'RESULT: PASS\n'; exit 0; fi
printf 'RESULT: FAIL\n'; exit 1
