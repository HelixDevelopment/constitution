#!/usr/bin/env bash
# shellcheck disable=SC2034  # the PR_* globals are read by the sourced lib/*.sh files; shellcheck
# analyses one file at a time and cannot see across the source boundary.
# scripts/pr/pr_deliver.sh -- pull-request delivery engine (11.4.297 + 11.4.288 + 11.4.299).
#
# Purpose
#   Deliver one unit of work through a pull request WITHOUT EVER LEAVING A PULL REQUEST STUCK, and prove
#   before anything is created that the pull request can actually be created, reviewed and MERGED.
#
#   The engine is the executable form of the declared delivery policy in config/delivery.conf (11.4.297(A)).
#   It runs one closed state machine and every step READS ITS EFFECT BACK from the provider or from git:
#   a tool's exit status is never the proof (11.4.108 layer 2/3, 11.4.115(F)). An APPROVE review EVENT is
#   NOT the gate and the documentation says so: on a platform with ONE identity the author's own approval is
#   refused by the platform itself (measured 422 "Review Can not approve your own pull request"), so the
#   recorded, read-back REVIEW COMMENT of an independent reviewer agent is the approval, and the engine only
#   attempts an APPROVE event when a distinct approver account is configured (approvers= + approval_mode=).
#
# Usage
#   pr_deliver.sh preflight [--task ID]           S0: prove a PR can be created, reviewed and merged
#   pr_deliver.sh create    --task ID [--slug S] [--message M] [--roadmap-item ID]...
#                                                          S1-S5: branch, commit, push, open (idempotent)
#   pr_deliver.sh review    --task ID --verdict-file F --reviewer NAME [--substrate S] [--dry-run]
#                                                          S6-S8: post the independent verdict, read it back,
#                                                                 post the aggregate GO record
#   pr_deliver.sh merge     --task ID [--no-cleanup] [--dry-run]
#                                                          S9-S12: verify, merge, read back, parity, retire
#   pr_deliver.sh status    [--task ID]           report the journal + the provider state
#   pr_deliver.sh recover   [--task ID] [--all]            drive an interrupted run to a terminal state
#   pr_deliver.sh reap      [--age-hours N]                report open task PRs with no live journal
#   pr_deliver.sh config    [--audit]                      validate config/delivery.conf and print it
#   pr_deliver.sh --help | --version
#
# Inputs
#   config/delivery.conf (PR_DELIVERY_CONF overrides)  the 11.4.297(A) declaration; every value is consumer DATA
#   the environment variable names it names            credentials are read BY NAME, never printed (11.4.10)
#   PR_JOURNAL_DIR                                     where the run journal is written (default under $HOME)
#   a git working tree                                 the engine never invents a change; it delivers one
#
# Outputs
#   stdout  RESULT: <WORD> / REASON: <code> / STATE: <state> / per-step and per-check detail lines
#   exit    0 OK  1 FAIL  2 USAGE  3 REFUSED  4 BLOCKED  5 CANNOT-DETERMINE  6 CONFIG  7 LOCKED
#           (the closed set is printed by --help and documented in docs/scripts/pr_deliver.md)
#
# Side-effects
#   create/review/merge WRITE: a task branch, a commit, a push to pr_remote, a pull request, a review
#   comment, a merge, a branch deletion. preflight/status/reap are READ-ONLY. Every mutation is preceded by a
#   precondition check and recorded in the journal BEFORE it is attempted, so an interrupted run is resumable.
#   The engine NEVER force-pushes, never rewrites history, never pushes the base branch, and never merges
#   without a read-back verdict naming the exact head being merged.
#
# Dependencies
#   bash >= 4, git, and for the provider: gh (github) or curl + a token (gitlab/gitea). python3 is used only
#   by the test fixtures, never by the engine. Reused, not re-implemented: config/forge/hosts.tsv (host ->
#   provider), scripts/sync/verify_upstream_parity.sh (11.4.299 parity), scripts/sync/push_all_upstreams.sh
#   (the only push path after a platform merge).
#
# Cross-references
#   docs/scripts/pr_deliver.md                    the script guide (exit codes, every refusal code)
#   docs/guides/pr_delivery_engine_guide.md       the operator guide (flow, recovery, what it does NOT do)
#   docs/guides/pr_delivery_landing_guide.md      the human-readable policy steps this engine executes
#   config/delivery.conf                          the declaration this engine reads
#   11.4.297 (PR delivery), 11.4.288 (all work on main, landing), 11.4.299 (merged is not delivered until
#   pushed), 11.4.6 (no guessing), 11.4.240/11.4.249 (producer is not the verifier), 11.4.201 (a guard
#   asserts the real condition), 11.4.18 (this block + docs/scripts companion), 11.4.28/11.4.177 (inherited
#   by reference, no consumer literal).
#
# Classification: universal (11.4.17) -- no account name, no host path, no project literal; the consumer
# supplies every value as data.
#
# Last verified: 2026-12-04 (see docs/scripts/pr_deliver.md for the evidence trail).

for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u

PR_SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
PR_ROOT="$(cd "$PR_SELF_DIR/../.." && pwd -P)"
# shellcheck source=scripts/pr/lib/common.sh
. "$PR_SELF_DIR/lib/common.sh"
# shellcheck source=scripts/pr/lib/config.sh
. "$PR_SELF_DIR/lib/config.sh"
# shellcheck source=scripts/pr/lib/journal.sh
. "$PR_SELF_DIR/lib/journal.sh"
# shellcheck source=scripts/pr/lib/lock.sh
. "$PR_SELF_DIR/lib/lock.sh"
# shellcheck source=scripts/pr/lib/provider.sh
. "$PR_SELF_DIR/lib/provider.sh"
# shellcheck source=scripts/pr/lib/preflight.sh
. "$PR_SELF_DIR/lib/preflight.sh"
# shellcheck source=scripts/pr/lib/steps.sh
. "$PR_SELF_DIR/lib/steps.sh"

PR_VERSION="1.0.0"

pr_usage() {
  cat <<'PR_USAGE_EOF'
pr_deliver.sh -- pull-request delivery engine (11.4.297). One state machine, every step read back.

USAGE
  pr_deliver.sh preflight [--task ID]
  pr_deliver.sh create    --task ID [--slug S] [--message M] [--roadmap-item ID]... [--multi-task-reason R]
                        [--no-commit]
  pr_deliver.sh review    --task ID --verdict-file F --reviewer NAME [--substrate S] [--post-go] [--dry-run]
  pr_deliver.sh merge     --task ID [--no-cleanup] [--dry-run]
  pr_deliver.sh status    [--task ID]
  pr_deliver.sh recover   [--task ID] [--all]
  pr_deliver.sh reap      [--age-hours N]
  pr_deliver.sh config    [--audit]
  pr_deliver.sh --help | --version

SUBCOMMANDS
  preflight   Prove from the PROVIDER'S OWN API that the pull request can be created, reviewed and MERGED,
              before anything is created. Read-only. The flow does not start on any other answer.
  create      branch -> commit (with the Roadmap-Item trailer) -> push -> open the pull request.
              Idempotent: an existing task branch is reused and an existing pull request is adopted,
              never duplicated (11.4.297(B)(2), (B)(4)).
  review      Post ONE independent reviewer's structured verdict as a pull request review comment, then READ
              IT BACK from the provider and verify the head sha and the findings digest. An APPROVE event is
              attempted only under approval_mode=approve-event with a distinct approver account.
  merge       Verify every merge condition (GO record + review read back + head pin + base ancestry), merge
              with the configured method, READ THE MERGED STATE BACK, verify the landing form, prove
              11.4.299 parity, then retire the task branch.
  status      Report the journal state and the provider state side by side. Read-only.
  recover     Resume whatever an interrupted run left behind, from the journal and the provider state.
              Never re-creates a branch or a pull request that already exists.
  reap        Report open task pull requests that have no live journal entry older than --age-hours
              (default: merge_window_hours). Reports; it never closes or merges anything.
  config      Validate the declaration and print it. --audit adds every key's closed set.

EXIT CODES (closed set)
  0  OK               the step ran and its effect was read back (or a NO-OP that needed no effect)
  1  FAIL             the step ran and the provider or local git contradicted the requested outcome
  2  USAGE            bad arguments, unknown subcommand
  3  REFUSED          a precondition refused BEFORE anything was created (a closed REASON code)
  4  BLOCKED          cannot proceed now and nothing is broken; resumable with `recover`
  5  CANNOT-DETERMINE an instrument could not answer (offline, unreadable provider state) -- never a pass
  6  CONFIG           delivery.conf schema or closed-set violation
  7  LOCKED           another run holds the per-repository+task lock

WHY AN APPROVE EVENT IS NOT THE GATE
  With one identity the platform refuses the author's own approval (measured: GitHub 422 "Review Can not
  approve your own pull request"). Enabling required approvals in that state would make every pull request
  permanently un-mergeable -- exactly the stranded pull request this engine exists to prevent. So the gate is
  the recorded, read-back REVIEW COMMENT of an independent reviewer agent, naming the exact head merged.
  That is advisory and agent-enforced, not platform-enforced, and the documentation says so plainly.

CONFIGURATION
  config/delivery.conf (or PR_DELIVERY_CONF). Every key and its closed set: `pr_deliver.sh config --audit`.
PR_USAGE_EOF
}

# ---- argument helpers ----------------------------------------------------------------------------------
PR_TASK="" PR_SLUG="" PR_MESSAGE="" PR_VERDICT_FILE="" PR_REVIEWER="" PR_SUBSTRATE=""
PR_NO_CLEANUP=0 PR_DRY_RUN=0 PR_ALL=0 PR_AGE_HOURS="" PR_AUDIT=0 PR_POST_GO=1
PR_ROADMAP_ITEMS=() PR_MULTI_REASON="" PR_NO_COMMIT=0

pr_need_value() { [ $# -ge 2 ] || { pr_out "RESULT: REFUSED"; pr_out "REASON: usage_missing_required:$1"; exit "$PR_EXIT_USAGE"; }; }

pr_parse_common() { # $@ = argv after the subcommand; sets the PR_* variables; unknown option -> USAGE
  while [ $# -gt 0 ]; do
    case "$1" in
      --task) pr_need_value "$@"; PR_TASK="$2"; shift 2 ;;
      --task=*) PR_TASK="${1#*=}"; shift ;;
      --slug) pr_need_value "$@"; PR_SLUG="$2"; shift 2 ;;
      --slug=*) PR_SLUG="${1#*=}"; shift ;;
      --message) pr_need_value "$@"; PR_MESSAGE="$2"; shift 2 ;;
      --message=*) PR_MESSAGE="${1#*=}"; shift ;;
      --roadmap-item) pr_need_value "$@"; PR_ROADMAP_ITEMS+=("$2"); shift 2 ;;
      --roadmap-item=*) PR_ROADMAP_ITEMS+=("${1#*=}"); shift ;;
      --multi-task-reason) pr_need_value "$@"; PR_MULTI_REASON="$2"; shift 2 ;;
      --verdict-file) pr_need_value "$@"; PR_VERDICT_FILE="$2"; shift 2 ;;
      --reviewer) pr_need_value "$@"; PR_REVIEWER="$2"; shift 2 ;;
      --substrate) pr_need_value "$@"; PR_SUBSTRATE="$2"; shift 2 ;;
      --age-hours) pr_need_value "$@"; PR_AGE_HOURS="$2"; shift 2 ;;
      --no-cleanup) PR_NO_CLEANUP=1; shift ;;
      --dry-run) PR_DRY_RUN=1; shift ;;
      --all) PR_ALL=1; shift ;;
      --audit) PR_AUDIT=1; shift ;;
      --post-go) PR_POST_GO=1; shift ;;
      --no-post-go) PR_POST_GO=0; shift ;;
      --no-commit) PR_NO_COMMIT=1; shift ;;
      -h|--help) pr_usage; exit 0 ;;
      *) pr_out "RESULT: REFUSED"; pr_out "REASON: usage_unknown_argument:$1"; exit "$PR_EXIT_USAGE" ;;
    esac
  done
}

# pr_need_task: every step but config/reap needs a task id
pr_need_task() {
  case "${PR_TASK:-}" in
    '') pr_out "RESULT: REFUSED"; pr_out "REASON: usage_missing_required:--task"; exit "$PR_EXIT_USAGE" ;;
  esac
  case "$PR_TASK" in
    *[!A-Za-z0-9._-]*|[!A-Za-z0-9]*)
      pr_out "RESULT: REFUSED"; pr_out "REASON: config_invalid_value:--task"; exit "$PR_EXIT_USAGE" ;;
  esac
}

# ---- subcommands ---------------------------------------------------------------------------------------
pr_cmd_config() {
  pr_cfg_load; local rc=$?
  if [ "$rc" -eq 0 ] && [ "$PR_AUDIT" -eq 1 ]; then
    pr_cfg_audit
  elif [ "$rc" -eq 0 ]; then
    local k
    for k in mode base pr_remote pr_repository branch_prefix landing_form merger pr_reviewers \
             pr_assignees review_fanout_min review_substrate approval_mode \
             merge_window_hours go_record_location author_only_reviewer_policy direct_push_guard \
             parity_before_retire required_checks_assume_run precheck_required precheck_receipt_dir; do
      pr_out "$k=$(pr_cfg_get "$k")"
    done
    pr_out "config_file=$(pr_cfg_file)"
  fi
  [ "$rc" -eq 0 ] || return "$rc"
  pr_finish OK
}

main() {
  [ $# -gt 0 ] || { pr_out "RESULT: REFUSED"; pr_out "REASON: usage_no_subcommand"; return "$PR_EXIT_USAGE"; }
  local sub="$1"; shift
  case "$sub" in
    -h|--help|help) pr_usage; return 0 ;;
    --version|version) printf 'pr_deliver.sh %s\n' "$PR_VERSION"; return 0 ;;
  esac
  pr_parse_common "$@"
  case "$sub" in
    config)
      ( pr_cmd_config ); return $? ;;
    preflight)
      pr_cfg_load || return $?; ( pr_cmd_preflight ); return $? ;;
    create)
      pr_need_task; pr_cfg_load || return $?; ( pr_cmd_create ); return $? ;;
    review)
      pr_need_task; pr_cfg_load || return $?
      case "${PR_VERDICT_FILE:-}" in '') pr_out "RESULT: REFUSED"; pr_out "REASON: usage_missing_required:--verdict-file"; return "$PR_EXIT_USAGE" ;; esac
      case "${PR_REVIEWER:-}" in '') pr_out "RESULT: REFUSED"; pr_out "REASON: usage_missing_required:--reviewer"; return "$PR_EXIT_USAGE" ;; esac
      ( pr_cmd_review ); return $? ;;
    merge)
      pr_need_task; pr_cfg_load || return $?; ( pr_cmd_merge ); return $? ;;
    status)
      pr_cfg_load || return $?; ( pr_cmd_status ); return $? ;;
    recover)
      pr_cfg_load || return $?; ( pr_cmd_recover ); return $? ;;
    reap)
      pr_cfg_load || return $?; ( pr_cmd_reap ); return $? ;;
    *)
      pr_out "RESULT: REFUSED"; pr_out "REASON: usage_unknown_subcommand:$sub"; return "$PR_EXIT_USAGE" ;;
  esac
}

main "$@"
exit $?
