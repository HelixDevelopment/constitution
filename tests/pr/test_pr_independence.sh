#!/usr/bin/env bash
# tests/pr/test_pr_independence.sh -- the author != reviewer invariant (11.4.240 producer != verifier, 11.4.297(D)).
# CLASS (section 11.4.289(C)(2)): gate-logic / unit; the provider is replayed from
# tests/pr/fixtures/scenarios/*.json and the git side is a real throwaway repository over a local bare remote, so
# nothing leaves the sandbox and no credential is used.
#
# Purpose: prove the two halves of the invariant, each on its own evidence:
#   * the REVIEW step refuses to record a verdict from the pull request's own author (measured constraint: a
#     platform answers 422 "Review Can not approve your own pull request" for an author's approval, so a
#     self-review recorded as an independent verdict would be the self-certification the engine exists to stop);
#   * the MERGE step never counts a self-authored PASS toward the quorum, so even a self-review that somehow
#     reached the record cannot open the gate -- and a merge with ONLY self-reviews is refused as such;
#   * `review --dry-run` shows the exact payload without posting, and is refused exactly like the real run.
# Run: bash tests/pr/test_pr_independence.sh
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=tests/pr/lib.sh
. "$HERE/lib.sh"
pt_init
pt_base_conf
pt_repo

head_of() { git -C "$PT_WORK" rev-parse HEAD; }
branch_of() { printf 'task/%s-%s' "$1" "$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | sed -e 's/[^a-z0-9]\+/-/g' -e 's/^-*//' -e 's/-*$//')"; }
reset_scenario_state() { rm -f "$PT_SBX/created.txt" "$PT_SBX/merged.txt" "$PT_SBX/reviews.txt" "$PT_SBX/comments.txt" "$PT_SBX/merge_commit"; }
verdict_file() { # verdict_file PATH VERDICT HEAD REVIEWER
  local p="$1" v="$2" h="$3" r="$4"
  {
    printf 'VERDICT: %s\n' "$v"
    printf 'HEAD: %s\n' "$h"
    printf 'REVIEWER: %s\n' "$r"
    printf 'SUBSTRATE: opus-xhigh\n'
    printf 'FINDINGS: 0\n'
    printf -- '---\n'
  } >"$p"
}
# a deliberate self-review record written straight into the provider's lists: the review object the merge step
# scans (reviews.txt: `id= state= commit= user= verdict= marker=`) plus the aggregate GO comment. This is the
# shape the merge step must NEVER count, whether it arrived through a mislabelled run or through a forged record.
plant_self_review() { # plant_self_review HEAD REVIEWER
  local h="$1" r="$2"
  : >"$PT_SBX/reviews.txt"; : >"$PT_SBX/comments.txt"
  printf 'id=1 state=COMMENT commit=%s user=%s verdict=PASS marker=PR-VERDICT|v=1|head=%s|verdict=PASS|reviewer=%s|substrate=opus-xhigh|findings=0|digest=deadbeef\n' \
    "$h" "$r" "$h" "$r" >>"$PT_SBX/reviews.txt"
  printf 'id=2 marker=PR-GO|v=1|head=%s|reviews=1|reviewers=%s|substrate=opus-xhigh\n' "$h" "$r" >>"$PT_SBX/comments.txt"
}
plant_independent_review() { # plant_independent_review HEAD REVIEWER (adds to what is already planted)
  local h="$1" r="$2"
  printf 'id=9 state=COMMENT commit=%s user=%s verdict=PASS marker=PR-VERDICT|v=1|head=%s|verdict=PASS|reviewer=%s|substrate=opus-xhigh|findings=0|digest=cafebabe\n' \
    "$h" "$r" "$h" "$r" >>"$PT_SBX/reviews.txt"
}

# ======================= IND1: a review by the AUTHOR is refused =========================================
pt_scenario_file gh_lifecycle; reset_scenario_state
git -C "$PT_WORK" checkout -q main >/dev/null 2>&1
printf 'ind1\n' >"$PT_WORK/ind1.txt"
pt_run create --task IND1 --roadmap-item IND1 --message "IND1: the feature"
pt_ok "IND1 create exit" "$PT_RC" 0
IND1_HEAD="$(head_of)"
# the engine's identity is author-agent (the fixture's `api user` answer), and the pull request's author is the
# author agent: a verdict filed under that same name is a self-review
verdict_file "$PT_SBX/v1.txt" PASS "$IND1_HEAD" author-agent
: >"$PT_SBX/requests.log"
pt_run review --task IND1 --verdict-file "$PT_SBX/v1.txt" --reviewer author-agent
pt_ok "IND1 a self-review is REFUSED" "$PT_RC" 3
pt_has "IND1 the reason names the identity" "$PT_OUT" "REASON: reviewer_is_author:author-agent"
pt_has "IND1 the reason quotes the measured constraint" "$PT_OUT" "422"
pt_has "IND1 the reason cites producer != verifier" "$PT_OUT" "11.4.240"
pt_ok "IND1 nothing was posted to the provider" "$(pt_called gh '-X POST' && echo 1 || echo 0)" 0
pt_ok "IND1 no review landed in the record" \
  "$(cat "$PT_SBX/reviews.txt" 2>/dev/null | wc -l | tr -d ' ')" 0
pt_lacks "IND1 no review is reported as recorded" "$PT_OUT" "REVIEW: author-agent PASS"
pt_has "IND1 the journal records the refusal" "$(pt_journal_states | tail -1)" "refused"

# ======================= IND2: the author is read from the PROVIDER, not assumed =========================
# The identity that posts is session-agent; the pull request's author (as the provider reports it) is
# pr-author-x. A verdict filed under pr-author-x is still the author's own review, so it is refused.
pt_base_conf; pt_scenario_file gh_lifecycle; reset_scenario_state
python3 - "$PT_SBX/scenario.json" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
for r in d["rules"]:
    if r.get("match") == "api user":
        r["stdout"] = "session-agent"
    if r.get("match") == "pr view":
        for k in ("then", "else"):
            if k in r.get("stdout_if_file", {}):
                r["stdout_if_file"][k] = r["stdout_if_file"][k] + " author=pr-author-x"
json.dump(d, open(p, "w"), indent=2)
PY
rm -f "$PT_SBX/scenario.json.counters"; : >"$PT_SBX/requests.log"
git -C "$PT_WORK" checkout -q main >/dev/null 2>&1
printf 'ind2\n' >"$PT_WORK/ind2.txt"
pt_run create --task IND2 --roadmap-item IND2 --message "IND2: the feature"
pt_ok "IND2 create exit" "$PT_RC" 0
IND2_HEAD="$(head_of)"
verdict_file "$PT_SBX/v2.txt" PASS "$IND2_HEAD" pr-author-x
pt_run review --task IND2 --verdict-file "$PT_SBX/v2.txt" --reviewer pr-author-x
pt_ok "IND2 the provider-reported author is refused too" "$PT_RC" 3
pt_has "IND2 the reason names the provider's author" "$PT_OUT" "REASON: reviewer_is_author:pr-author-x"
pt_ok "IND2 nothing was posted" "$(pt_called gh '-X POST' && echo 1 || echo 0)" 0
# control: a DIFFERENT reviewer on the same pull request is accepted, so the refusal is about identity and not
# about refusing everything (11.4.201(1): a guard that refuses every input has replaced a bypass with a deadlock)
verdict_file "$PT_SBX/v2b.txt" PASS "$IND2_HEAD" reviewer-one
pt_run review --task IND2 --verdict-file "$PT_SBX/v2b.txt" --reviewer reviewer-one
pt_has "IND2 control: an independent reviewer is accepted" "$PT_OUT" "INDEPENDENCE: reviewer=reviewer-one author=pr-author-x (distinct)"
pt_has "IND2 control: the independent review landed and was read back" "$PT_OUT" "REVIEW: reviewer-one PASS on"
pt_lacks "IND2 control: no independence refusal" "$PT_OUT" "REASON: reviewer_is_author"

# ======================= IND3: --dry-run shows the payload and writes nothing ============================
pt_base_conf; pt_scenario_file gh_lifecycle; reset_scenario_state
git -C "$PT_WORK" checkout -q main >/dev/null 2>&1
printf 'ind3\n' >"$PT_WORK/ind3.txt"
pt_run create --task IND3 --roadmap-item IND3 --message "IND3: the feature"
pt_ok "IND3 create exit" "$PT_RC" 0
IND3_HEAD="$(head_of)"
verdict_file "$PT_SBX/v3.txt" PASS "$IND3_HEAD" reviewer-two
: >"$PT_SBX/requests.log"
pt_run review --task IND3 --verdict-file "$PT_SBX/v3.txt" --reviewer reviewer-two --dry-run
pt_ok "IND3 dry run exit" "$PT_RC" 0
pt_has "IND3 the dry run says what it would post" "$PT_OUT" "DRY-RUN: would post a COMMENT review on #42"
pt_has "IND3 the payload is shown" "$PT_OUT" "DRY-RUN-PAYLOAD-BEGIN"
pt_has "IND3 the payload carries the marker the merge gate reads" "$PT_OUT" "PR-VERDICT|v=1|head=$IND3_HEAD"
pt_has "IND3 the payload names the reviewer" "$PT_OUT" "reviewer=reviewer-two"
pt_has "IND3 the payload is closed" "$PT_OUT" "DRY-RUN-PAYLOAD-END"
pt_ok "IND3 no review was posted" "$(pt_called gh '-X POST' && echo 1 || echo 0)" 0
pt_ok "IND3 nothing landed in the record" "$(cat "$PT_SBX/reviews.txt" 2>/dev/null | wc -l | tr -d ' ')" 0
# the dry run is a REHEARSAL of the decision, never a bypass: a self-review is refused in dry-run too
verdict_file "$PT_SBX/v3s.txt" PASS "$IND3_HEAD" author-agent
pt_run review --task IND3 --verdict-file "$PT_SBX/v3s.txt" --reviewer author-agent --dry-run
pt_ok "IND3 a dry-run self-review is still refused" "$PT_RC" 3
pt_has "IND3 the dry-run refusal names the identity" "$PT_OUT" "REASON: reviewer_is_author:author-agent"
pt_lacks "IND3 the dry run posted nothing for the refused case either" "$PT_OUT" "DRY-RUN-PAYLOAD-BEGIN"

# ======================= IND4: a merge with ONLY self-reviews is refused ================================
pt_base_conf; pt_scenario_file gh_lifecycle; reset_scenario_state
git -C "$PT_WORK" checkout -q main >/dev/null 2>&1
printf 'ind4\n' >"$PT_WORK/ind4.txt"
pt_run create --task IND4 --roadmap-item IND4 --message "IND4: the feature"
pt_ok "IND4 create exit" "$PT_RC" 0
IND4_HEAD="$(head_of)"
plant_self_review "$IND4_HEAD" author-agent
: >"$PT_SBX/requests.log"
pt_run merge --task IND4
pt_ok "IND4 a merge on self-reviews alone is REFUSED" "$PT_RC" 3
pt_has "IND4 the reason says the record is not independent" "$PT_OUT" "REASON: review_not_independent:author-agent"
pt_has "IND4 the self-review is named and excluded" "$PT_OUT" "CONDITION: self_reviews_ignored=1"
pt_ok "IND4 no merge was issued" "$(pt_called gh 'pr merge' && echo 1 || echo 0)" 0

# ======================= IND5: a self-review never contributes to the quorum ============================
# One INDEPENDENT pass plus one SELF pass, with the declared minimum at 2: the count is 1/2, not 2/2. This is the
# assertion that a "count the verdicts" implementation would fail while a "count the independent verdicts" one
# passes -- the reason the exclusion is written, not merely claimed.
pt_base_conf; pt_scenario_file gh_lifecycle; reset_scenario_state
git -C "$PT_WORK" checkout -q main >/dev/null 2>&1
printf 'ind5\n' >"$PT_WORK/ind5.txt"
pt_run create --task IND5 --roadmap-item IND5 --message "IND5: the feature"
pt_ok "IND5 create exit" "$PT_RC" 0
IND5_HEAD="$(head_of)"
plant_self_review "$IND5_HEAD" author-agent
plant_independent_review "$IND5_HEAD" reviewer-one
: >"$PT_SBX/requests.log"
pt_run merge --task IND5
pt_ok "IND5 the quorum counts INDEPENDENT verdicts only" "$PT_RC" 3
pt_has "IND5 the count is 1/2, not 2/2" "$PT_OUT" "REASON: review_quorum_unmet:1/2"
pt_has "IND5 the excluded self-review is disclosed" "$PT_OUT" "CONDITION: self_reviews_ignored=1 (author=author-agent)"
pt_ok "IND5 no merge was issued" "$(pt_called gh 'pr merge' && echo 1 || echo 0)" 0

# ======================= IND6: with the minimum met, a self-review neither blocks nor helps =============
pt_base_conf; pt_scenario_file gh_lifecycle; reset_scenario_state
sed -i.bak 's/^review_fanout_min=2$/review_fanout_min=1/' "$PT_CFG"
printf 'parity_before_retire=off\n' >>"$PT_CFG"
git -C "$PT_WORK" checkout -q main >/dev/null 2>&1
printf 'ind6\n' >"$PT_WORK/ind6.txt"
pt_run create --task IND6 --roadmap-item IND6 --message "IND6: the feature"
pt_ok "IND6 create exit" "$PT_RC" 0
IND6_HEAD="$(head_of)"
plant_self_review "$IND6_HEAD" author-agent
plant_independent_review "$IND6_HEAD" reviewer-one
MC="$(git -C "$PT_WORK" commit-tree "$(git -C "$PT_WORK" rev-parse 'HEAD^{tree}')" \
        -p "$(git -C "$PT_WORK" rev-parse refs/remotes/pr_remote/main)" \
        -p "$IND6_HEAD" -m merge)"
printf '%s' "$MC" >"$PT_SBX/merge_commit"
pt_run merge --task IND6
pt_ok "IND6 an independent review opens the gate" "$PT_RC" 0
pt_has "IND6 the merge is read back" "$PT_OUT" "MERGED: 42 state=MERGED"
pt_has "IND6 the self-review is still disclosed" "$PT_OUT" "CONDITION: self_reviews_ignored=1"
pt_has "IND6 the landing form is verified" "$PT_OUT" "LANDING: merge-commit"

# ======================= IND7: the control needle ======================================================
# 11.4.273: this value can only come from the fixture's `api user` answer, so it proves the whole chain
# (engine -> shim -> scenario -> assertion) was live rather than silently empty.
pt_base_conf; pt_scenario_file gh_healthy
pt_run preflight
pt_has "IND7 control needle: a fixture-only value reached the output" "$PT_OUT" "identity=author-agent"

pt_done "test_pr_independence"
