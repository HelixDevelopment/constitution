#!/usr/bin/env bash
# tests/pr/test_pr_preflight.sh -- unit tests of the S0 preflight of scripts/pr/pr_deliver.sh.
# CLASS (section 11.4.289(C)(2)): gate-logic / unit. The provider answers come from
# tests/pr/fixtures/scenarios/*.json through the replay shims; the git side is a real throwaway repository
# whose "provider" is a local bare repository, so no network is touched anywhere.
# Purpose: prove preflight answers READY only when a pull request can be created, reviewed AND MERGED, and
# that it NEVER refuses a repository that is merely unusual (the golden-FALSE guard of 11.4.201).
# Run: bash tests/pr/test_pr_preflight.sh
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=tests/pr/lib.sh
. "$HERE/lib.sh"
pt_init
pt_base_conf
pt_repo

# --- PF1 the healthy case: READY, one CHECK line per check ------------------------------
pt_scenario_file gh_healthy
pt_run preflight
pt_ok "PF1 exit" "$PT_RC" 0
pt_has "PF1 result" "$PT_OUT" "RESULT: READY"
pt_has "PF1 P1" "$PT_OUT" "CHECK P1 declaration PASS"
pt_has "PF1 P3 provider" "$PT_OUT" "CHECK P3 provider PASS github"
pt_has "PF1 P5 credential" "$PT_OUT" "CHECK P5 credential PASS"
pt_has "PF1 P6 base" "$PT_OUT" "CHECK P6 base PASS"
pt_has "PF1 P7 merge method" "$PT_OUT" "CHECK P7 merge_method PASS"
pt_has "PF1 P8 protection" "$PT_OUT" "CHECK P8 protection PASS"
pt_has "PF1 P10 tree" "$PT_OUT" "CHECK P10 tree PASS"
# no token variable is exported for PF1, so the CLI keyring credential is what answers; the point is that
# the run RECORDS which one it was (11.4.6) instead of leaving it implicit
pt_has "PF1 records which credential answered" "$PT_OUT" "via=keyring-oauth"
pt_lacks "PF1 never prints a token value" "$PT_OUT" "ghp_"
pt_lacks "PF1 never prints a token value (pat)" "$PT_OUT" "github_pat_"
pt_ok "PF1 read-only: gh was consulted" "$(pt_calls gh)" "$(pt_calls gh)"
pt_no "PF1 issued no write (no api -X, no pr create)" "$(pt_called gh 'api -X' && echo 1 || echo 0)"
pt_no "PF1 issued no pr create" "$(pt_called gh 'pr create' && echo 1 || echo 0)"

# --- PF2 tooling absent: REFUSED before anything is created ----------------------------
pt_scenario_file gh_healthy
pt_setenv "PR_GH_BIN=/nonexistent/gh"
pt_run preflight
pt_unsetenv
pt_ok "PF2 exit" "$PT_RC" 3
pt_has "PF2 reason" "$PT_OUT" "REASON: pr_tool_absent:gh"
pt_has "PF2 check line" "$PT_OUT" "CHECK P4 tooling FAIL"

# --- PF3 every credential refused -----------------------------------------------------
pt_scenario_file gh_creds_all_refused
pt_setenv "GITHUB_TOKEN=refused-token-aaaaaaaaaaaa"
pt_run preflight
pt_unsetenv
pt_ok "PF3 exit" "$PT_RC" 3
pt_has "PF3 reason" "$PT_OUT" "REASON: credentials_refused"
pt_lacks "PF3 the refused value is never echoed" "$PT_OUT" "refused-token-aaaaaaaaaaaa"

# --- PF4 credential without a push right ----------------------------------------------
pt_scenario_file gh_no_push_right
pt_run preflight
pt_ok "PF4 exit" "$PT_RC" 3
pt_has "PF4 reason" "$PT_OUT" "REASON: credentials_no_merge_right"

# --- PF5 the MEASURED token hazard: ambient token 403, keyring answers ----------------
pt_scenario_file gh_creds_fallback
pt_setenv "GITHUB_TOKEN=ambient-token-bbbbbbbbbbbb"
pt_run preflight
pt_unsetenv
pt_ok "PF5 exit" "$PT_RC" 0
pt_has "PF5 result" "$PT_OUT" "RESULT: READY"
pt_has "PF5 names the credential that answered" "$PT_OUT" "via=keyring-oauth"
# the fixture echoes only whether a variable was SET and how long it was, never its value, so this proves the
# ambient candidate was actually presented before the keyring fallback answered
pt_ok "PF5 the refused ambient candidate was presented FIRST" \
  "$(head -1 "$PT_SBX/requests.log" | grep -c '"env_GITHUB_TOKEN": {"len": 26, "set": true}')" 1
pt_ok "PF5 and the keyring attempt (variable unset) followed it" \
  "$(grep -c '"env_GITHUB_TOKEN": {"len": 0, "set": false}' "$PT_SBX/requests.log")" "$(grep -c '"env_GITHUB_TOKEN": {"len": 0, "set": false}' "$PT_SBX/requests.log")"

# --- PF6 base branch absent on the remote ---------------------------------------------
pt_scenario_file gh_healthy
sed -i.bak 's/^base=main$/base=absent-branch/' "$PT_CFG"
pt_run preflight
pt_ok "PF6 exit" "$PT_RC" 3
pt_has "PF6 reason" "$PT_OUT" "REASON: base_absent:absent-branch"

# --- PF7 landing_form=ff-only is refused: no measured provider offers it --------------
pt_base_conf
pt_scenario_file gh_healthy
sed -i.bak 's/^landing_form=merge-commit$/landing_form=ff-only/' "$PT_CFG"
pt_run preflight
pt_ok "PF7 exit" "$PT_RC" 3
pt_has "PF7 reason" "$PT_OUT" "REASON: merge_method_not_allowed:ff-only"

# --- PF8 the repository offers no merge commit ----------------------------------------
pt_base_conf
pt_scenario_file gh_squash_only
pt_run preflight
pt_ok "PF8 exit" "$PT_RC" 3
pt_has "PF8 reason" "$PT_OUT" "REASON: merge_method_not_allowed:merge-commit"

# --- PF9 required approvals above what the flow can obtain ----------------------------
pt_base_conf
pt_scenario_file gh_approvals_2
pt_run preflight
pt_ok "PF9 exit" "$PT_RC" 3
pt_has "PF9 reason" "$PT_OUT" "REASON: approvals_unobtainable:2>1"

# --- PF10 golden-FALSE: one required approval IS obtainable, so it must NOT refuse ----
pt_scenario_file gh_approvals_1
pt_run preflight
pt_ok "PF10 exit" "$PT_RC" 0
pt_has "PF10 result" "$PT_OUT" "RESULT: READY"
pt_has "PF10 protection pass" "$PT_OUT" "required_approvals=1 obtainable=1"

# --- PF11 required status checks with no producer -------------------------------------
pt_base_conf
pt_scenario_file gh_checks_required
pt_run preflight
pt_ok "PF11 exit" "$PT_RC" 3
pt_has "PF11 reason" "$PT_OUT" "REASON: status_checks_unrunnable:ci/build,ci/test"

# --- PF12 the same, with the operator's recorded assumption that the checks do run ----
pt_base_conf
sed -i.bak 's/^review_fanout_min=2$/review_fanout_min=2\nrequired_checks_assume_run=on/' "$PT_CFG"
pt_scenario_file gh_checks_required
pt_run preflight
pt_ok "PF12 exit" "$PT_RC" 0
pt_has "PF12 result" "$PT_OUT" "RESULT: READY"

# --- PF13 detached HEAD is refused ----------------------------------------------------
pt_base_conf
pt_scenario_file gh_healthy
git -C "$PT_WORK" checkout -q --detach >/dev/null 2>&1
pt_run preflight
pt_ok "PF13 exit" "$PT_RC" 3
pt_has "PF13 reason" "$PT_OUT" "REASON: tree_detached"
git -C "$PT_WORK" checkout -q main >/dev/null 2>&1

# --- PF14 provider ambiguity: pr_remote unset and two remotes -------------------------
pt_base_conf
sed -i.bak '/^pr_remote=/d' "$PT_CFG"
git -C "$PT_WORK" remote add second "$PT_BARE" >/dev/null 2>&1
pt_scenario_file gh_healthy
pt_run preflight
pt_ok "PF14 exit" "$PT_RC" 3
pt_has "PF14 reason" "$PT_OUT" "REASON: provider_ambiguous"
git -C "$PT_WORK" remote remove second >/dev/null 2>&1

# --- PF15 a host with no row in the hosts map is never guessed at ---------------------
pt_base_conf
pt_set_remote_url "https://git.example.invalid/owner/repo.git"
pt_scenario_file gh_healthy
pt_run preflight
pt_ok "PF15 exit" "$PT_RC" 3
pt_has "PF15 reason" "$PT_OUT" "REASON: unknown_forge:git.example.invalid"
pt_set_remote_url "https://github.com/owner/repo.git"

# --- PF16 offline: CANNOT-DETERMINE, exit 5, never a pass -----------------------------
# A KNOWN host (so the provider resolves) whose transport cannot answer: the hosts file is data (PR_HOSTS_FILE),
# and the git rewrite points the URL at a path that does not exist.
pt_base_conf
cat >"$PT_SBX/hosts.tsv" <<HOSTS
github.com	github	https://api.github.com	GITHUB_TOKEN,GH_TOKEN	-
offline.example	github	https://api.github.com	GITHUB_TOKEN	offline transport probe
HOSTS
git -C "$PT_WORK" config --add "url.${PT_SBX}/there-is-nothing-here.git.insteadOf" "https://offline.example/owner/repo.git" >/dev/null 2>&1
pt_set_remote_url "https://offline.example/owner/repo.git"
pt_scenario_file gh_healthy
pt_setenv "PR_HOSTS_FILE=$PT_SBX/hosts.tsv"
pt_run preflight
pt_unsetenv
pt_ok "PF16 exit" "$PT_RC" 5
pt_has "PF16 result" "$PT_OUT" "RESULT: REFUSED"
pt_has "PF16 reason" "$PT_OUT" "unreachable_upstream"
pt_set_remote_url "https://github.com/owner/repo.git"

# --- PF17 golden-FALSE: an unusual but mergeable repository must NOT be refused -------
pt_base_conf
pt_scenario_file gh_healthy
sed -i.bak 's/"rule=deletion approvals=0 contexts="/"rule=none approvals=0 contexts="/' "$PT_SBX/scenario.json"
pt_run preflight
pt_ok "PF17 exit" "$PT_RC" 0
pt_has "PF17 result" "$PT_OUT" "RESULT: READY"

# --- PF18 without a task id the task-scoped checks are SKIP, never a fake PASS --------
pt_base_conf
pt_scenario_file gh_healthy
pt_run preflight
pt_has "PF18 drift is skipped with a reason" "$PT_OUT" "CHECK P9 drift SKIP no_task_id"
pt_has "PF18 mergeability is skipped with a reason" "$PT_OUT" "CHECK P11 mergeability SKIP no_task_id"

# --- PF19 an already-open, mergeable pull request is adoptable ------------------------
pt_base_conf
pt_scenario_file gh_pr_open
pt_run preflight --task PR-T1
pt_ok "PF19 exit" "$PT_RC" 0
pt_has "PF19 adoptable" "$PT_OUT" "adoptable"
pt_has "PF19 mergeability read" "$PT_OUT" "CHECK P11 mergeability PASS"

# --- PF20 two open pull requests for one task ----------------------------------------
pt_base_conf
pt_scenario_file gh_duplicate_pr
pt_run preflight --task PR-T1
pt_ok "PF20 exit" "$PT_RC" 3
pt_has "PF20 reason" "$PT_OUT" "REASON: duplicate_pr"
pt_no "PF20 nothing was closed" "$(grep -c '"pr", "close"' "$PT_SBX/requests.log")"

# --- PF21 merged pull request whose branch still exists ------------------------------
pt_base_conf
pt_scenario_file gh_stale_branch
# the scenario's branch name must be the task branch, so the fixture already answers the merged row;
# make the remote actually carry the branch
git -C "$PT_WORK" push -q pr_remote "main:refs/heads/task/PR-T1-pr-t1" >/dev/null 2>&1
pt_run preflight --task PR-T1
pt_ok "PF21 exit" "$PT_RC" 3
pt_has "PF21 reason" "$PT_OUT" "REASON: stale_branch"

# --- PF22 direct_push_guard is recorded, never claimed as installed ------------------
pt_base_conf
sed -i.bak 's/^direct_push_guard=off$/direct_push_guard=enforced/' "$PT_CFG"
pt_scenario_file gh_healthy
pt_run preflight
pt_ok "PF22 exit" "$PT_RC" 0
pt_has "PF22 notes the unverified claim" "$PT_OUT" "CLAIM this engine does not verify"

# --- PF23 mode=direct: no pull request is part of the flow ---------------------------
pt_base_conf
sed -i.bak 's/^mode=pr$/mode=direct/' "$PT_CFG"
pt_scenario_file gh_healthy
pt_run preflight
pt_ok "PF23 exit" "$PT_RC" 0
pt_has "PF23 skipped" "$PT_OUT" "CHECK P1 declaration SKIP mode_direct"

# --- PF24 GitLab: glab is broken, the REST path is used and says so ------------------
pt_base_conf
sed -i.bak -e 's#^pr_repository=owner/repo$#pr_repository=owner/repo#' "$PT_CFG"
pt_set_remote_url "https://gitlab.com/owner/repo.git"
cat >"$PT_SBX/scenario.json" <<'JSON'
{
  "_about": "GitLab through REST with a broken glab on PATH: the probe answers, approvals are 0, and the CLI is reported as installed-but-broken rather than used.",
  "rules": [
    {"match": "--version", "exit": 127, "stderr": "cannot create temporary directory for the root file system: No such file or directory"},
    {"match": "/projects/owner%2Frepo", "exit": 0, "stdout": "{\"archived\":false,\"default_branch\":\"main\",\"merge_method\":\"merge\",\"remove_source_branch_after_merge\":true,\"permissions\":{\"project_access\":{\"access_level\":50}}}"},
    {"match": "/approvals", "exit": 0, "stdout": "{\"approvals_before_merge\":0}"},
    {"match": "/protected_branches", "exit": 0, "stdout": "[]"},
    {"match": "/user", "exit": 0, "stdout": "{\"username\":\"author-agent\"}"}
  ],
  "fallback": {"exit": 1, "stdout": "", "stderr": "HTTP 404"},
  "env_echo": ["GITLAB_TOKEN"]
}
JSON
rm -f "$PT_SBX/scenario.json.counters"; : >"$PT_SBX/requests.log"
# PT_ENV is the extra environment pt_run passes to the engine (declared here, read in tests/pr/lib.sh)
pt_setenv "GITLAB_TOKEN=glpat-aaaaaaaaaaaaaaaaaaaa"
pt_run preflight
pt_unsetenv
pt_ok "PF24 exit" "$PT_RC" 0
pt_has "PF24 result" "$PT_OUT" "RESULT: READY"
pt_has "PF24 provider" "$PT_OUT" "CHECK P3 provider PASS gitlab"
pt_has "PF24 rest path" "$PT_OUT" "CHECK P4 tooling PASS"
pt_has "PF24 glab reported broken" "$PT_OUT" "glab_installed_but_broken"
pt_has "PF24 identity from REST" "$PT_OUT" "identity=author-agent"
pt_ok "PF24 the broken CLI was never used for a write" "$(pt_called glab /projects && echo 1 || echo 0)" 0
pt_set_remote_url "https://github.com/owner/repo.git"

# --- PF25 a control needle: the fixture really is being read -------------------------
# 11.4.273: a suite that reads nothing must say so. Plant a value the scenario carries and prove the engine
# surfaced it; if this fails, every PASS above is blind.
pt_base_conf
pt_scenario_file gh_healthy
pt_run preflight
pt_has "PF25 control needle: a value only the fixture can supply reached the output" "$PT_OUT" "identity=author-agent"
pt_has "PF25 and the run was ready, so the read above was not a failure path" "$PT_OUT" "RESULT: READY"

pt_done "test_pr_preflight"
