# shellcheck shell=bash
# shellcheck disable=SC2034  # sourced: the constants and PR_RESULT/PR_REASON are read by pr_deliver.sh and lib/*
# scripts/pr/lib/common.sh -- shared output contract, validators and small helpers of the pull-request
# delivery engine (sourced by pr_deliver.sh; never executed on its own).
#
# Purpose
#   One place for the parts every step needs: the machine-readable output contract, the closed exit-code
#   set, the closed RESULT/REASON vocabulary, validators for the values that reach a provider, and the
#   digest/time helpers the journal and the review verdicts are built from.
#
# Output contract (every invocation, on stdout)
#   RESULT: <WORD>          WORD is one of OK READY NO-OP REFUSED BLOCKED FAIL CANNOT-DETERMINE LOCKED
#   REASON: <code>          present whenever the outcome is not OK/READY/NO-OP; a CLOSED code, one token
#   STATE: <state>          the journal state the run reached (steps only)
#   <KEY>: <value>          step detail lines; never a credential value (see pr_redact)
#   ...                     the per-check table (preflight) or the per-upstream table (parity)
#   The LAST line of a run is always `RESULT: ...` unless the run is `config`/`--help`/`--version`.
#   stderr carries diagnostics only; a consumer may read stdout alone.
#
# Exit codes (closed set; documented in pr_deliver.sh --help and docs/scripts/pr_deliver.md)
#   0 OK             the step ran and its effect was READ BACK (or a NO-OP that needed no effect)
#   1 FAIL           the step ran and the provider/local git contradicted the requested outcome
#   2 USAGE          bad arguments, unknown subcommand
#   3 REFUSED        a precondition refused BEFORE anything was created (closed REASON code)
#   4 BLOCKED        cannot proceed now and nothing is broken; the run is resumable
#   5 CANNOT-DETERMINE  an instrument could not answer (offline, unreadable provider state) -- never a pass
#   6 CONFIG         delivery.conf schema or closed-set violation
#   7 LOCKED         another run holds the per-repository+task lock
#
# Classification: universal (11.4.17) -- no project literal, no account name, no absolute host path.

# ---- exit codes -----------------------------------------------------------------------------------------
PR_EXIT_OK=0 PR_EXIT_FAIL=1 PR_EXIT_USAGE=2 PR_EXIT_REFUSED=3 PR_EXIT_BLOCKED=4
PR_EXIT_UNDETERMINED=5 PR_EXIT_CONFIG=6 PR_EXIT_LOCKED=7

# ---- closed vocabularies -------------------------------------------------------------------------------
# The skip/refusal reasons this engine can emit. A reason code outside this list is a programming defect and
# is reported as engine_reason_unlisted_<code> so the omission is visible instead of silent (11.4.69 / 11.4.6).
PR_REASONS="
config_absent config_malformed_line config_unknown_key config_duplicate config_missing
config_invalid_value config_invalid_combination config_no_effect
usage_no_subcommand usage_unknown_subcommand usage_missing_required usage_unknown_argument
pr_tool_absent pr_tool_broken credentials_absent credentials_refused credentials_no_merge_right
provider_ambiguous unknown_forge provider_unimplemented
base_absent base_not_declared merge_method_not_allowed
approvals_unobtainable status_checks_unrunnable guard_claim_unproven
task_already_in_flight stale_branch multi_branch_for_task task_branch_absent
tree_not_quiescent tree_detached no_changes_to_deliver
roadmap_item_absent roadmap_item_annotated multi_task_reason_absent
push_rejected push_readback_mismatch
pr_create_failed pr_create_unverified pr_absent pr_not_adopted pr_is_draft duplicate_pr base_mismatch
fork_pr_unsupported
review_absent review_incomplete review_failed review_head_mismatch review_quorum_unmet
review_not_independent reviewer_is_author
review_digest_mismatch review_not_landed review_timeout review_fanout_below_min
go_record_absent go_record_head_mismatch
self_approval_impossible approval_identity_absent approval_not_landed
head_moved mergeability_unknown pr_conflicts merge_rejected merge_not_confirmed
landing_form_unexpected
parity_incomplete mirror_lag unreachable_upstream
lock_held
interrupted state_unreadable state_unreachable
already_landed nothing_to_do
precheck_red precheck_blind precheck_receipt_invalid receipt_invalid receipt_head_mismatch receipt_unreadable
"
pr_reason_known() {
  case " $(printf '%s' "$PR_REASONS" | tr '\n' ' ') " in *" $1 "*) return 0 ;; esac
  return 1
}

# ---- output --------------------------------------------------------------------------------------------
PR_RESULT="" PR_REASON=""
pr_result() { PR_RESULT="$1"; }
# pr_out LINE...: print a detail line (stdout). Credential values are redacted first (see pr_redact).
pr_out() { local l; l="$(pr_redact "$*")"; printf '%s\n' "$l"; }
pr_say() { printf '%s\n' "$*" >&2; }
# pr_kv KEY VALUE: a "KEY: value" detail line
pr_kv() { pr_out "$1: $(pr_redact "$2")"; }
# pr_reason CODE [DETAIL]: record a closed reason
pr_reason() {
  if pr_reason_known "$1"; then PR_REASON="$1"; else PR_REASON="engine_reason_unlisted_$1"; fi
  if [ $# -ge 2 ] && [ -n "$2" ]; then PR_REASON="$PR_REASON:$2"; fi
  return 0
}
# pr_finish [CODE]: print RESULT/REASON and return the mapped exit status
#   pr_finish OK | pr_finish READY | pr_finish NO-OP | pr_finish REFUSED reason [detail] | ...
pr_finish() {
  local word="${1:-}" reason="" detail="" code
  case "$word" in
    REFUSED|BLOCKED|FAIL|CANNOT-DETERMINE|LOCKED)
      reason="${2:-}"; detail="${3:-}"
      [ -n "$reason" ] && pr_reason "$reason" "$detail"
      ;;
  esac
  # a success carries no reason: clearing it here stops a refusal recorded by an EARLIER check (for example
  # the informational preflight a step runs for itself) from being printed beside a successful outcome.
  case "$word" in OK|READY|NO-OP|"") PR_REASON="" ;; esac
  pr_out "RESULT: ${word:-$PR_RESULT}"
  [ -n "$PR_REASON" ] && pr_out "REASON: $PR_REASON"
  case "$word" in
    OK|READY|NO-OP|"") code=$PR_EXIT_OK ;;
    FAIL) code=$PR_EXIT_FAIL ;;
    REFUSED) code=$PR_EXIT_REFUSED ;;
    BLOCKED) code=$PR_EXIT_BLOCKED ;;
    CANNOT-DETERMINE) code=$PR_EXIT_UNDETERMINED ;;
    LOCKED) code=$PR_EXIT_LOCKED ;;
    *) code=$PR_EXIT_FAIL ;;
  esac
  return "$code"
}

# ---- redaction -----------------------------------------------------------------------------------------
# pr_redact TEXT: replace every known credential VALUE with ***. The names are the token variables of
# config/forge/hosts.tsv plus the usual ambient ones. A value shorter than 6 characters is not redacted by
# value (too many false hits) but is never printed by this engine in the first place.
PR_REDACT_NAMES="GITHUB_TOKEN GH_TOKEN GITHUB_TOKEN_PR_WRITE GITLAB_TOKEN CODEBERG_GITEA_TOKEN CODEBERG_TOKEN M3W_GITEA_TOKEN GITFLIC_TOKEN GITVERSE_TOKEN PR_TOKEN CI_JOB_TOKEN"
pr_redact() {
  local t="$1" n v
  for n in $PR_REDACT_NAMES; do
    eval "v=\${$n-}"
    [ "${#v}" -ge 6 ] || continue
    t="${t//"$v"/***}"
  done
  printf '%s' "$t"
}

# ---- validators ----------------------------------------------------------------------------------------
pr_is_sha() { case "$1" in ''|*[!0-9a-f]*) return 1 ;; esac; [ "${#1}" -eq 40 ] || [ "${#1}" -eq 64 ]; }
pr_is_positive_int() { case "$1" in ''|*[!0-9]*) return 1 ;; esac; [ "$1" -ge 1 ]; }
pr_is_nonneg_int() { case "$1" in ''|*[!0-9]*) return 1 ;; esac; return 0; }
pr_is_branch() {
  case "$1" in ''|-) return 1 ;; esac
  case "$1" in *..*|*' '*|*~*|*^*|*:*|*'?'*|*'*'*|*'['*|*\\*) return 1 ;; esac
  case "$1" in /*|*/) return 1 ;; esac
  case "$1" in *.lock) return 1 ;; esac
  return 0
}
pr_is_repo_slug() { case "$1" in ''|*/*/*|*' '*) return 1 ;; esac; case "$1" in */*) return 0 ;; *) return 1 ;; esac; }
pr_list_has() { # pr_list_has LIST ITEM
  local IFS=',' it
  for it in $1; do [ "$it" = "$2" ] && return 0; done
  return 1
}
pr_list_count() {
  local IFS=',' n=0 it
  for it in $1; do [ -n "$it" ] && n=$((n + 1)); done
  printf '%s' "$n"
}
pr_list_trim() { # pr_list_trim "a, b ,c" -> "a,b,c" (drop empty members)
  printf '%s' "$1" | tr ',' '\n' | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' -e '/^$/d' | paste -sd, -
}

# pr_field LINE KEY: the value of an exact `KEY=value` field of a one-line provider record.
#   The adapters emit `key=value` pairs separated by single spaces. A greedy `sed 's/.*state=//'` over such a
#   line returned `CLEAN` for a record that carried BOTH `state=MERGED` and `merge_state=CLEAN` -- a measurement
#   defect that reported a successful merge as unconfirmed. This helper splits on the field boundary instead of
#   pattern-matching the whole line, so a key that merely ENDS with another key can never be mistaken for it.
pr_field() { # pr_field LINE KEY
  local line="$1" want="$2" tok
  for tok in $line; do
    case "$tok" in
      "$want"=*) printf '%s' "${tok#*=}"; return 0 ;;
    esac
  done
  return 1
}

# ---- digests and time ----------------------------------------------------------------------------------
pr_sha256() { if command -v sha256sum >/dev/null 2>&1; then sha256sum | cut -d' ' -f1; else shasum -a 256 | cut -d' ' -f1; fi; }
pr_sha256_file() { if command -v sha256sum >/dev/null 2>&1; then sha256sum -- "$1" | cut -d' ' -f1; else shasum -a 256 -- "$1" | cut -d' ' -f1; fi; }
pr_now() { date -u +%Y-%m-%dT%H:%M:%SZ; }

# ---- tool presence -------------------------------------------------------------------------------------
pr_have() { command -v "$1" >/dev/null 2>&1; }

# ---- git (read-only unless the caller explicitly asks for a write) --------------------------------------
# Every git call clears the caller's repository-locating variables so a run can never be redirected at a
# different repository by the environment it inherits (the repo's git-env-hermetic rule).
# CON-653: the earlier `env -u` form cleared 8 of the 14 names (GIT_SHALLOW_FILE .. GIT_INTERNAL_SUPER_PREFIX
# were inherited); the subshell below clears the full canonical list, the form the census recognises.
pr_git() {
  (
    for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: subshell-scoped (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
    exec git "$@"
  )
}
pr_git_out() { pr_git "$@" 2>/dev/null; }

# pr_fetch_remote REMOTE: fetch one remote, prune. Read-only on the provider; the only network call the
# engine makes outside a provider adapter, and it is bounded.
pr_fetch_remote() {
  local r="$1"
  pr_git fetch --prune --quiet "$r" >/dev/null 2>&1
  return $?
}
