#!/usr/bin/env bash
# final_runs.sh <worktree> <run number> <out dir> [suite ...]
# Review r7 final runs: every suite one at a time, nice -n 10, each log starting with a header (run, suite, start time,
# head, count of modified tracked files, /proc/loadavg) and the command, and ending with the exit status and end time.
# Waits (polling every 20 s) while the 1-minute load is above LOAD_MAX (default 25) before each suite.
# Exit: 0 when every suite exited 0, 1 otherwise, 2 on a setup error.
set -u
wt="${1:?worktree}"; run="${2:?run number}"; out="${3:?out dir}"; shift 3
LOAD_MAX="${LOAD_MAX:-25}"
tmpd="${out:?}/tmp"
mkdir -p "$out" "$tmpd" || exit 2
cd "$wt" || exit 2
declare -A CMD=(
  [test_host_capacity]="bash scripts/lib/test_host_capacity.sh"
  [host_capacity_mutation]="bash scripts/lib/test_host_capacity_mutation.sh"
  [precheck_mem_cap]="python3 scripts/fastcycle/tests/test_precheck_mem_cap_host_adaptive.py"
  [precheck_mem_cap_mutations]="python3 scripts/fastcycle/tests/test_precheck_mem_cap_host_adaptive.py --mutations"
  [scanner_selftest]="python3 -W error scripts/host_limits/scan_host_literals.py --selftest"
  [scanner_base_helpers]="python3 -W error scripts/host_limits/test_scan_host_literals_base.py"
  [gate_cm_host_limits_derived]="bash scripts/gates/cm_host_limits_derived.sh"
  [gate_cm_host_limits_derived_mutation]="bash scripts/gates/cm_host_limits_derived_mutation_test.sh"
  [codegraph_test_unit_safe]="bash scripts/codegraph/tests/test_unit_safe.sh"
  [sweep_seam]="bash scripts/host_limits/test_gate_sweep_seam.sh"
  [test_memfloor_mutations]="env TMPDIR=$tmpd bash scripts/codegraph/tests/test_memfloor_mutations.sh"
)
ORDER=(test_host_capacity host_capacity_mutation precheck_mem_cap precheck_mem_cap_mutations scanner_selftest
       scanner_base_helpers gate_cm_host_limits_derived gate_cm_host_limits_derived_mutation codegraph_test_unit_safe
       test_memfloor_mutations sweep_seam)
[ "$#" -gt 0 ] && ORDER=("$@")
load1() { cut -d' ' -f1 /proc/loadavg; }
over() { awk -v l="$(load1)" -v m="$LOAD_MAX" 'BEGIN { exit !(l > m) }'; }
all=0
summary="$out/run${run}_summary.txt"
: > "$summary"
for s in "${ORDER[@]}"; do
  c="${CMD[$s]-}"
  [ -n "$c" ] || { echo "unknown suite $s" >&2; exit 2; }
  while over; do sleep 20; done
  log="$out/run${run}_${s}.log"
  head="$(git rev-parse HEAD)"; dirty="$(git status --porcelain --untracked-files=no | wc -l)"
  {
    echo "# run $run $s start $(date -u +%FT%TZ) head $head dirty=$dirty loadavg $(cat /proc/loadavg)"
    echo "# command: $c"
  } > "$log"
  t0=$(date +%s)
  nice -n 10 bash -c "$c" >> "$log" 2>&1
  rc=$?
  echo "# exit=$rc end $(date -u +%FT%TZ)" >> "$log"
  printf '%s\t%s\t%ss\n' "$s" "$rc" "$(( $(date +%s) - t0 ))" >> "$summary"
  [ "$rc" -eq 0 ] || all=1
done
echo "# run $run done $(date -u +%FT%TZ) all=$all" >> "$summary"
exit "$all"
