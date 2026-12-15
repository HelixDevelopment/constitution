#!/usr/bin/env bash
# s5_exp_driver.sh — the loop that produced s5_exp_{late,early,none}.log and s5_exp_runs.txt (2026-12-15),
# copied from the session transcript. $X was a scratch directory holding `jev/` = the scripts/jev of ab2a7df4
# plus the patch in s5_exp_instrumentation.diff. The test file was the worktree's tests/jev/test_jev_calibrate_adaptive.sh
# of ab2a7df4 (its S5 still had the golden-false at a bound equal to the budget). Kept for audit only; it is not run by
# any suite. EXP_ALIGN=late waits until the clock is >= .97 s past a whole second before RUN_START; early waits for the
# next whole second; none does not align. Each run records one line per calibrator run: t0 (just before RUN_START),
# adm (first admission), the whole-second values the calibrator read, TO, grace and budget.
set -u
X="${X:?scratch directory with the instrumented jev/ copy}"
for a in late early none late early none late early none late early none late early none; do
  L="$X/exp_$a.log"; : >> "$L"
  out="$(EXP_ALIGN=$([ $a = none ] || echo $a) EXP_LOG="$L" JEV_ADAPTIVE_SRC="$X/jev" JEV_ADAPTIVE_CASES=S5 JEV_ADAPTIVE_SKIP_MUTANTS=1 nice -n 10 timeout 300 bash tests/jev/test_jev_calibrate_adaptive.sh 2>&1)"; rc=$?
  printf '%s rc=%s %s | %s\n' "$a" "$rc" "$(printf '%s\n' "$out" | grep -c '^FAIL')" "$(printf '%s\n' "$out" | grep -E '^FAIL|^# ' | tr '\n' ' ' | cut -c1-200)"
done 2>&1 | tee "$X/exp_runs.txt"
