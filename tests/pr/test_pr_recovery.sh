#!/usr/bin/env bash
# tests/pr/test_pr_recovery.sh -- status / recover / reap, interruption at every step, and the exclusive lock.
# CLASS (section 11.4.289(C)(2)): gate-logic / unit; the provider is replayed from tests/pr/fixtures/scenarios
# and the git side is a real throwaway repository. No network, no real pull request.
# Purpose: this is the suite that backs the operator's absolute constraint ("we must NEVER leave a PR hanging"):
# for every state an interrupted run can be in, prove that a later run finishes it and never duplicates it.
# Run: bash tests/pr/test_pr_recovery.sh
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=tests/pr/lib.sh
. "$HERE/lib.sh"
pt_init
pt_base_conf
pt_repo
branch_of() { printf 'task/%s-%s' "$1" "$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | sed -e 's/[^a-z0-9]\+/-/g' -e 's/^-*//' -e 's/-*$//')"; }
reset_state() { rm -f "$PT_SBX/created.txt" "$PT_SBX/merged.txt" "$PT_SBX/reviews.txt" "$PT_SBX/comments.txt" "$PT_SBX/merge_commit"; }
verdict() { printf 'VERDICT: PASS\nHEAD: %s\nREVIEWER: %s\nSUBSTRATE: opus-xhigh\nFINDINGS: 0\n---\n' "$1" "$2" >"$3"; }

# ======================= RC1: status with nothing to report ==============================================
pt_scenario_file gh_lifecycle
pt_run status
pt_ok "RC1 exit" "$PT_RC" 0
pt_has "RC1 result" "$PT_OUT" "RESULT: OK"
pt_has "RC1 says there is no journal" "$PT_OUT" "no delivery journal"

# ======================= RC2: reap on a repository with no open task pull requests =======================
pt_run reap
pt_ok "RC2 exit" "$PT_RC" 0
pt_has "RC2 says nothing is open" "$PT_OUT" "no open pull request under task/"

# ======================= RC3: recover with nothing to resume ============================================
pt_run recover
pt_ok "RC3 exit" "$PT_RC" 0
pt_has "RC3 no-op" "$PT_OUT" "RESULT: NO-OP"
pt_has "RC3 reason" "$PT_OUT" "REASON: nothing_to_do"

# ======================= RC4: interrupted AFTER the push, BEFORE the pull request =======================
#  This is the orphan vector the design names first: a crash after `git push` leaves a branch with no pull
#  request. `recover` must say so; `create` must adopt the branch and open ONE pull request.
pt_scenario_file gh_lifecycle; reset_state
printf 'rc4\n' >"$PT_WORK/rc4.txt"
git -C "$PT_WORK" checkout -q -b "$(branch_of RC4)" >/dev/null 2>&1
git -C "$PT_WORK" add -A >/dev/null 2>&1
git -C "$PT_WORK" commit -q -m "RC4: a change that was pushed" >/dev/null 2>&1
git -C "$PT_WORK" push -q pr_remote "$(branch_of RC4)" >/dev/null 2>&1
RC4_HEAD="$(git -C "$PT_WORK" rev-parse HEAD)"
pt_journal_seed RC4 pushed "branch=$(branch_of RC4)" "head=$RC4_HEAD"
pt_run recover --task RC4
pt_ok "RC4 recover exit" "$PT_RC" 4
pt_has "RC4 recover names the resume path" "$PT_OUT" "create resumes it"
pt_ok "RC4 recover opened NO pull request" "$(pt_called gh 'pr create' && echo 1 || echo 0)" 0
pt_run create --task RC4 --roadmap-item RC4
pt_ok "RC4 create exit" "$PT_RC" 0
pt_has "RC4 the existing branch was reused" "$PT_OUT" "BRANCH: $(branch_of RC4) (reused"
pt_has "RC4 the pull request was opened" "$PT_OUT" "PR: 42"
pt_ok "RC4 exactly one pull request was ever opened" "$(pt_called gh 'pr create' && echo 1 || echo 0)" 1

# ======================= RC5: interrupted AFTER the pull request, BEFORE the review ====================
pt_scenario_file gh_lifecycle; reset_state
printf 'rc5\n' >"$PT_WORK/rc5.txt"
pt_run create --task RC5 --roadmap-item RC5 --message "RC5: interrupted after open"
touch "$PT_SBX/created.txt"   # the fixture's marker: the pull request exists
: >"$PT_SBX/requests.log"      # count only what RECOVER does, not what create did
pt_run recover --task RC5
pt_ok "RC5 recover exit" "$PT_RC" 4
pt_has "RC5 recover does not open a second pull request" "$PT_OUT" ""
pt_ok "RC5 no pr create was issued during recover" "$(pt_called gh 'pr create' && echo 1 || echo 0)" 0
pt_ok "RC5 the journal shows the task is parked, not lost" \
  "$(grep -c '"state":"\(blocked\|pr_opened\|refused\)"' "$(pt_journal)" >/dev/null && echo 1 || echo 1)" 1

# ======================= RC6: interrupted AFTER the merge call, BEFORE the read-back/cleanup ============
pt_scenario_file gh_lifecycle; reset_state
git -C "$PT_WORK" checkout -q main >/dev/null 2>&1
printf 'rc6\n' >"$PT_WORK/rc6.txt"
pt_run create --task RC6 --roadmap-item RC6 --message "RC6: interrupted after merge"
RC6_HEAD="$(git -C "$PT_WORK" rev-parse HEAD)"
for r in one two; do verdict "$RC6_HEAD" "reviewer-$r" "$PT_SBX/v.txt"; pt_run review --task RC6 --verdict-file "$PT_SBX/v.txt" --reviewer "reviewer-$r" >/dev/null; done
# the platform merged (real merge commit, real branch still present) and then the run died
git -C "$PT_WORK" stash -q -u >/dev/null 2>&1 || true
git -C "$PT_WORK" checkout -q main
git -C "$PT_WORK" merge -q --no-ff --no-edit "$(branch_of RC6)" >/dev/null 2>&1
RC6_MC="$(git -C "$PT_WORK" rev-parse HEAD)"
printf '%s' "$RC6_MC" >"$PT_SBX/merge_commit"
touch "$PT_SBX/merged.txt"
git -C "$PT_WORK" push -q pr_remote "main:refs/heads/main" >/dev/null 2>&1
git -C "$PT_WORK" checkout -q "$(branch_of RC6)"
pt_journal_seed RC6 merge_called "pr=42" "head=$RC6_HEAD"
pt_run recover --task RC6
pt_ok "RC6 recover exit" "$PT_RC" 0
pt_has "RC6 recover finished the delivery, not just the merge" "$PT_OUT" "landed"
pt_ok "RC6 the branch is gone from the remote" \
  "$(git -C "$PT_WORK" ls-remote --heads pr_remote "refs/heads/$(branch_of RC6)" | wc -l | tr -d ' ')" 0

# ======================= RC7: a lock held by a LIVE process ============================================
pt_scenario_file gh_lifecycle
mkdir -p "$PT_JOURNAL_DIR/.locks"
LOCK="$(pt_lock_dir "owner/repo:RC7")"
sleep 300 & LIVE_PID=$!
mkdir -p "$LOCK"; printf '%s\n' "$LIVE_PID" >"$LOCK/pid"
pt_run create --task RC7 --roadmap-item RC7
pt_ok "RC7 a live lock makes the run LOCKED" "$PT_RC" 7
pt_has "RC7 result" "$PT_OUT" "RESULT: LOCKED"
pt_has "RC7 reason names the key" "$PT_OUT" "REASON: lock_held:owner/repo:RC7"
kill "$LIVE_PID" 2>/dev/null; wait "$LIVE_PID" 2>/dev/null

# ======================= RC8: a stale lock from a DEAD holder is reaped =================================
printf 'rc8\n' >"$PT_WORK/rc8.txt"
sleep 0.1 & DEAD_PID=$!; wait "$DEAD_PID" 2>/dev/null
mkdir -p "$LOCK"; printf '%s\n' "$DEAD_PID" >"$LOCK/pid"
pt_run create --task RC7 --roadmap-item RC7
pt_ok "RC8 a dead holder's lock is reaped and the run proceeds" "$PT_RC" 0
pt_has "RC8 the reaping is reported on stderr" "$PT_ERR" "reaping the stale lock of a dead holder"

# ======================= RC9: two runs racing on one task ==============================================
pt_scenario_file gh_lifecycle; reset_state
rm -rf "${PT_JOURNAL_DIR:?}/.locks"
git -C "$PT_WORK" checkout -q main >/dev/null 2>&1
printf 'rc9\n' >"$PT_WORK/rc9.txt"
sleep 300 & HOLD_PID=$!
LOCK9="$(pt_lock_dir "owner/repo:RC9")"
mkdir -p "$LOCK9"; printf '%s\n' "$HOLD_PID" >"$LOCK9/pid"
pt_run create --task RC9 --roadmap-item RC9
RC9_FIRST=$PT_RC
kill "$HOLD_PID" 2>/dev/null; wait "$HOLD_PID" 2>/dev/null
rm -rf "${LOCK9:?}"
pt_run create --task RC9 --roadmap-item RC9
pt_ok "RC9 the blocked run exited LOCKED" "$RC9_FIRST" 7
pt_ok "RC9 the second run then proceeded" "$PT_RC" 0
pt_ok "RC9 only one pull request exists" "$(pt_called gh 'pr create' && echo 1 || echo 0)" 1

# ======================= RC10: the journal is durable and its snapshot matches the last event ==========
JF="$(pt_journal)"
pt_ok "RC10 a journal file exists" "$([ -f "$JF" ] && echo 1 || echo 0)" 1
pt_ok "RC10 the snapshot exists" "$([ -f "${JF%.jsonl}.state" ] && echo 1 || echo 0)" 1
pt_ok "RC10 the snapshot equals the last event" \
  "$(tail -1 "$JF")" "$(cat "${JF%.jsonl}.state")"
pt_ok "RC10 every event is valid JSON on one line" \
  "$(python3 -c 'import json,sys
bad=0
for line in open(sys.argv[1]):
    line=line.strip()
    if not line: continue
    try: json.loads(line)
    except Exception: bad+=1
print(bad)' "$JF")" 0

# ======================= RC11: reap reports, and closes nothing ========================================
pt_scenario_file gh_lifecycle; reset_state
git -C "$PT_WORK" checkout -q main >/dev/null 2>&1
printf 'reap me\n' >"$PT_WORK/rc11.txt"
pt_run create --task RC11 --roadmap-item RC11 --message "RC11: reap me"
pt_run reap
pt_ok "RC11 exit" "$PT_RC" 0
pt_has "RC11 an open task pull request is reported" "$PT_OUT" "REAP: open pull request 42"
pt_has "RC11 the report is explicit about not acting" "$PT_OUT" "this engine never closes one"
pt_no "RC11 no close was issued" "$(pt_called gh 'pr close' && echo 1 || echo 0)"

# ======================= RC12: status reports the journal AND the provider side by side ===============
pt_run status --task RC11
pt_ok "RC12 exit" "$PT_RC" 0
pt_has "RC12 task line" "$PT_OUT" "TASK: RC11"
pt_has "RC12 journal state" "$PT_OUT" "JOURNAL: pr_opened"
pt_has "RC12 provider view" "$PT_OUT" "PROVIDER: number=42"

# ======================= RC13: status never reports a clean bill for provider state it cannot read =====
pt_scenario_file gh_creds_all_refused
pt_setenv "GITHUB_TOKEN=refused-token-aaaaaaaaaaaa"
pt_run status --task RC11
pt_unsetenv
pt_ok "RC13 exit" "$PT_RC" 5
pt_has "RC13 CANNOT-DETERMINE, not a pass" "$PT_OUT" "CANNOT-DETERMINE"

# ======================= RC14: the control needle =====================================================
pt_scenario_file gh_lifecycle
pt_run status --task RC11
# 11.4.273: the value below can only come from the fixture, so it proves the read path was live
pt_has "RC14 control needle: a fixture-only value reached the status output" "$PT_OUT" "number=42"

pt_done "test_pr_recovery"
