#!/usr/bin/env bash
# tests/pr/test_pr_config.sh -- unit tests of the delivery.conf strict validator and the CLI surface.
# CLASS (section 11.4.289(C)(2)): gate-logic / unit; no provider is contacted and no git state is changed.
# Run: bash tests/pr/test_pr_config.sh
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=tests/pr/lib.sh
. "$HERE/lib.sh"
pt_init

# --- C0 the CLI surface exists at all ---------------------------------------------------------------
pt_run --help
pt_ok "C0 --help exit" "$PT_RC" 0
pt_has "C0 usage" "$PT_OUT" "pr_deliver.sh"
pt_has "C0 exit table: REFUSED" "$PT_OUT" "3  REFUSED"
pt_has "C0 exit table: LOCKED" "$PT_OUT" "7  LOCKED"
pt_has "C0 exit table: CONFIG" "$PT_OUT" "6  CONFIG"

pt_run
pt_ok "C0 no arguments exit" "$PT_RC" 2
pt_has "C0 no arguments reason" "$PT_OUT" "REASON: usage_no_subcommand"

pt_run bogus-subcommand
pt_ok "C0 unknown subcommand exit" "$PT_RC" 2
pt_has "C0 unknown subcommand reason" "$PT_OUT" "REASON: usage_unknown_subcommand"

# --- C1 a valid config resolves --------------------------------------------------------------------
pt_base_conf
pt_run config
pt_ok "C1 exit" "$PT_RC" 0
pt_has "C1 result" "$PT_OUT" "RESULT: OK"
pt_has "C1 mode" "$PT_OUT" "mode=pr"
pt_has "C1 repository" "$PT_OUT" "pr_repository=owner/repo"
pt_has "C1 landing form" "$PT_OUT" "landing_form=merge-commit"
pt_has "C1 fanout" "$PT_OUT" "review_fanout_min=2"
pt_lacks "C1 does not print a credential value" "$PT_OUT" "GITHUB_TOKEN="

# --- C2 an unknown key is refused, never tolerated silently -----------------------------------------
pt_base_conf
printf 'totally_new_key=1\n' >>"$PT_CFG"
pt_run config
pt_ok "C2 unknown key exit" "$PT_RC" 6
pt_has "C2 unknown key reason" "$PT_OUT" "REASON: config_unknown_key:totally_new_key"

# --- C3 a value outside its closed set is refused ---------------------------------------------------
pt_base_conf
sed -i.bak 's/^mode=pr$/mode=banana/' "$PT_CFG"
pt_run config
pt_ok "C3 closed set exit" "$PT_RC" 6
pt_has "C3 closed set reason" "$PT_OUT" "REASON: config_invalid_value:mode"

pt_base_conf
sed -i.bak 's/^landing_form=merge-commit$/landing_form=squash/' "$PT_CFG"
pt_run config
pt_ok "C3 squash is refused (11.4.297(A.3))" "$PT_RC" 6
pt_has "C3 squash reason" "$PT_OUT" "REASON: config_invalid_value:landing_form"

pt_base_conf
sed -i.bak 's/^review_fanout_min=2$/review_fanout_min=0/' "$PT_CFG"
pt_run config
pt_ok "C3 fanout below 1 refused" "$PT_RC" 6
pt_has "C3 fanout reason" "$PT_OUT" "REASON: config_invalid_value:review_fanout_min"

# --- C4 a required key that is missing is named ----------------------------------------------------
pt_base_conf
sed -i.bak '/^pr_repository=/d' "$PT_CFG"
pt_run config
pt_ok "C4 missing key exit" "$PT_RC" 6
pt_has "C4 missing key reason" "$PT_OUT" "REASON: config_missing:pr_repository"

# --- C5 a duplicated key is refused ----------------------------------------------------------------
pt_base_conf
printf 'base=develop\n' >>"$PT_CFG"
pt_run config
pt_ok "C5 duplicate exit" "$PT_RC" 6
pt_has "C5 duplicate reason" "$PT_OUT" "REASON: config_duplicate:base"

# --- C6 an empty list value is refused (a reviewer list may not be empty) --------------------------
pt_base_conf
sed -i.bak 's/^pr_reviewers=reviewer-one$/pr_reviewers=/' "$PT_CFG"
pt_run config
pt_ok "C6 empty reviewer list exit" "$PT_RC" 6
pt_has "C6 empty reviewer reason" "$PT_OUT" "REASON: config_invalid_value:pr_reviewers"

# --- C7 a malformed line is named with its number --------------------------------------------------
pt_base_conf
printf 'this line has no equals sign\n' >>"$PT_CFG"
pt_run config
pt_ok "C7 malformed line exit" "$PT_RC" 6
pt_has "C7 malformed reason" "$PT_OUT" "REASON: config_malformed_line:"

# --- C8 a config file that does not exist is named, not guessed ------------------------------------
PT_CONF_OVERRIDE="$PT_SBX/absent.conf"
pt_run config
PT_CONF_OVERRIDE=""
pt_ok "C8 absent config exit" "$PT_RC" 6
pt_has "C8 absent config reason" "$PT_OUT" "REASON: config_absent"

# --- C9 the decision must be recorded (§11.4.297(A)) -----------------------------------------------
pt_base_conf
sed -i.bak '/^decision_id=/d' "$PT_CFG"
pt_run config
pt_ok "C9 no decision exit" "$PT_RC" 6
pt_has "C9 no decision reason" "$PT_OUT" "REASON: config_missing:decision_id"

# --- C10 comments, blank lines and surrounding spaces are tolerated --------------------------------
pt_base_conf
{
  printf '\n# a comment line\n'
  printf '  pr_assignees = spaced-account  \n'
} >>"$PT_CFG"
pt_run config
pt_ok "C10 spaces tolerated exit" "$PT_RC" 6   # pr_assignees already present -> duplicate
pt_has "C10 spaces tolerated duplicate" "$PT_OUT" "REASON: config_duplicate:pr_assignees"

# --- C11 the config audit lists every known key, so the data can be reviewed ------------------------
pt_base_conf
pt_run config --audit
pt_ok "C11 audit exit" "$PT_RC" 0
pt_has "C11 audit lists a key with its closed set" "$PT_OUT" "landing_form"
pt_has "C11 audit shows the closed set" "$PT_OUT" "ff-only|merge-commit"

# --- C12 an approval_mode of approve-event with no separate identity is refused at config time ------
pt_base_conf
sed -i.bak 's/^approval_mode=review-comment$/approval_mode=approve-event/' "$PT_CFG"
pt_run config
pt_ok "C12 approve-event without separate identity exit" "$PT_RC" 6
pt_has "C12 reason" "$PT_OUT" "REASON: config_invalid_combination:approval_mode"

pt_done "test_pr_config"
