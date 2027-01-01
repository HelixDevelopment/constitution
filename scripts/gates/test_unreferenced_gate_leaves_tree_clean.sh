#!/usr/bin/env bash
# test_unreferenced_gate_leaves_tree_clean.sh -- proves that running
# cm_unreferenced_gate_bound_or_retired.sh with NO --result argument leaves a
# clean `git status` (the gate must not write scripts/gates/wiring_sweep_result.tsv,
# now untracked and ignored, as a side effect of a check run: T1b), and
# that an explicit --result PATH is still honoured (the writer still works).
# Runs in a throwaway `git clone --no-local` of HEAD with origin removed, so the
# real worktree is never touched. Exit 0 PASS / 1 FAIL / 2 cannot run.
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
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
dirty=$(git -C "$W/c" status --porcelain)
# control needle: the gate must really have run (printed its disposition line)
if ! grep -q 'dispositions:' "$W/out1"; then echo "FAIL: gate did not run (rc=$rc1): $(head -3 "$W/out1")"; exit 1; fi
if [ -n "$dirty" ]; then echo "FAIL T1: default run modified tracked files: $dirty"; fail=1; else echo "PASS T1: default run leaves git status clean"; fi
# T1b: status hides ignored files, so ask for them: the default run must not have created the (ignored) result file.
if [ -e "$W/c/scripts/gates/wiring_sweep_result.tsv" ]; then echo "FAIL T1b: default run created scripts/gates/wiring_sweep_result.tsv"; fail=1; else echo "PASS T1b: default run creates no wiring_sweep_result.tsv (also not an ignored one)"; fi
git -C "$W/c" checkout -q -- . 2>/dev/null
env -i PATH=/usr/bin:/bin HOME="$W/h" nice -n 15 "$G" --result "$W/explicit.tsv" >"$W/out2" 2>&1
if [ -s "$W/explicit.tsv" ] && grep -q '^sweep-verdict' "$W/explicit.tsv"; then echo "PASS T2: explicit --result still written"; else echo "FAIL T2: explicit --result not written"; fail=1; fi
[ -z "$(git -C "$W/c" status --porcelain)" ] || { echo "FAIL T3: explicit run touched tracked files"; fail=1; }
# T4 control: the clean check must really detect a stray untracked file and a
# dirty tracked file (otherwise T1/T3 could never fail on those shapes).
git -C "$W/c" checkout -q -- . 2>/dev/null
: > "$W/c/stray_untracked_file"
[ -n "$(git -C "$W/c" status --porcelain)" ] && echo "PASS T4a: untracked stray file is detected" || { echo "FAIL T4a: stray untracked file not detected"; fail=1; }
rm -f "$W/c/stray_untracked_file"
echo "# dirty" >> "$W/c/README.md"
[ -n "$(git -C "$W/c" status --porcelain)" ] && echo "PASS T4b: dirty tracked file is detected" || { echo "FAIL T4b: dirty tracked file not detected"; fail=1; }
git -C "$W/c" checkout -q -- . 2>/dev/null
# T5: a default run starting from a DIRTY worktree must not add to it (tracked
# worktree stays exactly as left; no new untracked files).
echo "# dirty" >> "$W/c/README.md"
before=$(git -C "$W/c" status --porcelain)
env -i PATH=/usr/bin:/bin HOME="$W/h" nice -n 15 "$G" >"$W/out3" 2>&1
after=$(git -C "$W/c" status --porcelain)
[ "$before" = "$after" ] && echo "PASS T5: default run on a dirty worktree changes nothing further" || { echo "FAIL T5: default run altered a dirty worktree: before=[$before] after=[$after]"; fail=1; }
git -C "$W/c" checkout -q -- . 2>/dev/null
exit $fail
