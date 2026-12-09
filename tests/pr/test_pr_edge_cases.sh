#!/usr/bin/env bash
# tests/pr/test_pr_edge_cases.sh -- the edge cases the design's table enumerates beyond the happy path.
# CLASS (section 11.4.289(C)(2)): gate-logic / unit; providers are replayed from tests/pr/fixtures/scenarios,
# the git side is a real throwaway repository over a local bare remote. No network, no real pull request.
# Purpose: prove each refusal is DECIDED on the real condition (never on a proxy), and that the two providers
# this host cannot drive through their native CLI (GitLab: glab is broken; Gitea: no CLI at all) are handled
# over REST with the same state machine.
# Run: bash tests/pr/test_pr_edge_cases.sh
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

# ======================= EC1: the fan-out remote (several push URLs) is refused ==========================
# Pushing a task branch through it would land the branch on every mirror and widen retirement (11.4.297(C)(4)).
git -C "$PT_WORK" remote set-url --add --push pr_remote "$PT_BARE" >/dev/null 2>&1
git -C "$PT_WORK" remote set-url --add --push pr_remote "$PT_BARE" >/dev/null 2>&1
pt_scenario_file gh_healthy
pt_run preflight
pt_ok "EC1 exit" "$PT_RC" 3
pt_has "EC1 reason names the remote and the count" "$PT_OUT" "REASON: provider_ambiguous:pr_remote_pr_remote_has_2_push_urls"
git -C "$PT_WORK" config --unset-all "remote.pr_remote.pushurl" >/dev/null 2>&1 || true
git -C "$PT_WORK" remote set-url pr_remote "https://github.com/owner/repo.git" >/dev/null 2>&1

# ======================= EC2: a configured provider that disagrees with the host =========================
pt_base_conf
sed -i.bak 's/^review_fanout_min=2$/review_fanout_min=2\npr_provider=gitlab/' "$PT_CFG"
pt_scenario_file gh_healthy
pt_run preflight
pt_ok "EC2 exit" "$PT_RC" 3
pt_has "EC2 reason" "$PT_OUT" "REASON: provider_ambiguous:config_says_gitlab_host_says_github"

# ======================= EC3: an unimplemented provider is refused, never half-driven ===================
pt_base_conf
pt_setenv "PR_HOSTS_FILE=$PT_SBX/hosts2.tsv"
cat >"$PT_SBX/hosts2.tsv" <<'HOSTS'
github.com	github	https://api.github.com	GITHUB_TOKEN	-
git.example.invalid	gitflic	https://api.gitflic.ru	GITFLIC_TOKEN	unimplemented provider probe
HOSTS
pt_set_remote_url "https://git.example.invalid/owner/repo.git"
pt_scenario_file gh_healthy
pt_run preflight
pt_ok "EC3 exit" "$PT_RC" 3
pt_has "EC3 reason" "$PT_OUT" "REASON: provider_unimplemented:gitflic"
pt_set_remote_url "https://github.com/owner/repo.git"
pt_unsetenv

# ======================= EC4: a fork pull request is refused ============================================
pt_base_conf; pt_scenario_file gh_lifecycle; reset_state
git -C "$PT_WORK" checkout -q main >/dev/null 2>&1
printf 'fork\n' >"$PT_WORK/fork.txt"
pt_run create --task EC4 --roadmap-item EC4 --message "EC4: fork"
for r in one two; do verdict "$(git -C "$PT_WORK" rev-parse HEAD)" "reviewer-$r" "$PT_SBX/v.txt"; pt_run review --task EC4 --verdict-file "$PT_SBX/v.txt" --reviewer "reviewer-$r" >/dev/null; done
# the provider now reports that the head lives in somebody else's account
sed -i.bak 's/url=https:\/\/example.invalid\/pull\/42"}/url=https:\/\/example.invalid\/pull\/42 head_owner=somebody-else"}/g' "$PT_SBX/scenario.json"
rm -f "$PT_SBX/scenario.json.counters"
pt_run merge --task EC4
pt_ok "EC4 exit" "$PT_RC" 3
pt_has "EC4 reason" "$PT_OUT" "REASON: fork_pr_unsupported:somebody-else"
pt_no "EC4 no merge was issued" "$(pt_called gh 'pr merge' && echo 1 || echo 0)"

# ======================= EC5: a pull request opened against the WRONG base ==============================
pt_base_conf; pt_scenario_file gh_lifecycle; reset_state
git -C "$PT_WORK" checkout -q main >/dev/null 2>&1
printf 'base\n' >"$PT_WORK/base.txt"
sed -i.bak 's/base=main draft=false/base=develop draft=false/g' "$PT_SBX/scenario.json"
rm -f "$PT_SBX/scenario.json.counters"
pt_run create --task EC5 --roadmap-item EC5 --message "EC5: wrong base"
pt_ok "EC5 exit" "$PT_RC" 3
pt_has "EC5 reason" "$PT_OUT" "REASON: base_mismatch:42"

# ======================= EC6: the head moves between the review and the merge ===========================
pt_base_conf; pt_scenario_file gh_lifecycle; reset_state
git -C "$PT_WORK" checkout -q main >/dev/null 2>&1
printf 'moved\n' >"$PT_WORK/moved.txt"
pt_run create --task EC6 --roadmap-item EC6 --message "EC6: head will move"
for r in one two; do verdict "$(git -C "$PT_WORK" rev-parse HEAD)" "reviewer-$r" "$PT_SBX/v.txt"; pt_run review --task EC6 --verdict-file "$PT_SBX/v.txt" --reviewer "reviewer-$r" >/dev/null; done
# the provider reports a DIFFERENT head on the second read than on the first
python3 - "$PT_SBX/scenario.json" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
rules = d["rules"]
idx = next(i for i, r in enumerate(rules) if r.get("match") == "pr view")
view = rules[idx]
# the first TWO reads answer with the real head (preflight's look, then the merge's own verification) and the
# THIRD -- the re-read immediately before the merge -- reports a head that moved
rules.insert(idx + 1, {"match": "pr view", "exit": 0,
                       "stdout": "number=42 state=OPEN head=9999999999999999999999999999999999999999 base=main draft=false mergeable=MERGEABLE merge_state=CLEAN merge_commit= url=https://example.invalid/pull/42 head_owner=owner"})
view["times"] = 2
json.dump(d, open(p, "w"), indent=2)
PY
rm -f "$PT_SBX/scenario.json.counters"; : >"$PT_SBX/requests.log"
pt_run merge --task EC6
pt_ok "EC6 exit" "$PT_RC" 4
pt_has "EC6 reason" "$PT_OUT" "REASON: head_moved"
pt_no "EC6 no merge was issued" "$(pt_called gh 'pr merge' && echo 1 || echo 0)"

# ======================= EC7: a review that claims success but never LANDS ===============================
# The load-bearing anti-bluff case: the write call answers 0, the provider does not list the review.
pt_base_conf; pt_scenario_file gh_lifecycle; reset_state
git -C "$PT_WORK" checkout -q main >/dev/null 2>&1
printf 'phantom\n' >"$PT_WORK/ph.txt"
pt_run create --task EC7 --roadmap-item EC7 --message "EC7: phantom review"
python3 - "$PT_SBX/scenario.json" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
for r in d["rules"]:
    if r.get("record_review_to"):          # the POST "succeeds" but records nothing
        r.pop("record_review_to")
        r["stdout"] = '{"id":1}'
json.dump(d, open(p, "w"), indent=2)
PY
rm -f "$PT_SBX/scenario.json.counters"; : >"$PT_SBX/requests.log"
verdict "$(git -C "$PT_WORK" rev-parse HEAD)" reviewer-one "$PT_SBX/v.txt"
pt_run review --task EC7 --verdict-file "$PT_SBX/v.txt" --reviewer reviewer-one
pt_ok "EC7 exit" "$PT_RC" 1
pt_has "EC7 reason" "$PT_OUT" "REASON: review_not_landed:reviewer-one"
pt_lacks "EC7 the run does NOT claim the review was recorded" "$PT_OUT" "REVIEW: reviewer-one PASS"

# ======================= EC8: an incomplete verdict file is refused =====================================
pt_base_conf; pt_scenario_file gh_lifecycle; reset_state
printf 'VERDICT: PASS\n' >"$PT_SBX/incomplete.txt"
pt_run review --task EC7 --verdict-file "$PT_SBX/incomplete.txt" --reviewer reviewer-one
pt_ok "EC8 exit" "$PT_RC" 3
pt_has "EC8 reason" "$PT_OUT" "REASON: review_incomplete:verdict_file"

# ======================= EC9: a rejected merge is NOT retried ==========================================
pt_base_conf; pt_scenario_file gh_lifecycle; reset_state
git -C "$PT_WORK" checkout -q main >/dev/null 2>&1
printf 'noretry\n' >"$PT_WORK/nr.txt"
pt_run create --task EC9 --roadmap-item EC9 --message "EC9: rejected merge"
for r in one two; do verdict "$(git -C "$PT_WORK" rev-parse HEAD)" "reviewer-$r" "$PT_SBX/v.txt"; pt_run review --task EC9 --verdict-file "$PT_SBX/v.txt" --reviewer "reviewer-$r" >/dev/null; done
python3 - "$PT_SBX/scenario.json" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
d["rules"] = [r for r in d["rules"] if r.get("match") != "pr merge"]
d["rules"].insert(0, {"match": "pr merge", "exit": 1, "stdout": "", "stderr": "HTTP 409: merge conflict on the server"})
json.dump(d, open(p, "w"), indent=2)
PY
rm -f "$PT_SBX/scenario.json.counters"; : >"$PT_SBX/requests.log"
pt_run merge --task EC9
pt_ok "EC9 exit" "$PT_RC" 1
pt_has "EC9 reason" "$PT_OUT" "REASON: merge_rejected:"
pt_ok "EC9 the merge was attempted EXACTLY once" "$(grep -c 'pr merge' "$PT_SBX/requests.log" || true)" 1

# ======================= EC10: GitLab end to end over REST (glab is broken on this host) ================
pt_base_conf
pt_set_remote_url "https://gitlab.com/owner/repo.git"
# the reviewer REQUEST path is covered on GitHub (LC20/LC21); here the declaration uses the author-only list so
# the REST run exercises create -> verdict read-back -> GO -> merge -> landing form without depending on GitLab's
# user-lookup endpoint, whose shape is not part of what this suite can prove
sed -i.bak 's/^pr_reviewers=reviewer-one$/pr_reviewers=author-agent/' "$PT_CFG"
reset_state
cat >"$PT_SBX/scenario.json" <<'JSON'
{
  "_about": "GitLab driven entirely over REST: `glab` answers 127 (the measured snap failure), so every provider call goes through curl. The merge request exists only after `created.txt`, exactly as in the GitHub lifecycle fixture, and reviews/notes are replayed from what the POST carried.",
  "rules": [
    {"match": "--version", "exit": 127, "stderr": "cannot create temporary directory for the root file system"},
    {"match": "/user", "exit": 0, "stdout": "{\"username\":\"author-agent\"}"},
    {"regex": "/projects/owner%2Frepo([^/]|$)", "exit": 0, "stdout": "{\"archived\":false,\"default_branch\":\"main\",\"merge_method\":\"merge\",\"remove_source_branch_after_merge\":true,\"permissions\":{\"project_access\":{\"access_level\":50}}}"},
    {"match": "/approvals", "exit": 0, "stdout": "{\"approvals_before_merge\":0}"},
    {"match": "/protected_branches", "exit": 0, "stdout": "[{\"name\":\"main\",\"allow_force_push\":false}]"},
    {"regex": "-X POST.*merge_requests/([0-9]+)/notes", "record_note_json_to": "notes.json", "exit": 0, "stdout": "{\"id\":1}"},
    {"regex": "-X POST.*merge_requests$", "touch_file": "created.txt", "exit": 0, "stdout": "{\"iid\":7}"},
    {"regex": "merge_requests/([0-9]+)/notes", "stdout_file": "notes.json", "exit": 0},
    {"regex": "/users\\?username=", "exit": 0, "stdout": "[{\"id\":11}]"},
    {"regex": "-X PUT.*merge_requests/7$", "exit": 0, "stdout": "{}"},
    {"regex": "merge_requests\\?state=all", "stdout_if_file": {"file": "created.txt", "then": "[{\"iid\":7,\"state\":\"opened\",\"sha\":\"@HEAD@\",\"target_branch\":\"main\",\"draft\":false,\"web_url\":\"https://gitlab.example/mr/7\"}]", "else": "[]"}, "exit": 0},
    {"regex": "-X PUT.*merge_requests/7/merge", "touch_file": "merged.txt", "exit": 0, "stdout": "{\"iid\":7,\"state\":\"merged\"}"},
    {"regex": "merge_requests/7$", "stdout_if_file": {"file": "merged.txt", "then": "{\"iid\":7,\"state\":\"merged\",\"sha\":\"@HEAD@\",\"target_branch\":\"main\",\"draft\":false,\"detailed_merge_status\":\"mergeable\",\"merge_commit_sha\":\"@MERGE_COMMIT@\",\"web_url\":\"u\"}", "else": "{\"iid\":7,\"state\":\"opened\",\"sha\":\"@HEAD@\",\"target_branch\":\"main\",\"draft\":false,\"detailed_merge_status\":\"mergeable\",\"merge_commit_sha\":\"\",\"web_url\":\"u\"}"}, "exit": 0},
    {"regex": "-X DELETE.*repository/branches/", "exit": 0, "stdout": "{}", "git_delete_branch": {"remote": "pr_remote"}}
  ],
  "fallback": {"exit": 1, "stdout": "HTTP 404", "stderr": ""},
  "env_echo": ["GITLAB_TOKEN"]
}
JSON
rm -f "$PT_SBX/scenario.json.counters"; : >"$PT_SBX/requests.log"
git -C "$PT_WORK" checkout -q main >/dev/null 2>&1
printf 'gitlab\n' >"$PT_WORK/gl.txt"
printf '[]' >"$PT_SBX/notes.json"
pt_setenv "GITLAB_TOKEN=glpat-aaaaaaaaaaaaaaaaaaaa"
pt_run create --task EC10 --roadmap-item EC10 --message "EC10: gitlab rest"
pt_ok "EC10 create exit" "$PT_RC" 0
pt_has "EC10 create reports the merge request" "$PT_OUT" "PR: 7"
for r in one two; do verdict "$(git -C "$PT_WORK" rev-parse HEAD)" "reviewer-$r" "$PT_SBX/v.txt"; pt_run review --task EC10 --verdict-file "$PT_SBX/v.txt" --reviewer "reviewer-$r" >/dev/null; done
pt_has "EC10 the GO record was read back over REST" "$PT_OUT" "aggregate record posted and read back"
# The MERGE OBJECT the provider will report, created without moving main: the base tip and the reviewed head are
# its parents, so the engine's landing-form verification runs against a real object while the pre-merge ancestry
# condition still holds (main has not advanced yet).
TIP="$(git -C "$PT_WORK" rev-parse refs/remotes/pr_remote/main)"
MC="$(git -C "$PT_WORK" commit-tree "$(git -C "$PT_WORK" rev-parse 'HEAD^{tree}')" \
      -p "$TIP" -p "$(git -C "$PT_WORK" rev-parse HEAD)" -m "provider merge (simulated)")"
printf '%s' "$MC" >"$PT_SBX/merge_commit"
sed -i.bak 's/^parity_before_retire=on$/parity_before_retire=off/' "$PT_CFG" 2>/dev/null || true
printf 'parity_before_retire=off\n' >>"$PT_CFG"
pt_run merge --task EC10
pt_unsetenv
pt_ok "EC10 merge exit" "$PT_RC" 0
pt_has "EC10 merged read back over REST" "$PT_OUT" "MERGED: 7 state=MERGED"
pt_has "EC10 landing form verified" "$PT_OUT" "second parent"
pt_ok "EC10 the broken CLI was never used" "$(pt_called glab '/projects' && echo 1 || echo 0)" 0
pt_ok "EC10 the token never appeared in the output" "$(printf '%s' "$PT_OUT" | grep -c 'glpat-')" 0
pt_set_remote_url "https://github.com/owner/repo.git"

# ======================= EC11: Gitea reads over REST, and refuses a form it cannot offer =================
pt_base_conf
pt_set_remote_url "https://codeberg.org/owner/repo.git"
cat >"$PT_SBX/scenario.json" <<'JSON'
{
  "_about": "Gitea/Forgejo over REST (no CLI exists for it). The read path and the merge-method decision are exercised; the write verbs are UNCONFIRMED-live per the guide.",
  "rules": [
    {"match": "/user", "exit": 0, "stdout": "{\"login\":\"author-agent\"}"},
    {"regex": "/repos/owner/repo([^/]|$)", "exit": 0, "stdout": "{\"archived\":false,\"default_branch\":\"main\",\"allow_merge_commit\":true,\"allow_squash_merge\":true,\"allow_rebase_merge\":false,\"permissions\":{\"push\":true,\"admin\":true}}"},
    {"match": "/branch_protections", "exit": 0, "stdout": "[{\"branch_name\":\"main\",\"required_approvals\":0,\"status_check_contexts\":[]}]"}
  ],
  "fallback": {"exit": 1, "stdout": "HTTP 404", "stderr": ""},
  "env_echo": ["CODEBERG_GITEA_TOKEN"]
}
JSON
rm -f "$PT_SBX/scenario.json.counters"; : >"$PT_SBX/requests.log"
pt_setenv "CODEBERG_GITEA_TOKEN=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
pt_run preflight
pt_unsetenv
pt_ok "EC11 exit" "$PT_RC" 0
pt_has "EC11 gitea resolved" "$PT_OUT" "CHECK P3 provider PASS gitea"
pt_has "EC11 rest path used" "$PT_OUT" "CHECK P5 credential PASS"
pt_set_remote_url "https://github.com/owner/repo.git"

# ======================= EC12: mode=direct means there is no pull request at all ========================
pt_base_conf
sed -i.bak 's/^mode=pr$/mode=direct/' "$PT_CFG"
pt_scenario_file gh_healthy
pt_run create --task EC12 --roadmap-item EC12
pt_ok "EC12 exit" "$PT_RC" 0
pt_has "EC12 says the direct mode has no pull request" "$PT_OUT" "mode=direct"
pt_has "EC12 no-op, not a silent success" "$PT_OUT" "RESULT: NO-OP"
pt_no "EC12 opened nothing" "$(pt_called gh 'pr create' && echo 1 || echo 0)"

# ======================= EC13: the control needle =====================================================
pt_base_conf; pt_scenario_file gh_healthy
pt_run preflight
pt_has "EC13 control needle: a fixture-only value reached the output" "$PT_OUT" "identity=author-agent"

pt_done "test_pr_edge_cases"
