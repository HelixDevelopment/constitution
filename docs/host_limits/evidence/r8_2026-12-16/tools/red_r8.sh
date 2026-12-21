#!/usr/bin/env bash
# red_r8.sh <worktree> <out dir (new)> [base commit, default a3020a78]
# Review r8 (round-3 fixer) final RED: the round's FINAL test files run against the SOURCES of the base commit.
# Builds <out>/tree from `git archive <base>` (the source files only), overlays the worktree's test files, and runs,
# one suite at a time with nice -n 10, each with a header (suite, base, sha256 of the source under test, start, load)
# and a footer with the suite's own exit status, captured on the line right after the command (no pipe, §11.4.273(g)).
# The gate's gold cases are taken mechanically from the worktree's cm_host_limits_derived_mutation_test.sh: every line
# before its mutant table `muts=(`, then `echo "fail=$fail"; exit "$fail"` (the mutant loop needs the gate text it
# mutates, which the base does not have).
# Exit: 0 when the tree was built and every suite ran (RED suites are expected to fail), 2 on a setup error.
set -u
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
wt="${1:?worktree}"; out="${2:?out dir}"; base="${3:-48000edf}"
[ ! -e "$out" ] || { echo "out dir exists: $out"; exit 2; }
mkdir -p "$out" && out="$(cd "$out" && pwd)" || exit 2   # absolute: every suite runs in $tree, so a relative TMPDIR broke mktemp (attempt 1)
tree="$out/tree"; tmpd="$out/tmp"
mkdir -p "$tree" "$tmpd" || exit 2
export TMPDIR="$tmpd"
git -C "$wt" archive "$base" scripts/lib scripts/host_limits scripts/gates/cm_host_limits_derived.sh \
  scripts/fastcycle scripts/codegraph config/host_limits | tar -x -C "$tree" || exit 2
for f in scripts/lib/test_host_capacity.sh scripts/lib/test_host_capacity_oracle.py \
         scripts/host_limits/test_scan_host_literals_base.py \
         scripts/fastcycle/tests/test_precheck_mem_cap_host_adaptive.py scripts/codegraph/tests/test_unit_safe.sh \
         scripts/host_limits/test_gate_sweep_seam.sh; do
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
# r8: the codegraph unit cases U85 (NOTICE surfaced, shorter-only hook) and U86 (measured cores reach the reserves) against the
# round-7 codegraph_safe.sh; the sweep-seam test against the round-7 registry (no CM-HOST-LIMITS-DERIVED row there)
run codegraph_U85_U86 scripts/codegraph/codegraph_safe.sh env ONLY=U85,U86 bash scripts/codegraph/tests/test_unit_safe.sh
mkdir -p "$tree/config"; git -C "$wt" show "$base:config/constitution_rules_sweep.tsv" > "$tree/config/constitution_rules_sweep.tsv"
git -C "$wt" show "$base:config/constitution_rules_sweep_unregistered.tsv" > "$tree/config/constitution_rules_sweep_unregistered.tsv"
mkdir -p "$tree/scripts/lib"; git -C "$wt" archive "$base" scripts/verify-all-constitution-rules.sh scripts/lib/constitution_rule_audits.sh | tar -x -C "$tree"
run sweep_seam config/constitution_rules_sweep.tsv bash scripts/host_limits/test_gate_sweep_seam.sh
exit 0
