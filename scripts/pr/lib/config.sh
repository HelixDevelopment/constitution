# shellcheck shell=bash
# scripts/pr/lib/config.sh -- strict reader/validator of config/delivery.conf (sourced; never executed).
#
# Purpose
#   Turn the consumer's one tracked declaration file (11.4.297(A)) into a validated set of shell variables,
#   and REFUSE the run before anything is created when the file is absent, malformed, carries an unknown key,
#   a duplicated key, a value outside its closed set, or a combination the flow cannot honour.
#
# Inputs
#   PR_DELIVERY_CONF  path of the declaration (default <repo root>/config/delivery.conf)
#   The file format: `key=value`, one per line; a line whose first non-blank character is `#` is a comment;
#   blank lines are ignored; spaces around the key and the value are stripped; a `#` INSIDE a value is kept
#   (it is data, not a comment). List values are comma-separated. Every key is listed in PR_CFG_KEYS below.
#
# Outputs
#   pr_cfg_load            fills PR_CFG_<key> (uppercased) for every key, resolved value, and returns
#                          0 on success / 6 on any refusal, printing REASON: config_* on stdout.
#   pr_cfg_get KEY         echoes the resolved value of one key
#   pr_cfg_audit           prints one `key=value  [closed set]` line per known key (for `config --audit`)
#
# Side-effects
#   None beyond the variables above. The file is only READ. No network, no git.
#
# Cross-references
#   docs/scripts/pr_deliver.md (the key table), docs/guides/pr_delivery_engine_guide.md,
#   11.4.297(A) (the declaration), 11.4.6 (no guessing), 11.4.201 (refuse on the real condition).
#
# Classification: universal (11.4.17) -- the key set is the mechanism; every VALUE is consumer data.

# The complete key set. `R` = required, `S:<a|b|...>` = closed set, `I` = positive integer,
# `N` = non-negative integer, `L` = non-empty comma list, `T` = free text/token, `B` = boolean on|off,
# `M` = merge-window (`none` or a positive integer).
PR_CFG_KEYS="
decision_id:R
decision_date:R
decision_id_round2:T
mode:S:direct|pr
base:T
pr_remote:T
pr_repository:R
branch_prefix:T
pr_reviewers:L
pr_assignees:T
pr_approvers:T
landing_form:S:ff-only|merge-commit
merger:S:author-agent|human
protected_branches:T
shared_single_files:T
tool_written_paths:T
evidence_dir:T
merge_window_hours:M
go_record_location:S:pr-comment|committed|both
author_only_reviewer_policy:S:report-and-merge|report-and-stop
direct_push_guard:S:off|expected|enforced
own_repositories:T
review_fanout_min:I
review_substrate:S:opus-xhigh|sonnet-fallback|harness-unset
approval_mode:S:review-comment|approve-event
mergeable_poll_budget_s:N
preflight_max_age_minutes:N
delivery_journal_dir:T
skip_reason_allowlist:T
required_checks_assume_run:B
parity_before_retire:B
pr_provider:S:github|gitlab|gitea|
precheck_required:B
precheck_receipt_dir:T
precheck_size_target:N
"

pr_cfg_spec() { # pr_cfg_spec KEY -> the spec token (R/S:.../I/N/L/T/B/M) or empty when unknown
  local k spec
  for k in $PR_CFG_KEYS; do
    spec="${k#*:}"
    [ "${k%%:*}" = "$1" ] && { printf '%s' "$spec"; return 0; }
  done
  return 1
}

pr_cfg_get() { # pr_cfg_get <key>: the resolved value of one key (the storage name is uppercased)
  local n
  n="PR_CFG_$(printf '%s' "$1" | tr '[:lower:].-' '[:upper:]__')"
  eval "printf '%s' \"\${$n-}\""
}

# _pr_cfg_set KEY VALUE: assign PR_CFG_<UPPER>
_pr_cfg_set() {
  local n
  n="PR_CFG_$(printf '%s' "$1" | tr '[:lower:].-' '[:upper:]__')"
  printf -v "$n" '%s' "$2"
}

pr_cfg_defaults() {
  _pr_cfg_set decision_id "";            _pr_cfg_set decision_date ""
  _pr_cfg_set decision_id_round2 "";     _pr_cfg_set mode "direct"
  _pr_cfg_set base "main";               _pr_cfg_set pr_remote ""
  _pr_cfg_set pr_repository "";          _pr_cfg_set branch_prefix "task"
  _pr_cfg_set pr_reviewers "";           _pr_cfg_set pr_assignees ""
  _pr_cfg_set pr_approvers "";           _pr_cfg_set landing_form "merge-commit"
  _pr_cfg_set merger "author-agent";     _pr_cfg_set protected_branches ""
  _pr_cfg_set shared_single_files "";    _pr_cfg_set tool_written_paths ""
  _pr_cfg_set evidence_dir "docs/qa";    _pr_cfg_set merge_window_hours "24"
  _pr_cfg_set go_record_location "pr-comment"
  _pr_cfg_set author_only_reviewer_policy "report-and-stop"
  _pr_cfg_set direct_push_guard "off";   _pr_cfg_set own_repositories ""
  _pr_cfg_set review_fanout_min "2";     _pr_cfg_set review_substrate "opus-xhigh"
  _pr_cfg_set approval_mode "review-comment"
  _pr_cfg_set mergeable_poll_budget_s "90"
  _pr_cfg_set preflight_max_age_minutes "0"
  _pr_cfg_set delivery_journal_dir "";   _pr_cfg_set skip_reason_allowlist ""
  _pr_cfg_set required_checks_assume_run "off"
  _pr_cfg_set parity_before_retire "on"
  _pr_cfg_set pr_provider ""
  _pr_cfg_set precheck_required "on"; _pr_cfg_set precheck_receipt_dir ""; _pr_cfg_set precheck_size_target "1500"
}

pr_cfg_file() {
  if [ -n "${PR_DELIVERY_CONF:-}" ]; then printf '%s' "$PR_DELIVERY_CONF"; return 0; fi
  printf '%s' "$PR_ROOT/config/delivery.conf"
}

# pr_cfg_load: read + validate. On refusal prints RESULT/REASON and returns 6.
pr_cfg_load() {
  local f line n=0 key val spec seen=""
  f="$(pr_cfg_file)"
  pr_cfg_defaults
  if [ ! -f "$f" ]; then
    pr_out "RESULT: REFUSED"; pr_out "REASON: config_absent:$f"; return 6
  fi
  if [ ! -r "$f" ]; then
    pr_out "RESULT: REFUSED"; pr_out "REASON: config_absent:$f:unreadable"; return 6
  fi
  while IFS= read -r line || [ -n "$line" ]; do
    n=$((n + 1))
    line="${line%$'\r'}"
    case "$line" in ''|'#'*) continue ;; esac
    # a comment-only line whose first non-blank char is '#'
    case "$(printf '%s' "$line" | sed -e 's/^[[:space:]]*//')" in '#'*) continue ;; esac
    case "$line" in *=*) : ;; *)
      pr_out "RESULT: REFUSED"; pr_out "REASON: config_malformed_line:$n"; return 6 ;;
    esac
    key="$(printf '%s' "${line%%=*}" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
    val="$(printf '%s' "${line#*=}" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
    if [ -z "$key" ]; then
      pr_out "RESULT: REFUSED"; pr_out "REASON: config_malformed_line:$n"; return 6
    fi
    case "$key" in *[!A-Za-z0-9_.-]*)
      pr_out "RESULT: REFUSED"; pr_out "REASON: config_malformed_line:$n"; return 6 ;;
    esac
    if ! spec="$(pr_cfg_spec "$key")"; then
      pr_out "RESULT: REFUSED"; pr_out "REASON: config_unknown_key:$key"; return 6
    fi
    case " $seen " in *" $key "*)
      pr_out "RESULT: REFUSED"; pr_out "REASON: config_duplicate:$key"; return 6 ;;
    esac
    seen="$seen $key"
    _pr_cfg_set "$key" "$val"
  done <"$f"

  # required keys
  for key in $PR_CFG_KEYS; do
    spec="${key#*:}"; key="${key%%:*}"
    [ "$spec" = "R" ] || continue
    if [ -z "$(pr_cfg_get "$key")" ]; then
      pr_out "RESULT: REFUSED"; pr_out "REASON: config_missing:$key"; return 6
    fi
  done
  # a pr-mode declaration must name a reviewer list and a repository; direct mode has no PR at all
  if [ "$(pr_cfg_get mode)" = "pr" ]; then
    if [ -z "$(pr_cfg_get pr_reviewers)" ]; then
      pr_out "RESULT: REFUSED"; pr_out "REASON: config_invalid_value:pr_reviewers"; return 6
    fi
  fi
  # closed sets and types
  for key in $PR_CFG_KEYS; do
    spec="${key#*:}"; key="${key%%:*}"
    val="$(pr_cfg_get "$key")"
    case "$spec" in
      S:*)
        # the closed set is written "a|b|c"; an EMPTY member ("a|b|") declares that the empty value is legal.
        # Delimiting with '|' on both sides is what makes the membership test exact: a substring test would
        # accept "pr" inside "prerelease", which is the class of silent acceptance this validator exists to stop.
        local set="${spec#S:}"
        case "|$set|" in
          *"|$val|"*) : ;;
          *) pr_out "RESULT: REFUSED"; pr_out "REASON: config_invalid_value:$key"; return 6 ;;
        esac ;;
      I) pr_is_positive_int "$val" || { pr_out "RESULT: REFUSED"; pr_out "REASON: config_invalid_value:$key"; return 6; } ;;
      N) pr_is_nonneg_int "$val" || { pr_out "RESULT: REFUSED"; pr_out "REASON: config_invalid_value:$key"; return 6; } ;;
      B) case "$val" in on|off) : ;; *) pr_out "RESULT: REFUSED"; pr_out "REASON: config_invalid_value:$key"; return 6 ;; esac ;;
      M) case "$val" in none) : ;; *) pr_is_positive_int "$val" || { pr_out "RESULT: REFUSED"; pr_out "REASON: config_invalid_value:$key"; return 6; } ;; esac ;;
    esac
  done
  # normalise the list-shaped values
  _pr_cfg_set pr_reviewers "$(pr_list_trim "$(pr_cfg_get pr_reviewers)")"
  _pr_cfg_set pr_assignees "$(pr_list_trim "$(pr_cfg_get pr_assignees)")"
  _pr_cfg_set pr_approvers "$(pr_list_trim "$(pr_cfg_get pr_approvers)")"
  _pr_cfg_set protected_branches "$(pr_list_trim "$(pr_cfg_get protected_branches)")"

  # typed refinements
  if ! pr_is_repo_slug "$(pr_cfg_get pr_repository)"; then
    pr_out "RESULT: REFUSED"; pr_out "REASON: config_invalid_value:pr_repository"; return 6
  fi
  if ! pr_is_branch "$(pr_cfg_get base)"; then
    pr_out "RESULT: REFUSED"; pr_out "REASON: config_invalid_value:base"; return 6
  fi
  val="$(pr_cfg_get branch_prefix)"
  case "$val" in ''|*/*|*' '*) pr_out "RESULT: REFUSED"; pr_out "REASON: config_invalid_value:branch_prefix"; return 6 ;; esac
  val="$(pr_cfg_get review_fanout_min)"
  if [ "$val" -gt 8 ]; then
    pr_out "RESULT: REFUSED"; pr_out "REASON: config_invalid_value:review_fanout_min"; return 6
  fi
  # approve-event needs a distinct approver identity; without one the platform refuses the event itself
  # (measured: GitHub answers 422 "Review Can not approve your own pull request"), so the combination is
  # refused at config time instead of failing halfway through a delivery.
  if [ "$(pr_cfg_get approval_mode)" = "approve-event" ]; then
    local ap
    ap="$(pr_cfg_get pr_approvers)"
    if [ -z "$ap" ]; then
      pr_out "RESULT: REFUSED"; pr_out "REASON: config_invalid_combination:approval_mode"; return 6
    fi
    # every configured approver must be distinct from the author list
    local IFS=',' a distinct=0
    for a in $ap; do
      pr_list_has "$(pr_cfg_get pr_assignees)" "$a" || distinct=$((distinct + 1))
    done
    unset IFS
    if [ "$distinct" -eq 0 ]; then
      pr_out "RESULT: REFUSED"; pr_out "REASON: config_invalid_combination:approval_mode"; return 6
    fi
  fi
  return 0
}

# pr_cfg_audit: one line per known key with its resolved value and its closed set, so the data can be
# reviewed without opening the code.
pr_cfg_audit() {
  local k spec
  for k in $PR_CFG_KEYS; do
    spec="${k#*:}"; k="${k%%:*}"
    case "$spec" in
      S:*) pr_out "$k=$(pr_cfg_get "$k")  [${spec#S:}]" ;;
      I) pr_out "$k=$(pr_cfg_get "$k")  [positive integer]" ;;
      N) pr_out "$k=$(pr_cfg_get "$k")  [non-negative integer]" ;;
      B) pr_out "$k=$(pr_cfg_get "$k")  [on|off]" ;;
      M) pr_out "$k=$(pr_cfg_get "$k")  [none|positive integer]" ;;
      R) pr_out "$k=$(pr_redact "$(pr_cfg_get "$k")")  [required]" ;;
      L) pr_out "$k=$(pr_cfg_get "$k")  [non-empty comma list]" ;;
      *) pr_out "$k=$(pr_cfg_get "$k")" ;;
    esac
  done
}
