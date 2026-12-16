#!/usr/bin/env bash
# run_all_files.sh <evidence dir> — the 17 suite files (s1's 14 plus 3 new ones; the adaptive suite as 3 shards), twice, one at a time, nice 10, a load gate,
# a 600 s cap per file. Writes <dir>/run<N>_<name>.log and <dir>/runs.tsv (run, name, rc, seconds, summary line, code head).
# SIGINT is reset to its default before every file (an async job of a non-interactive shell starts with SIGINT ignored, which
# silently turns the INT cases of FF1i/FC1 into no-ops: rc 0 instead of 130; seen in the first r10 full run).
# The live suite is pointed at a NONEXISTENT alias so it SKIPs before any call (no real claude/kimi/pi/opencode is started).
set -uo pipefail
EV="$1"; REPO="$(git rev-parse --show-toplevel)"; HEADC="$(git -C "$REPO" rev-parse HEAD)"
FILES="test_calibrate_per_endpoint test_calibration_math test_jev_calibrate_gate_rows test_jev_calibrate_live test_jev_calibrate_samples test_jev_calibrate_schedule test_jev_calibrate_unreadable_matrix test_jev_calibrate_unreadable_matrix_status test_jev_calibrate_hard_ceiling test_jev_calibrate_schedule_production test_jev_calibrate_skeleton test_jev_calibration_contract test_jev_calibration_safety test_pi_gate_calibration_sample test_jev_calibrate_adaptive test_jev_calibrate_adaptive_shard2 test_jev_calibrate_adaptive_shard3"
: > "$EV/runs.tsv"
for run in 1 2; do
  for f in $FILES; do
    while :; do l="$(cut -d' ' -f1 /proc/loadavg)"; awk -v l="$l" 'BEGIN{exit !(l<25)}' && break; sleep 10; done
    t0=$(date +%s); rc=0
    JEV_LIVE_ALIAS=s2-nonexistent-alias nice -n 10 timeout 600 python3 -I -c 'import os, signal, sys; signal.signal(signal.SIGINT, signal.SIG_DFL); os.execvp(sys.argv[1], sys.argv[1:])' bash "$REPO/tests/jev/$f.sh" > "$EV/run${run}_$f.log" 2>&1 || rc=$?
    t1=$(date +%s)
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$run" "$f" "$rc" "$((t1-t0))" "$(grep -E '^# .*pass=[0-9]+ fail=[0-9]+' "$EV/run${run}_$f.log" | tail -1)" "$HEADC" >> "$EV/runs.tsv"
  done
done
echo ALLDONE >> "$EV/runs.tsv"
