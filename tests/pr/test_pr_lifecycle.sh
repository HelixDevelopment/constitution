#!/usr/bin/env bash
# tests/pr/test_pr_lifecycle.sh -- the S1..S12 state machine: create -> review -> merge.
# CLASS (section 11.4.289(C)(2)): gate-logic / unit; the provider is replayed from
# tests/pr/fixtures/scenarios/*.json and the git side is a real throwaway repository over a local bare remote,
# so nothing leaves the sandbox.
# Purpose: prove every step READS ITS EFFECT BACK, that an existing pull request is adopted rather than
# duplicated, and that each merge condition refuses on its own without ever leaving an orphaned pull request.
# Run: bash tests/pr/test_pr_lifecycle.sh
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=tests/pr/lib.sh
. "$HERE/lib.sh"
pt_init
pt_base_conf
pt_repo

# helper: the sandbox repository's current head
head_of() { git -C "$PT_WORK" rev-parse HEAD; }
# helper: a task branch name as the engine computes it
branch_of() { printf 'task/%s-%s' "$1" "$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | sed -e 's/[^a-z0-9]\+/-/g' -e 's/^-*//' -e 's/-*$//')"; }
# helper: remove the fixture's per-run markers so a scenario starts from "nothing has happened yet"
reset_scenario_state() { rm -f "$PT_SBX/created.txt" "$PT_SBX/merged.txt" "$PT_SBX/reviews.txt" "$PT_SBX/comments.txt" "$PT_SBX/merge_commit"; }
# helper: write a reviewer verdict file
verdict_file() { # verdict_file PATH VERDICT HEAD REVIEWER [FINDINGS]
  local p="$1" v="$2" h="$3" r="$4" f="${5:-0}"
  {
    printf 'VERDICT: %s\n' "$v"
    printf 'HEAD: %s\n' "$h"
    printf 'REVIEWER: %s\n' "$r"
    printf 'SUBSTRATE: opus-xhigh\n'
    printf 'FINDINGS: %s\n' "$f"
    printf -- '---\n'
    [ "$f" = "0" ] || printf 'src/a.sh:12: minor: an example finding\n'
  } >"$p"
}
# helper: create a REAL merge commit in the sandbox and remember its sha (the platform's work, modelled honestly)
make_merge_commit() { # make_merge_commit BRANCH
  local branch="$1" mc
  git -C "$PT_WORK" stash -q -u >/dev/null 2>&1 || true
  git -C "$PT_WORK" checkout -q main
  git -C "$PT_WORK" merge -q --no-ff --no-edit "$branch" >/dev/null 2>&1 || { git -C "$PT_WORK" checkout -q "$branch"; return 1; }
  mc="$(git -C "$PT_WORK" rev-parse HEAD)"
  git -C "$PT_WORK" checkout -q "$branch"
  printf '%s' "$mc" >"$PT_SBX/merge_commit"
  printf '%s' "$mc"
}

# ======================= LC1: create ======================================================================
pt_scenario_file gh_lifecycle
reset_scenario_state
printf 'a change\n' >"$PT_WORK/feature.txt"
pt_run create --task LC1 --roadmap-item LC1 --message "LC1: add the feature file"
pt_ok "LC1 exit" "$PT_RC" 0
pt_has "LC1 result" "$PT_OUT" "RESULT: OK"
pt_has "LC1 branch created" "$PT_OUT" "BRANCH: $(branch_of LC1) (created)"
pt_has "LC1 commit recorded the trailer" "$PT_OUT" "Roadmap-Item: LC1"
pt_has "LC1 push read back" "$PT_OUT" "PUSH: $(branch_of LC1) -> pr_remote"
pt_has "LC1 pr created and read back" "$PT_OUT" "PR: 42 (created and read back)"
pt_has "LC1 state" "$PT_OUT" "STATE: pr_opened"
pt_ok "LC1 exactly one pr create" "$(pt_called gh 'pr create' && echo 1 || echo 0)" 1
pt_ok "LC1 the branch really exists on the remote" \
  "$(git -C "$PT_WORK" ls-remote --heads pr_remote "refs/heads/$(branch_of LC1)" | wc -l | tr -d ' ')" 1
pt_ok "LC1 the commit carries the trailer" \
  "$(git -C "$PT_WORK" log -1 --format=%B | grep -c '^Roadmap-Item: LC1$')" 1
LC1_HEAD="$(head_of)"
pt_ok "LC1 the journal recorded the head" "$(tail -1 "$(pt_journal)" | grep -c "\"head\":\"$LC1_HEAD\"")" 1

# ======================= LC2: create is idempotent (adopts, never duplicates) =============================
pt_run create --task LC1 --roadmap-item LC1 --message "LC1 again"
pt_ok "LC2 second create does not fail on an unchanged tree" "$PT_RC" 0
pt_has "LC2 the existing pull request was adopted" "$PT_OUT" "adopted, already open"
pt_ok "LC2 still exactly one pr create overall" "$(pt_called gh 'pr create' && echo 1 || echo 0)" 1

# ======================= LC3: create refuses without a Roadmap-Item, before staging =======================
pt_base_conf; pt_scenario_file gh_lifecycle; reset_scenario_state
printf 'another change\n' >"$PT_WORK/other.txt"
pt_run create --task LC3 --message "no trailer"
pt_ok "LC3 exit" "$PT_RC" 3
pt_has "LC3 reason" "$PT_OUT" "REASON: roadmap_item_absent"
pt_ok "LC3 nothing was staged or committed" "$(git -C "$PT_WORK" log -1 --format=%s | grep -c 'no trailer' || true)" 0
pt_no "LC3 no push happened" "$(git -C "$PT_WORK" ls-remote --heads pr_remote "refs/heads/$(branch_of LC3)" | wc -l | tr -d ' ')"

# ======================= LC4: an annotated Roadmap-Item is refused ========================================
pt_run create --task LC4 --roadmap-item "LC4: please fix"
pt_ok "LC4 exit" "$PT_RC" 3
pt_has "LC4 reason" "$PT_OUT" "REASON: roadmap_item_annotated:LC4: please fix"

# ======================= LC5: two ids without a reason ===================================================
pt_run create --task LC5 --roadmap-item LC5 --roadmap-item LC6
pt_ok "LC5 exit" "$PT_RC" 3
pt_has "LC5 reason" "$PT_OUT" "REASON: multi_task_reason_absent"

# ======================= LC6: nothing to deliver =========================================================
git -C "$PT_WORK" checkout -q main >/dev/null 2>&1
git -C "$PT_WORK" clean -qfd >/dev/null 2>&1
pt_run create --task LC6 --roadmap-item LC6
pt_ok "LC6 exit" "$PT_RC" 3
pt_has "LC6 reason" "$PT_OUT" "REASON: no_changes_to_deliver"

# ======================= LC7: review posts and READS BACK ================================================
pt_base_conf; pt_scenario_file gh_lifecycle; reset_scenario_state
git -C "$PT_WORK" checkout -q main >/dev/null 2>&1
printf 'review me\n' >"$PT_WORK/rev.txt"
pt_run create --task LC7 --roadmap-item LC7 --message "LC7: review"
LC7_HEAD="$(head_of)"
verdict_file "$PT_SBX/v1.txt" PASS "$LC7_HEAD" reviewer-one
pt_run review --task LC7 --verdict-file "$PT_SBX/v1.txt" --reviewer reviewer-one
pt_ok "LC7 exit" "$PT_RC" 4
pt_has "LC7 the review landed and was read back" "$PT_OUT" "REVIEW: reviewer-one PASS on"
pt_has "LC7 quorum is short and says so" "$PT_OUT" "RESULT: BLOCKED"
pt_has "LC7 quorum reason" "$PT_OUT" "REASON: review_quorum_unmet:1/2"
pt_has "LC7 counts independent reviewers" "$PT_OUT" "(minimum 2: reviewer-one)"

# ======================= LC8: a second reviewer completes the quorum and the GO is posted ================
verdict_file "$PT_SBX/v2.txt" PASS "$LC7_HEAD" reviewer-two
pt_run review --task LC7 --verdict-file "$PT_SBX/v2.txt" --reviewer reviewer-two
pt_ok "LC8 exit" "$PT_RC" 0
pt_has "LC8 quorum met" "$PT_OUT" "(minimum 2: reviewer-one,reviewer-two)"
pt_has "LC8 GO posted and read back" "$PT_OUT" "GO: aggregate record posted and read back"
pt_ok "LC8 the GO comment really reached the provider" "$(grep -c "PR-GO|v=1|head=$LC7_HEAD" "$PT_SBX/comments.txt")" 1

# ======================= LC9: a review for a DIFFERENT head is refused ===================================
printf 'moved on\n' >>"$PT_WORK/rev.txt"
git -C "$PT_WORK" commit -q -am "LC7: move the head" >/dev/null 2>&1
verdict_file "$PT_SBX/v3.txt" PASS "$LC7_HEAD" reviewer-one
pt_run review --task LC7 --verdict-file "$PT_SBX/v3.txt" --reviewer reviewer-one
pt_ok "LC9 exit" "$PT_RC" 3
pt_has "LC9 reason" "$PT_OUT" "REASON: review_head_mismatch"

# ======================= LC10: a FAIL verdict blocks =====================================================
LC7_HEAD="$(head_of)"
verdict_file "$PT_SBX/v4.txt" FAIL "$LC7_HEAD" reviewer-one 1
pt_run review --task LC7 --verdict-file "$PT_SBX/v4.txt" --reviewer reviewer-one
pt_ok "LC10 exit" "$PT_RC" 4
pt_has "LC10 reason" "$PT_OUT" "REASON: review_failed:reviewer-one"

# ======================= LC11: merge refuses without a GO record for THIS head ===========================
#  a fresh task whose review has not run yet
pt_base_conf; pt_scenario_file gh_lifecycle; reset_scenario_state
git -C "$PT_WORK" checkout -q main >/dev/null 2>&1
printf 'merge me\n' >"$PT_WORK/mrg.txt"
pt_run create --task LC11 --roadmap-item LC11 --message "LC11: merge me"
pt_run merge --task LC11
pt_ok "LC11 exit" "$PT_RC" 3
pt_has "LC11 reason" "$PT_OUT" "REASON: go_record_absent"
pt_no "LC11 no merge was issued" "$(pt_called gh 'pr merge' && echo 1 || echo 0)"

# ======================= LC12: merge refuses when the quorum is below the declared minimum ===============
verdict_file "$PT_SBX/m1.txt" PASS "$(head_of)" reviewer-one
pt_run review --task LC11 --verdict-file "$PT_SBX/m1.txt" --reviewer reviewer-one --no-post-go
pt_run merge --task LC11
pt_ok "LC12 exit" "$PT_RC" 3
pt_has "LC12 reason" "$PT_OUT" "REASON: go_record_absent"

# ======================= LC13: the happy merge: every condition, then the landing form ====================
verdict_file "$PT_SBX/m2.txt" PASS "$(head_of)" reviewer-two
pt_run review --task LC11 --verdict-file "$PT_SBX/m2.txt" --reviewer reviewer-two
pt_ok "LC13 review exit" "$PT_RC" 0
MC="$(make_merge_commit "$(branch_of LC11)")" || true
pt_ok "LC13 the test built a real merge commit" "$(printf '%s' "$MC" | grep -cE '^[0-9a-f]{40}$')" 1
pt_ok "LC13 its second parent is the reviewed head" "$(git -C "$PT_WORK" rev-parse "$MC^2")" "$(head_of)"
sed -i.bak 's/^parity_before_retire=on$/parity_before_retire=off/' "$PT_CFG" 2>/dev/null || true
printf 'parity_before_retire=off\n' >>"$PT_CFG"
sed -i.bak '/^parity_before_retire=on$/d' "$PT_CFG"
pt_run merge --task LC11
pt_ok "LC13 exit" "$PT_RC" 0
pt_has "LC13 merged read back" "$PT_OUT" "MERGED: 42 state=MERGED"
pt_has "LC13 landing form verified" "$PT_OUT" "LANDING: merge-commit"
pt_has "LC13 branch deleted after the merge" "$PT_OUT" "CLEANUP: $(branch_of LC11) deleted"
pt_has "LC13 final state" "$PT_OUT" "STATE: done"
pt_ok "LC13 the merge used --match-head-commit" "$(pt_called gh '--match-head-commit' && echo 1 || echo 0)" 1
pt_ok "LC13 the branch is really gone from the remote" \
  "$(git -C "$PT_WORK" ls-remote --heads pr_remote "refs/heads/$(branch_of LC11)" | wc -l | tr -d ' ')" 0

# ======================= LC14: --dry-run stops before the merge ===========================================
pt_base_conf; pt_scenario_file gh_lifecycle; reset_scenario_state
git -C "$PT_WORK" checkout -q main >/dev/null 2>&1
printf 'dry\n' >"$PT_WORK/dry.txt"
pt_run create --task LC14 --roadmap-item LC14 --message "LC14: dry run"
for r in one two; do verdict_file "$PT_SBX/d-$r.txt" PASS "$(head_of)" "reviewer-$r"; pt_run review --task LC14 --verdict-file "$PT_SBX/d-$r.txt" --reviewer "reviewer-$r" >/dev/null; done
pt_run merge --task LC14 --dry-run
pt_ok "LC14 exit" "$PT_RC" 0
pt_has "LC14 dry run said so" "$PT_OUT" "DRY-RUN: every merge condition holds"
pt_no "LC14 no merge call was made" "$(pt_called gh 'pr merge' && echo 1 || echo 0)"

# ======================= LC15: a merged pull request whose second parent is NOT the head =================
pt_base_conf; pt_scenario_file gh_lifecycle; reset_scenario_state
git -C "$PT_WORK" checkout -q main >/dev/null 2>&1
printf 'squashed\n' >"$PT_WORK/sq.txt"
pt_run create --task LC15 --roadmap-item LC15 --message "LC15: squash"
for r in one two; do verdict_file "$PT_SBX/s-$r.txt" PASS "$(head_of)" "reviewer-$r"; pt_run review --task LC15 --verdict-file "$PT_SBX/s-$r.txt" --reviewer "reviewer-$r" >/dev/null; done
# a merge commit whose second parent is some OTHER commit: the "landed as squash" shape
OTHER="$(git -C "$PT_WORK" rev-parse 'HEAD~1')"
git -C "$PT_WORK" checkout -q main
git -C "$PT_WORK" merge -q --no-ff --no-edit "$OTHER" >/dev/null 2>&1 || true
WRONG_MC="$(git -C "$PT_WORK" rev-parse HEAD)"
git -C "$PT_WORK" checkout -q "$(branch_of LC15)"
printf '%s' "$WRONG_MC" >"$PT_SBX/merge_commit"
rm -f "$PT_SBX/merged.txt"
pt_run merge --task LC15
pt_ok "LC15 exit" "$PT_RC" 1
pt_has "LC15 reason" "$PT_OUT" "REASON: landing_form_unexpected"
pt_has "LC15 the branch is KEPT" "$PT_OUT" "BRANCH: kept"
pt_ok "LC15 the branch really still exists" \
  "$(git -C "$PT_WORK" ls-remote --heads pr_remote "refs/heads/$(branch_of LC15)" | wc -l | tr -d ' ')" 1

# ======================= LC16: the merge is rejected by the provider =====================================
pt_base_conf; pt_scenario_file gh_lifecycle; reset_scenario_state
git -C "$PT_WORK" checkout -q main >/dev/null 2>&1
printf 'rejected\n' >"$PT_WORK/rj.txt"
pt_run create --task LC16 --roadmap-item LC16 --message "LC16: rejected merge"
for r in one two; do verdict_file "$PT_SBX/r-$r.txt" PASS "$(head_of)" "reviewer-$r"; pt_run review --task LC16 --verdict-file "$PT_SBX/r-$r.txt" --reviewer "reviewer-$r" >/dev/null; done
# the provider now refuses the merge itself
python3 - "$PT_SBX/scenario.json" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
d["rules"] = [r for r in d["rules"] if not (r.get("match") == "pr merge")]
d["rules"].insert(0, {"match": "pr merge", "exit": 1, "stdout": "",
                      "stderr": "X Pull request #42 is not mergeable: the base branch policy prohibits the merge. (HTTP 405)"})
json.dump(d, open(p, "w"), indent=2)
PY
rm -f "$PT_SBX/scenario.json.counters"; : >"$PT_SBX/requests.log"
pt_run merge --task LC16
pt_ok "LC16 exit" "$PT_RC" 1
pt_has "LC16 reason carries the provider's own text" "$PT_OUT" "REASON: merge_rejected:"
pt_has "LC16 the provider text is quoted" "$PT_OUT" "base branch policy prohibits the merge"
pt_ok "LC16 no read-back claimed a merge" "$(printf '%s' "$PT_OUT" | grep -c 'MERGED:')" 0

# ======================= LC17: a draft pull request is refused ==========================================
pt_base_conf; pt_scenario_file gh_lifecycle; reset_scenario_state
git -C "$PT_WORK" checkout -q main >/dev/null 2>&1
printf 'draft\n' >"$PT_WORK/dr.txt"
pt_run create --task LC17 --roadmap-item LC17 --message "LC17: draft"
for r in one two; do verdict_file "$PT_SBX/x-$r.txt" PASS "$(head_of)" "reviewer-$r"; pt_run review --task LC17 --verdict-file "$PT_SBX/x-$r.txt" --reviewer "reviewer-$r" >/dev/null; done
sed -i.bak 's/draft=false/draft=true/g' "$PT_SBX/scenario.json"
rm -f "$PT_SBX/scenario.json.counters"
pt_run merge --task LC17
pt_ok "LC17 exit" "$PT_RC" 3
pt_has "LC17 reason" "$PT_OUT" "REASON: pr_is_draft:42"
pt_no "LC17 no merge was issued" "$(pt_called gh 'pr merge' && echo 1 || echo 0)"

# ======================= LC18: approve-event with a self identity is refused BY THE ENGINE ==============
pt_base_conf; pt_scenario_file gh_lifecycle; reset_scenario_state
sed -i.bak -e 's/^approval_mode=review-comment$/approval_mode=approve-event/' \
            -e 's/^pr_assignees=author-agent$/pr_assignees=author-agent\npr_approvers=approver-account/' "$PT_CFG"
git -C "$PT_WORK" checkout -q main >/dev/null 2>&1
printf 'self\n' >"$PT_WORK/self.txt"
pt_run create --task LC18 --roadmap-item LC18 --message "LC18: self approval"
# the engine's identity is author-agent (the assignee), so an APPROVE event is impossible by platform policy
verdict_file "$PT_SBX/sf.txt" PASS "$(head_of)" reviewer-one
pt_run review --task LC18 --verdict-file "$PT_SBX/sf.txt" --reviewer reviewer-one
pt_ok "LC18 exit" "$PT_RC" 3
pt_has "LC18 reason" "$PT_OUT" "REASON: self_approval_impossible:author-agent"
pt_no "LC18 no APPROVE event was attempted" "$(pt_called gh 'event=APPROVE' && echo 1 || echo 0)"

# ======================= LC19: approve-event with a DISTINCT identity posts the event ===================
pt_base_conf; pt_scenario_file gh_lifecycle; reset_scenario_state
sed -i.bak -e 's/^approval_mode=review-comment$/approval_mode=approve-event/' \
            -e 's/^pr_assignees=author-agent$/pr_assignees=someone-else\npr_approvers=author-agent/' "$PT_CFG"
git -C "$PT_WORK" checkout -q main >/dev/null 2>&1
printf 'distinct\n' >"$PT_WORK/dis.txt"
pt_run create --task LC19 --roadmap-item LC19 --message "LC19: distinct approver"
verdict_file "$PT_SBX/di.txt" PASS "$(head_of)" reviewer-one
pt_run review --task LC19 --verdict-file "$PT_SBX/di.txt" --reviewer reviewer-one
pt_ok "LC19 the approve event was attempted" "$(pt_called gh 'event=APPROVE' && echo 1 || echo 0)" 1

# ======================= LC20: author-only reviewers, policy report-and-merge ===========================
pt_base_conf; pt_scenario_file gh_lifecycle; reset_scenario_state
# the declared reviewer list contains ONLY the author: that is the case (11.4.297(D)(2)) the policy governs
sed -i.bak 's/^pr_reviewers=reviewer-one$/pr_reviewers=author-agent/' "$PT_CFG"
git -C "$PT_WORK" checkout -q main >/dev/null 2>&1
printf 'author only\n' >"$PT_WORK/ao.txt"
pt_run create --task LC20 --roadmap-item LC20 --message "LC20: author only"
LC20_HEAD="$(head_of)"
for r in one two; do verdict_file "$PT_SBX/ao-$r.txt" PASS "$LC20_HEAD" "reviewer-$r"; pt_run review --task LC20 --verdict-file "$PT_SBX/ao-$r.txt" --reviewer "reviewer-$r" >/dev/null; done
pt_run review --task LC20 --verdict-file "$PT_SBX/ao-one.txt" --reviewer reviewer-one
pt_ok "LC20 exit" "$PT_RC" 0
# the invariant is "exactly ONE note for THIS head", not "one note in the file": an earlier task's note must not
# be able to satisfy this assertion
pt_ok "LC20 exactly one no-reviewer note for this head" \
  "$(grep -c "head=$LC20_HEAD|no-reviewer-possible=1" "$PT_SBX/comments.txt")" 1
pt_has "LC20 the run reports the author-only case (first run) or that it was already reported (a repeat)" \
  "$PT_OUT" "no reviewer possible (author-only list)"

# ======================= LC21: author-only reviewers, policy report-and-stop blocks =====================
pt_base_conf; pt_scenario_file gh_lifecycle; reset_scenario_state
sed -i.bak -e 's/^author_only_reviewer_policy=report-and-merge$/author_only_reviewer_policy=report-and-stop/' \
            -e 's/^pr_reviewers=reviewer-one$/pr_reviewers=author-agent/' "$PT_CFG"
git -C "$PT_WORK" checkout -q main >/dev/null 2>&1
printf 'stop\n' >"$PT_WORK/st.txt"
pt_run create --task LC21 --roadmap-item LC21 --message "LC21: report and stop"
for r in one two; do verdict_file "$PT_SBX/sp-$r.txt" PASS "$(head_of)" "reviewer-$r"; pt_run review --task LC21 --verdict-file "$PT_SBX/sp-$r.txt" --reviewer "reviewer-$r" >/dev/null 2>&1; done
pt_run review --task LC21 --verdict-file "$PT_SBX/sp-one.txt" --reviewer reviewer-one
pt_ok "LC21 exit" "$PT_RC" 4
pt_has "LC21 reason" "$PT_OUT" "REASON: approval_identity_absent"

# ======================= LC22: the control needle =======================================================
# 11.4.273: a suite that read nothing must SAY so. This value can only come from the fixture's `api user`
# answer, so it proves the whole chain (engine -> shim -> scenario -> assertion) was live.
pt_base_conf; pt_scenario_file gh_lifecycle; reset_scenario_state
pt_run preflight
pt_has "LC22 control needle: a fixture-only value reached the output" "$PT_OUT" "identity=author-agent"

pt_done "test_pr_lifecycle"
