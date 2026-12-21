#!/usr/bin/env bash
# red_final.sh <worktree> <out dir (new)> [base commit, default a3020a78]
# Review r7 (round-2 fixer) final RED: the round's FINAL test files run against the SOURCES of the base commit.
# Builds <out>/tree from `git archive <base>` (the source files only), overlays the worktree's test files, and runs,
# one suite at a time with nice -n 10, each with a header (suite, base, sha256 of the source under test, start, load)
# and a footer with the suite's own exit status, captured on the line right after the command (no pipe, §11.4.273(g)).
# The gate's gold cases are taken mechanically from the worktree's cm_host_limits_derived_mutation_test.sh: every line
# before its mutant table `muts=(`, then `echo "fail=$fail"; exit "$fail"` (the mutant loop needs the gate text it
# mutates, which the base does not have).
# Exit: 0 when the tree was built and every suite ran (RED suites are expected to fail), 2 on a setup error.
set -u
wt="${1:?worktree}"; out="${2:?out dir}"; base="${3:-a3020a781a16c77617949d8ac2d1056195209256}"
[ ! -e "$out" ] || { echo "out dir exists: $out"; exit 2; }
mkdir -p "$out" && out="$(cd "$out" && pwd)" || exit 2   # absolute: every suite runs in $tree, so a relative TMPDIR broke mktemp (attempt 1)
tree="$out/tree"; tmpd="$out/tmp"
mkdir -p "$tree" "$tmpd" || exit 2
export TMPDIR="$tmpd"
git -C "$wt" archive "$base" scripts/lib scripts/host_limits scripts/gates/cm_host_limits_derived.sh \
  scripts/fastcycle scripts/codegraph config/host_limits | tar -x -C "$tree" || exit 2
for f in scripts/lib/test_host_capacity.sh scripts/lib/test_host_capacity_oracle.py \
         scripts/host_limits/test_scan_host_literals_base.py \
         scripts/fastcycle/tests/test_precheck_mem_cap_host_adaptive.py; do
  [ -f "$wt/$f" ] || { echo "missing in worktree: $f"; exit 2; }
  mkdir -p "$tree/$(dirname "$f")"; cp "$wt/$f" "$tree/$f" || exit 2
done
python3 - "$wt/scripts/gates/cm_host_limits_derived_mutation_test.sh" "$tree/scripts/gates/gate_gold_from_worktree.sh" <<'PYEOF' || exit 2
import sys
src = open(sys.argv[1]).read().split("\n")
cut = [i for i, ln in enumerate(src) if ln.startswith("muts=(")]
assert len(cut) == 1, f"mutant table start found {len(cut)} times"
body = src[:cut[0]] + ['echo "fail=$fail"; exit "$fail"', ""]
open(sys.argv[2], "w").write("\n".join(body))
PYEOF
run() { # run <name> <source under test> <command...>
  local name="$1" srcf="$2"; shift 2
  local log="$out/$name.log" rc
  {
    echo "# RED final: $name; base $base; worktree test files; source under test $srcf sha256 $(sha256sum "$tree/$srcf" | cut -d' ' -f1)"
    echo "# start $(date -u +%FT%TZ) loadavg $(cat /proc/loadavg)"
    echo "# command: $*"
  } > "$log"
  (cd "$tree" && nice -n 10 "$@") >> "$log" 2>&1
  rc=$?
  echo "# exit $rc end $(date -u +%FT%TZ)" >> "$log"
  echo "$name: exit $rc"
}
run test_host_capacity scripts/lib/host_capacity.sh bash scripts/lib/test_host_capacity.sh
run precheck_mem_cap scripts/fastcycle/review/lib/precheck_pack_run.py python3 scripts/fastcycle/tests/test_precheck_mem_cap_host_adaptive.py
run scanner_base_helpers scripts/host_limits/scan_host_literals.py python3 -W error scripts/host_limits/test_scan_host_literals_base.py
run gate_gold scripts/gates/cm_host_limits_derived.sh bash scripts/gates/gate_gold_from_worktree.sh
exit 0
