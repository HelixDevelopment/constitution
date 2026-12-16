#!/usr/bin/env bash
# test_issue_sync_hook_git_env.sh - the issue-sync git hooks follow their caller's repository (CON-653 round 2, F1).
#
# Purpose: a git hook is "subject-follows-caller": git exports GIT_DIR (and GIT_WORK_TREE for --git-dir/--work-tree
#   invocations) to the hook, and the hook MUST resolve its repository from them. A file-level scrub made the hook
#   fail `git rev-parse --show-toplevel` and take its `exit 0` path, i.e. allow the commit silently (fail-open).
#   This test runs the REAL hook through a REAL `git --git-dir=X --work-tree=Y commit` issued from another directory
#   and asserts the hook's own check ran (its SKIPPED notice on stderr). Control needle: the same hook run with no
#   repository at all must stay silent, so the notice can only come from a resolved repository.
# Usage: tests/test_issue_sync_hook_git_env.sh   (no arguments; no network; writes only under a mktemp sandbox)
# Exit: 0 all checks pass, 1 a check failed, 2 setup could not run. Dependencies: bash, git, coreutils.
# Classification: universal (§11.4.17).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/.." && pwd)"
HOOK="${HOOK_UNDER_TEST:-$REPO/scripts/hooks/issue_sync_pre_commit.sh}"
SB="$(mktemp -d "${TMPDIR:-/tmp}/isgh.XXXXXX")" || exit 2
SB="${SB:?mktemp returned nothing}"
case "$SB" in "${TMPDIR:-/tmp}"/isgh.*) ;; *) echo "refusing odd sandbox $SB"; exit 2 ;; esac
trap 'rm -rf -- "${SB:?}"' EXIT
pass=0; fail=0
ok() { pass=$((pass+1)); echo "PASS $1"; }
no() { fail=$((fail+1)); echo "FAIL $1"; }
[ -f "$HOOK" ] || { echo "hook not found: $HOOK"; exit 2; }

Y="$SB/work"; X="$SB/gitdir"; E="$SB/elsewhere"
mkdir -p "$Y/scripts/issue_sync" "$Y/docs" "$E" || exit 2
: > "$Y/.workable-items-sync.yaml"; : > "$Y/docs/workable_items.db"
# the repository is a BARE git dir and the work tree has NO `.git` entry (R2-B): the only way a hook can find the repository is
# through the GIT_DIR/GIT_WORK_TREE git exports to it. (A `git init --separate-git-dir` work tree keeps a `.git` gitfile that lets
# even a defective, scrubbed hook find the repository from git's hook cwd, so it cannot discriminate.)
git init -q --bare "$X" || exit 2
[ ! -e "$Y/.git" ] || { echo "setup: unexpected .git entry in the work tree"; exit 2; }
GW=(git --git-dir="$X" --work-tree="$Y" -c core.bare=false -c user.email=t@example.invalid -c user.name=t)
printf '#!/bin/sh\nexec bash "%s"\n' "$HOOK" > "$X/hooks/pre-commit"; chmod +x "$X/hooks/pre-commit"
echo hi > "$Y/f.txt"
( cd "$E" && "${GW[@]}" add f.txt ) || exit 2

# 1. the hook, run by git from a directory that is NOT inside the work tree, must resolve the repository
err="$(cd "$E" && env -u ISSUE_SYNC_OWNER_REPO -u ISSUE_SYNC_HOME "${GW[@]}" commit -q -m probe 2>&1 >/dev/null)"
echo "$err" | grep -q 'pre-commit check SKIPPED: ISSUE_SYNC_OWNER_REPO undeclared' \
  && ok "hook resolves the caller's repository through GIT_DIR/GIT_WORK_TREE (work tree without a .git entry; its own check ran)" \
  || no "hook did not run its check under --git-dir/--work-tree (stderr: $err)"

# 1b. the same through the environment git exports to a hook, from a directory outside the work tree
err1b="$(cd "$E" && env -u ISSUE_SYNC_OWNER_REPO -u ISSUE_SYNC_HOME GIT_DIR="$X" GIT_WORK_TREE="$Y" bash "$HOOK" 2>&1 >/dev/null)"
echo "$err1b" | grep -q 'pre-commit check SKIPPED: ISSUE_SYNC_OWNER_REPO undeclared' \
  && ok "hook run with exported GIT_DIR/GIT_WORK_TREE from outside the work tree resolves the repository" \
  || no "hook ignored exported GIT_DIR/GIT_WORK_TREE (stderr: $err1b)"

# 2. control needle: with no repository the hook is silent, so the notice above cannot be incidental
err2="$(cd "$E" && env -u GIT_DIR -u GIT_WORK_TREE bash "$HOOK" 2>&1)"; rc=$?
[ "$rc" = 0 ] && [ -z "$err2" ] && ok "control: no repository -> silent exit 0" || no "control (rc=$rc: $err2)"

# 3. the post-merge hook resolves the same way: its log lands in the caller's git dir
HOOK2="${HOOK2_UNDER_TEST:-$REPO/scripts/hooks/issue_sync_post_merge.sh}"
printf 'enabled: true\nmode: apply\napply_decision: docs/decision.md\n' > "$Y/.workable-items-sync.yaml"
[ -x "$REPO/scripts/issue_sync.sh" ] || { echo "setup: $REPO/scripts/issue_sync.sh not executable"; exit 2; }
# ISSUE_SYNC_HOME points at the real engine so the hook's validator step succeeds and the hook reaches its
# "targets undeclared" branch (the line asserted below); targets stay undeclared, so the engine itself never runs.
( cd "$E" && env -u ISSUE_SYNC_TARGETS -u ISSUE_SYNC_OWNER_REPO ISSUE_SYNC_HOME="$REPO/scripts" \
    GIT_DIR="$X" GIT_WORK_TREE="$Y" bash "$HOOK2" ) >/dev/null 2>&1
{ [ -f "$X/issue-sync.log" ] && grep -q 'skipped: ISSUE_SYNC_TARGETS / ISSUE_SYNC_OWNER_REPO undeclared' "$X/issue-sync.log"; } \
  && ok "post-merge hook resolves the caller's repository (log written in GIT_DIR)" \
  || no "post-merge hook did not follow GIT_DIR (no matching log line under $X)"

# 4. post-merge background APPLY in the same shape (bare git dir, work tree without .git): the real engine must find the
# repository and accept the tracked decision file. The DB is an empty file, so the engine stops right after the decision
# check with "workable-items DB unreadable" - it never reaches a tracker (no network).
mkdir -p "$Y/docs" && echo "recorded decision" > "$Y/docs/decision.md" || exit 2
wait_line() {  # wait_line <pattern>: the hook runs the engine detached; poll its log
  local i; for i in $(seq 1 150); do grep -q "$1" "$X/issue-sync.log" 2>/dev/null && return 0; sleep 0.2; done; return 1
}
apply_hook() {
  rm -f -- "${X:?}/issue-sync.log"
  ( cd "$E" && env -u ISSUE_SYNC_PRIVATE_CORPUS -u ISSUE_SYNC_DB_REPO ISSUE_SYNC_HOME="$REPO/scripts" \
      ISSUE_SYNC_TARGETS=github/Org/Repo ISSUE_SYNC_OWNER_REPO=github/Org/Repo \
      GIT_DIR="$X" GIT_WORK_TREE="$Y" bash "$HOOK2" ) >/dev/null 2>&1
}
apply_hook
wait_line 'apply refused: apply_decision docs/decision.md (file is not tracked by git)' \
  && ok "post-merge apply: an UNTRACKED decision file is refused (fail closed)" \
  || no "untracked decision not refused as untracked (log: $(cat "$X/issue-sync.log" 2>/dev/null))"
( cd "$E" && "${GW[@]}" add docs/decision.md ) || exit 2
apply_hook
wait_line 'cannot determine: workable-items DB unreadable' \
  && ok "post-merge apply: the engine finds the repository and accepts the tracked decision (no .git in the work tree)" \
  || no "post-merge apply did not pass the decision check (log: $(cat "$X/issue-sync.log" 2>/dev/null))"

# 5. the explicit repository does not widen the check: a config outside the named work tree is refused
mkdir -p "$E/out/docs" && cp "$Y/.workable-items-sync.yaml" "$E/out/" && echo d > "$E/out/docs/decision.md" || exit 2
out5="$(cd "$E/out" && "$REPO/scripts/issue_sync.sh" apply --apply --config "$E/out/.workable-items-sync.yaml" --db "$Y/docs/workable_items.db" \
    --repo-root "$Y" --git-dir "$X" --owner-repo github/Org/Repo --target github/Org/Repo 2>&1)"
echo "$out5" | grep -q 'apply refused: .*config is not inside the named repository' \
  && ok "a config outside the named repository is refused" || no "config outside --repo-root (got: $out5)"

# 6. --repo-root and --git-dir only come together
out6="$("$REPO/scripts/issue_sync.sh" apply --apply --config "$Y/.workable-items-sync.yaml" --db "$Y/docs/workable_items.db" \
    --repo-root "$Y" --owner-repo github/Org/Repo --target github/Org/Repo 2>&1)"; rc6=$?
[ "$rc6" = 2 ] && echo "$out6" | grep -q 'repo-root and --git-dir must be given together' \
  && ok "--repo-root without --git-dir is refused (exit 2)" || no "--repo-root alone (rc=$rc6: $out6)"

echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
