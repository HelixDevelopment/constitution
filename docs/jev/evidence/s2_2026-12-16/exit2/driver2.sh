#!/usr/bin/env bash
# driver.sh <rev> <outdir> <mutant...> : runs the suite files of <rev> against each reviewer mutant (source file taken from the review's mutant tree)
set -uo pipefail
REV="${1:?}"; OUT="${2:?}"; shift 2
W=/mnt/DATA7TB/claude-tmp/jc2work; R=/mnt/DATA7TB/claude-tmp/reviews/jevcal-r1.jWMRuY/_review/mut; REPO=/mnt/DATA7TB/claude-tmp/wt-jev-calib2
mkdir -p "$OUT"; : > "$OUT/summary.tsv"
gate() { while :; do l="$(cut -d' ' -f1 /proc/loadavg)"; awk -v l="$l" 'BEGIN{exit !(l<25)}' && break; sleep 15; done; }
for m in "$@"; do
  D="$W/tree/$m.$$"; mkdir -p "$D"; git -C "$REPO" archive "$REV" scripts/jev scripts/post_update_hook.sh tests/jev docs/jev plugins/pi-jev-gate | tar -x -C "$D"
  case "$m" in C*|ZZ_CONTROL_cal*) f=scripts/jev/jev-calibrate.sh; tests="test_jev_calibration_safety test_jev_calibrate_adaptive:H" ;; *) f=scripts/jev/jev-calibrate-schedule.sh; tests="test_jev_calibrate_schedule test_jev_calibrate_unreadable_matrix test_jev_calibrate_unreadable_matrix_status test_jev_calibrate_hard_ceiling test_jev_calibrate_schedule_production" ;; esac
  case "$m" in H*|F4*) tests="test_jev_calibrate_hard_ceiling" ;; F7*) tests="test_jev_calibrate_unreadable_matrix" ;; F8*) tests="test_jev_calibrate_unreadable_matrix_status" ;; F9*) tests="test_jev_calibrate_schedule_production" ;; C*|ZZ_CONTROL_cal*) tests="test_jev_calibration_safety" ;; esac   # the new test aimed at this mutant
  git -C "$REPO" show "a3818fad:$f" > "$D/base"; git -C "$REPO" show "$REV:$f" > "$D/ours"; git merge-file -p "$D/ours" "$D/base" "$R/$m/$f" > "$D/merged" || { echo "$m SETUP-ERROR merge conflict" >> "$OUT/summary.tsv"; continue; }
  diff "$D/base" "$R/$m/$f" | grep "^[<>]" > "$D/d1"; diff "$D/ours" "$D/merged" | grep "^[<>]" > "$D/d2"
  cmp -s "$D/d1" "$D/d2" || { echo "$m SETUP-ERROR changed lines differ" >> "$OUT/summary.tsv"; continue; }
  cp "$D/merged" "$D/$f"
  # run only the unmutated-subject part of the matrix tests: their own inline mutants are not the instrument here
  for t in "$D"/tests/jev/test_jev_calibrate_unreadable_matrix.sh "$D"/tests/jev/test_jev_calibrate_hard_ceiling.sh "$D"/tests/jev/test_jev_calibrate_schedule_production.sh "$D"/tests/jev/test_jev_calibration_safety.sh; do
    [ -f "$t" ] && sed -i '/^# ---- mutants:/,$c finish' "$t"; done
  verdict=SURVIVED
  for spec in $tests; do
    t="${spec%%:*}"; [ -f "$D/tests/jev/$t.sh" ] || continue
    envs=(JEV_LIVE_ALIAS=absent-alias-zz TMPDIR="$W/tmp")
    [ "$spec" = "${spec%:H}" ] || envs+=(JEV_ADAPTIVE_CASES="H1 H2 H3 H4" JEV_ADAPTIVE_SKIP_MUTANTS=1 JEV_ADAPTIVE_SHARD=all)
    gate; rc=0; env "${envs[@]}" nice -n 10 timeout 1200 bash "$D/tests/jev/$t.sh" > "$OUT/${m}__$t.log" 2>&1 || rc=$?
    s="$(grep -E '^# .*pass=[0-9]+ fail=[0-9]+' "$OUT/${m}__$t.log" | tail -1)"
    n="$(grep '^FAIL - ' "$OUT/${m}__$t.log" | grep -vc 'MUTANT-SETUP-ERROR')"
    printf '%s\t%s\trc=%s\tFAIL-lines=%s\t%s\n' "$m" "$t" "$rc" "$n" "$s" >> "$OUT/summary.tsv"
    if [ "$rc" != 0 ] && [ "$n" -gt 0 ]; then verdict=KILLED; break; fi
  done
  printf '%s\t%s\n' "$m" "$verdict" >> "$OUT/summary.tsv"
done
echo DONE >> "$OUT/summary.tsv"
