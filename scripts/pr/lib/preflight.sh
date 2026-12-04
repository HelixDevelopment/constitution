# shellcheck shell=bash
# shellcheck disable=SC2034  # sourced: the PR_PF_* results are read by pr_deliver.sh and lib/steps.sh
# scripts/pr/lib/preflight.sh -- S0: prove a pull request can be created, reviewed AND MERGED
# (sourced by pr_deliver.sh; never executed on its own).
#
# Purpose
#   This is the check the operator's absolute constraint depends on: "the flow must be used ONLY IF we can
#   genuinely create the PR, review it AND merge it -- never leave a PR hanging". It runs BEFORE anything is
#   created, reads only (GETs, `git ls-remote`, `git config`), and answers READY only when every check passes.
#   Every check names a CLOSED refusal code, so a failure is machine-actionable instead of an anecdote.
#
# Inputs
#   the validated declaration (lib/config.sh has run), PR_TASK (optional), the git working tree
#
# Outputs
#   one `CHECK <id> <name> <verdict> <detail>` line per check on stdout, then RESULT/REASON.
#   Verdicts: PASS, NOTE (informational, never blocks), SKIP (<closed reason>: check not applicable yet),
#   FAIL (blocks: the flow must not start), CANNOT-DETERMINE (blocks: the instrument could not answer).
#   PR_PF_VERDICT=READY|REFUSED and PR_PF_FAILED=<check ids> are set for the caller.
#
# The checks (each one exists because it is a measured way the flow strands a pull request)
#   P1  declaration           mode=pr and every key valid (already enforced by lib/config.sh; re-asserted)
#   P2  decision              a recorded decision id and date, not a placeholder
#   P3  provider              pr_remote resolves to exactly one host with a row in config/forge/hosts.tsv
#   P4  tooling               the provider's client is installed AND answers --version
#   P5  credential            a credential the provider ACCEPTS for this repository, with push/merge rights.
#                             Measured hazard: the ambient GITHUB_TOKEN is refused by the owning organisation
#                             (403) while the keyring credential of the same account works. Every candidate is
#                             tried and WHICH ONE ANSWERED is recorded (never a value).
#   P6  base branch           refs/heads/<base> exists on pr_remote
#   P7  merge method          the platform offers the declared landing form; ff-only is refused because no
#                             measured provider offers it and a squash/rebase would lose the reviewed head
#   P8  protection            the effective rules cannot demand something the flow cannot obtain: required
#                             approvals above the obtainable non-author accounts, or required status checks with
#                             no producer (11.4.297(C)(2)(f), the strand this check exists to prevent)
#   P9  drift                 no second open pull request for the task, no merged-but-present task branch
#   P10 tree                  a real repository, not detached, no in-progress git operation
#   P11 mergeability          the mergeability machinery answers; a fresh pull request is not yet pollable, which
#                             is a SKIP with a reason, not a FAIL (11.4.201: a guard must not refuse a repo that
#                             is merely unusual)
#   P12 enforcement honesty   direct_push_guard is recorded, and this engine does not claim it is installed
#
# Cross-references
#   lib/steps.sh (create calls this and refuses to run without READY), lib/provider.sh,
#   docs/scripts/pr_deliver.md (the check table + every refusal code), 11.4.297(C)(2), 11.4.201, 11.4.6.
#
# Classification: universal (11.4.17).

PR_PF_VERDICT="" PR_PF_FAILED="" PR_PF_LINES=""

pr_pf() { # pr_pf ID NAME VERDICT DETAIL
  local line
  line="CHECK $1 $2 $3${4:+ $4}"
  PR_PF_LINES="$PR_PF_LINES$line"$'\n'
  pr_out "$line"
}

# pr_pf_fail ID CODE [DETAIL]: record a blocking check and the refusal it maps to
pr_pf_fail() {
  PR_PF_FAILED="$PR_PF_FAILED $1"
  pr_reason "$2" "${3:-}"
  return 0
}

# pr_preflight_run [--for create|merge]: run every check. Returns 0 READY, 3 REFUSED, 5 CANNOT-DETERMINE.
pr_preflight_run() {
  local for_step="create"
  while [ $# -gt 0 ]; do
    case "$1" in --for) for_step="${2:-create}"; shift 2 ;; *) shift ;; esac
  done
  PR_PF_VERDICT="" PR_PF_FAILED="" PR_PF_LINES=""

  # ---- P1 declaration ---------------------------------------------------------------------------------
  if [ "$(pr_cfg_get mode)" != "pr" ]; then
    pr_pf P1 declaration SKIP mode_direct
    pr_out "NOTE: mode=direct -- no pull request is part of this repository's declared flow"
    PR_PF_VERDICT="READY"
    return 0
  fi
  pr_pf P1 declaration PASS "mode=pr"

  # ---- P2 decision ------------------------------------------------------------------------------------
  local did ddate
  did="$(pr_cfg_get decision_id)"; ddate="$(pr_cfg_get decision_date)"
  case "$did" in *PLACEHOLDER*|*TODO*|*TBD*|*UNSET*)
    pr_pf P2 decision FAIL "${did}"
    pr_pf_fail P2 no_recorded_decision "$did"
    return "$PR_EXIT_REFUSED" ;;
  esac
  case "$ddate" in
    [12][0-9][0-9][0-9]-[01][0-9]-[0-3][0-9]) pr_pf P2 decision PASS "$did $ddate" ;;
    *) pr_pf P2 decision FAIL "$ddate"; pr_pf_fail P2 config_invalid_value:decision_date
       return "$PR_EXIT_CONFIG" ;;
  esac

  # ---- P3 provider ------------------------------------------------------------------------------------
  local rc
  pr_provider_resolve quiet; rc=$?
  [ "$rc" -eq 0 ] || {
    pr_pf P3 provider FAIL "${PR_PROVIDER_ERR:-unknown}"
    pr_pf_fail P3 "${PR_PROVIDER_ERR%%:*}" "${PR_PROVIDER_ERR#*:}"
    return "$PR_EXIT_REFUSED"; }
  pr_pf P3 provider PASS "$PR_PROVIDER $PR_HOST"

  # ---- P4 tooling -------------------------------------------------------------------------------------
  case "$PR_PROVIDER" in
    github)
      if ! pr_have "$PR_GH_BIN"; then
        pr_pf P4 tooling FAIL "gh_absent"
        pr_pf_fail P4 pr_tool_absent gh
        return "$PR_EXIT_REFUSED"
      fi
      if ! "$PR_GH_BIN" --version >/dev/null 2>&1; then
        pr_pf P4 tooling FAIL "gh_broken"
        pr_pf_fail P4 pr_tool_broken gh
        return "$PR_EXIT_REFUSED"
      fi
      pr_pf P4 tooling PASS "$PR_GH_BIN" ;;
    gitlab|gitea)
      # the REST path needs curl and jq; the native CLI is NOT required and its absence is not a refusal
      if ! pr_have "$PR_CURL_BIN"; then
        pr_pf P4 tooling FAIL "curl_absent"
        pr_pf_fail P4 pr_tool_absent curl
        return "$PR_EXIT_REFUSED"
      fi
      if ! pr_have jq; then
        pr_pf P4 tooling FAIL "jq_absent"
        pr_pf_fail P4 pr_tool_absent jq
        return "$PR_EXIT_REFUSED"
      fi
      pr_pf P4 tooling PASS "$PR_CURL_BIN+jq (rest)"
      # an installed-but-broken native CLI is recorded, not used
      if pr_have glab; then
        if glab --version >/dev/null 2>&1; then
          pr_pf P4 note NOTE "glab_usable (rest is still the path this engine uses)"
        else
          pr_pf P4 note NOTE "glab_installed_but_broken (measured class: snap cannot create its temp dir); rest is used"
        fi
      fi ;;
  esac

  # ---- P5 credential ----------------------------------------------------------------------------------
  if ! pr_cred_probe; then
    pr_pf P5 credential FAIL "$(pr_redact "${PR_CRED_LAST_ERR:-no_credential_answered}")"
    case "${PR_CRED_TRIED:-}" in
      *refused*) pr_pf_fail P5 credentials_refused "tried:$(pr_redact "${PR_CRED_TRIED:-}")" ;;
      *)         pr_pf_fail P5 credentials_absent "$(pr_cfg_get pr_provider)_token_vars" ;;
    esac
    return "$PR_EXIT_REFUSED"
  fi
  local probe
  probe="$(prv_repo_probe)"
  case " $(pr_field "$probe" push) $(pr_field "$probe" admin) " in
    *" true "*) : ;;
    *)
      pr_pf P5 credential FAIL "no_push_right"
      pr_pf_fail P5 credentials_no_merge_right "$(pr_cfg_get pr_repository)"
      return "$PR_EXIT_REFUSED" ;;
  esac
  pr_pf P5 credential PASS "identity=$(prv_identity) via=$(pr_cred_describe)"

  # ---- P6 base branch ---------------------------------------------------------------------------------
  local remote="${PR_REMOTE_NAME:-$(pr_cfg_get pr_remote)}" base tips
  base="$(pr_cfg_get base)"
  if ! tips="$(pr_git ls-remote --heads "$remote" "refs/heads/$base" 2>/dev/null)"; then
    pr_pf P6 base CANNOT-DETERMINE "ls_remote_failed:$remote"
    pr_pf_fail P6 unreachable_upstream "$remote"
    return "$PR_EXIT_UNDETERMINED"
  fi
  if [ -z "$tips" ]; then
    pr_pf P6 base FAIL "refs/heads/$base absent on $remote"
    pr_pf_fail P6 base_absent "$base"
    return "$PR_EXIT_REFUSED"
  fi
  pr_pf P6 base PASS "$base@$(printf '%s' "$tips" | cut -c1-12)"

  # ---- P7 merge method --------------------------------------------------------------------------------
  local form
  form="$(pr_cfg_get landing_form)"
  case "$form" in
    merge-commit)
      case "$(pr_field "$probe" allow_merge_commit)" in
        true) pr_pf P7 merge_method PASS "merge-commit" ;;
        *) pr_pf P7 merge_method FAIL "allow_merge_commit=$(pr_field "$probe" allow_merge_commit)"
           pr_pf_fail P7 merge_method_not_allowed merge-commit
           return "$PR_EXIT_REFUSED" ;;
      esac ;;
    ff-only)
      pr_pf P7 merge_method FAIL "ff-only is not offered by any measured provider"
      pr_pf_fail P7 merge_method_not_allowed ff-only
      return "$PR_EXIT_REFUSED" ;;
  esac

  # ---- P8 protection ----------------------------------------------------------------------------------
  local rules rule approvals required_ctx contexts note
  rules="$(prv_rules "$base")"
  approvals=0 required_ctx=""; contexts=""
  # TWO different rule kinds matter and they arrive as SEPARATE lines: a pull_request rule carries the required
  # approval count, a required_status_checks rule carries the contexts. Reading only the first kind (the
  # earlier shape of this loop) reported "no required approvals" on a branch that required status checks and
  # would have opened a pull request into a check that can never run.
  while IFS= read -r rule; do
    [ -n "$rule" ] || continue
    case "$rule" in
      *rule=pull_request*)
        note="$(printf '%s' "$rule" | sed -n 's/.*approvals=\([0-9]*\).*/\1/p')"
        [ -n "$note" ] && [ "$note" -gt "$approvals" ] && approvals="$note" ;;
      *rule=required_status_checks*)
        contexts="$(printf '%s' "$rule" | sed -n 's/.*contexts=\([^ ]*\).*/\1/p')"
        [ -n "$contexts" ] && required_ctx="${required_ctx}${required_ctx:+,}$contexts" ;;
    esac
  done <<EOF
$rules
EOF
  local obtainable author
  author="$(prv_identity)"
  obtainable=0
  local IFS=',' rv
  for rv in $(pr_cfg_get pr_reviewers); do
    [ -n "$rv" ] || continue
    [ "$rv" = "$author" ] && continue
    obtainable=$((obtainable + 1))
  done
  for rv in $(pr_cfg_get pr_approvers); do
    [ -n "$rv" ] || continue
    [ "$rv" = "$author" ] && continue
    obtainable=$((obtainable + 1))
  done
  unset IFS
  if [ "$approvals" -gt 0 ] && [ "$obtainable" -lt "$approvals" ]; then
    pr_pf P8 protection FAIL "required_approvals=$approvals obtainable=$obtainable"
    pr_pf_fail P8 approvals_unobtainable "${approvals}>${obtainable}"
    return "$PR_EXIT_REFUSED"
  fi
  if [ -n "$required_ctx" ] && [ "$(pr_cfg_get required_checks_assume_run)" != "on" ]; then
    pr_pf P8 protection FAIL "required_status_checks=$required_ctx have no proven producer"
    pr_pf_fail P8 status_checks_unrunnable "$required_ctx"
    return "$PR_EXIT_REFUSED"
  fi
  if [ "$approvals" -gt 0 ]; then
    pr_pf P8 protection PASS "required_approvals=$approvals obtainable=$obtainable"
  else
    pr_pf P8 protection PASS "no required approvals (the recorded review comment is the gate, see the docs)"
  fi

  # ---- P9 drift ---------------------------------------------------------------------------------------
  if [ -n "${PR_TASK:-}" ]; then
    local branch rows n_open n_merged url
    branch="$(pr_branch_name)"
    rows="$(prv_pr_list_head "$branch")"
    n_open=0; n_merged=0
    while IFS= read -r rule; do
      [ -n "$rule" ] || continue
      case "$rule" in *state=OPEN*) n_open=$((n_open + 1)) ;; esac
      case "$rule" in *state=MERGED*) n_merged=$((n_merged + 1)) ;; esac
    done <<EOF
$rows
EOF
    if [ "$n_open" -gt 1 ]; then
      pr_pf P9 drift FAIL "duplicate_pr:${n_open}_open_for_$branch"
      pr_pf_fail P9 duplicate_pr "$branch"
      return "$PR_EXIT_REFUSED"
    fi
    if [ "$n_merged" -gt 0 ] && [ -n "$(pr_git ls-remote --heads "$remote" "refs/heads/$branch" 2>/dev/null)" ]; then
      pr_pf P9 drift FAIL "stale_branch:$branch merged but still on the remote"
      pr_pf_fail P9 stale_branch "$branch"
      return "$PR_EXIT_REFUSED"
    fi
    if [ "$n_open" -eq 1 ]; then
      pr_pf P9 drift PASS "adoptable: one open pull request for $branch"
    else
      pr_pf P9 drift PASS "no pull request for $branch yet"
    fi
  else
    # without a task id the task-scoped drift check cannot be evaluated: say so, do not pretend it passed
    pr_pf P9 drift SKIP no_task_id
  fi

  # ---- P10 tree ---------------------------------------------------------------------------------------
  if ! pr_git rev-parse --git-dir >/dev/null 2>&1; then
    pr_pf P10 tree FAIL "not_a_repository"
    pr_pf_fail P10 tree_not_quiescent not_a_repository
    return "$PR_EXIT_REFUSED"
  fi
  if ! pr_git symbolic-ref -q HEAD >/dev/null 2>&1; then
    pr_pf P10 tree FAIL "detached_head"
    pr_pf_fail P10 tree_detached
    return "$PR_EXIT_REFUSED"
  fi
  local gd
  gd="$(pr_git rev-parse --git-dir 2>/dev/null)"
  if [ -n "$gd" ] && { [ -f "$gd/MERGE_HEAD" ] || [ -f "$gd/rebase-merge/interactive" ] || [ -f "$gd/rebase-apply/rebasing" ] || [ -f "$gd/CHERRY_PICK_HEAD" ]; }; then
    pr_pf P10 tree FAIL "operation_in_progress"
    pr_pf_fail P10 tree_not_quiescent operation_in_progress
    return "$PR_EXIT_REFUSED"
  fi
  local dirty
  dirty="$(pr_git status --porcelain 2>/dev/null | wc -l | tr -d ' ')"
  if [ "$for_step" = "merge" ] && [ "$dirty" != "0" ]; then
    pr_pf P10 tree FAIL "working_tree_dirty:$dirty"
    pr_pf_fail P10 tree_not_quiescent "dirty:$dirty"
    return "$PR_EXIT_REFUSED"
  fi
  pr_pf P10 tree PASS "branch=$(pr_git rev-parse --abbrev-ref HEAD) dirty=$dirty"

  # ---- P11 mergeability machinery ---------------------------------------------------------------------
  if [ -n "${PR_TASK:-}" ]; then
    local existing
    existing="$(prv_pr_list_head "$(pr_branch_name)" | sed -n 's/^number=\([0-9]*\).*state=OPEN.*/\1/p' | head -1)"
    if [ -n "$existing" ]; then
      local mview
      mview="$(prv_pr_view "$existing")"
      local mval
      if mval="$(pr_field "$mview" mergeable)"; then
        pr_pf P11 mergeability PASS "pr=$existing $mval"
      else
        pr_pf P11 mergeability FAIL "mergeable field absent"
        pr_pf_fail P11 mergeability_unavailable "pr=$existing"
        return "$PR_EXIT_REFUSED"
      fi
    else
      pr_pf P11 mergeability SKIP no_pull_request_yet
    fi
  else
    pr_pf P11 mergeability SKIP no_task_id
  fi

  # ---- P12 enforcement honesty ------------------------------------------------------------------------
  case "$(pr_cfg_get direct_push_guard)" in
    off)
      pr_pf P12 enforcement NOTE "direct_push_guard=off: nothing mechanically stops a direct push to $(pr_cfg_get base)" ;;
    *)
      pr_pf P12 enforcement NOTE "direct_push_guard=$(pr_cfg_get direct_push_guard) is a CLAIM this engine does not verify" ;;
  esac

  PR_PF_VERDICT="READY"
  return 0
}

# pr_cmd_preflight: the S0 subcommand
pr_cmd_preflight() {
  pr_preflight_run --for create
  local rc=$?
  if [ "$rc" -eq 0 ]; then
    pr_out "RESULT: READY"
    return 0
  fi
  # pr_preflight_run already printed the failing CHECK line and set REASON
  pr_out "RESULT: REFUSED"
  [ -n "$PR_REASON" ] && pr_out "REASON: $PR_REASON"
  return "$rc"
}
