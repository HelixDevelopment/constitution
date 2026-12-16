#!/usr/bin/env bash
# survivor_driver.sh <repo tree> <out dir> — apply each reviewer mutant to a scratch copy of <repo tree> and run the tests that
# existed at that tree: the whole schedule suite for the scheduler mutants, cases FF1t/FF1i for the calibrator mutant. A rc 0 /
# fail=0 line means the mutant SURVIVED those tests. SIGINT is reset to default before every run.
set -uo pipefail
TREE="${1:?tree}"; OUT="${2:?out}"; HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
run_int() { python3 -I -c 'import os, signal, sys; signal.signal(signal.SIGINT, signal.SIG_DFL); os.execvp(sys.argv[1], sys.argv[1:])' "$@"; }
S="$(mktemp -d)" || exit 2; trap 'rm -rf -- "${S:?}"' EXIT
for m in MA_nopsi_mem0 MA2_refuse_only_with_cpu MB_weekly_bypass MD_refusal_counts_skip ME_first_note_only MS1_commit_last_sig_wins; do
  mkdir -p "$S/$m"; cp -r "$TREE/scripts" "$TREE/tests" "$S/$m/"
  python3 -I "$HERE/reviewer_mutants.py.txt" "$m" "$S/$m/scripts/jev" || { echo "$m SETUP-ERROR"; continue; }
  while :; do l="$(cut -d' ' -f1 /proc/loadavg)"; awk -v l="$l" 'BEGIN{exit !(l<20)}' && break; sleep 10; done
  rc=0
  if [ "$m" = MS1_commit_last_sig_wins ]; then
    JEV_ADAPTIVE_CASES="FF1t FF1i" JEV_ADAPTIVE_SKIP_MUTANTS=1 run_int bash "$S/$m/tests/jev/test_jev_calibrate_adaptive.sh" > "$OUT/SURVIVOR_old_$m.log" 2>&1 || rc=$?
  else
    run_int bash "$S/$m/tests/jev/test_jev_calibrate_schedule.sh" > "$OUT/SURVIVOR_old_$m.log" 2>&1 || rc=$?
  fi
  printf '%s rc=%s %s\n' "$m" "$rc" "$(grep -E '^# .*pass=[0-9]+ fail=[0-9]+' "$OUT/SURVIVOR_old_$m.log" | tail -1)"
  grep '^FAIL' "$OUT/SURVIVOR_old_$m.log" | head -5 | sed 's/^/    /'
done
