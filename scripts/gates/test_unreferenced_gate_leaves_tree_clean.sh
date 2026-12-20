#!/usr/bin/env bash
# test_unreferenced_gate_leaves_tree_clean.sh -- proves that running
# cm_unreferenced_gate_bound_or_retired.sh with NO --result argument leaves a
# clean `git status` (the gate must not rewrite the tracked
# scripts/gates/wiring_sweep_result.tsv as a side effect of a check run), and
# that an explicit --result PATH is still honoured (the writer still works).
# Runs in a throwaway `git clone --no-local` of HEAD with origin removed, so the
# real worktree is never touched. Exit 0 PASS / 1 FAIL / 2 cannot run.
set -uo pipefail
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
TOP=$(git -C "$HERE" rev-parse --show-toplevel 2>/dev/null) || { echo "REFUSE: not in a git tree"; exit 2; }
W=$(mktemp -d) || exit 2
trap 'rm -rf "${W:?}"' EXIT
git clone -q --no-local "$TOP" "$W/c" 2>/dev/null || { echo "REFUSE: clone failed"; exit 2; }
git -C "$W/c" remote remove origin 2>/dev/null
G="$W/c/scripts/gates/cm_unreferenced_gate_bound_or_retired.sh"
[ -x "$G" ] || { echo "REFUSE: gate missing in clone"; exit 2; }
fail=0
env -i PATH=/usr/bin:/bin HOME="$W/h" nice -n 15 "$G" >"$W/out1" 2>&1; rc1=$?
dirty=$(git -C "$W/c" status --porcelain --untracked-files=no)
# control needle: the gate must really have run (printed its disposition line)
if ! grep -q 'dispositions:' "$W/out1"; then echo "FAIL: gate did not run (rc=$rc1): $(head -3 "$W/out1")"; exit 1; fi
if [ -n "$dirty" ]; then echo "FAIL T1: default run modified tracked files: $dirty"; fail=1; else echo "PASS T1: default run leaves git status clean"; fi
git -C "$W/c" checkout -q -- . 2>/dev/null
env -i PATH=/usr/bin:/bin HOME="$W/h" nice -n 15 "$G" --result "$W/explicit.tsv" >"$W/out2" 2>&1
if [ -s "$W/explicit.tsv" ] && grep -q '^sweep-verdict' "$W/explicit.tsv"; then echo "PASS T2: explicit --result still written"; else echo "FAIL T2: explicit --result not written"; fail=1; fi
[ -z "$(git -C "$W/c" status --porcelain --untracked-files=no)" ] || { echo "FAIL T3: explicit run touched tracked files"; fail=1; }
exit $fail
