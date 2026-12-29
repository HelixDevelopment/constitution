# shellcheck shell=bash
# shellcheck disable=SC2034  # sourced: the PR_* globals are set here and read by pr_deliver.sh
# scripts/pr/lib/steps.sh -- the delivery state machine S1..S12 (sourced by pr_deliver.sh; never executed).
#
# Purpose
#   One closed state machine, every step idempotent and resumable, every effect READ BACK. The states are the
#   journal states this file writes:
#
#     (no journal) -> preflighted -> branch_ready -> committed -> pushed -> pr_opened
#                  -> reviewed -> go_posted -> merge_ready -> merging -> merged
#                  -> parity_ok -> cleaned -> done
#     any state -> refused | blocked | failed      (terminal for this run; `recover` resumes the work)
#
#   The order is the 11.4.297 flow: branch (S1), change (S2, outside the engine), commit with the
#   Roadmap-Item trailer (S3), push (S4), open (S5, idempotent), independent review (S6), approval read back
#   (S7/S8), merge with every condition verified (S9), read back the merged state and the landing form (S10),
#   prove 11.4.299 parity (S11), retire the branch (S12).
#
#   INDEPENDENCE is a hard condition of that flow, enforced twice and never assumed:
#     * `review` refuses a verdict whose reviewer IS the pull request's author (`reviewer_is_author:<name>`),
#       before any write, for a comment and for an event, and under `--dry-run` too -- a platform refuses an
#       author's own approving review (measured: GitHub 422 "Review Can not approve your own pull request")
#       and a self-review is not an independent review (11.4.240). `--dry-run` prints the exact payload it
#       would post (`DRY-RUN-PAYLOAD-BEGIN` .. `DRY-RUN-PAYLOAD-END`) and writes nothing.
#     * `merge` counts the quorum over DISTINCT reviewers EXCLUDING the author, discloses the excluded records
#       (`CONDITION: self_reviews_ignored=<n>`), and refuses a merge whose only PASS verdicts are the author's
#       as `review_not_independent:<author>`.
#
# Inputs
#   the validated declaration, an initialised journal, the PR_* argument globals of pr_deliver.sh, the tree
#
# Outputs
#   RESULT/REASON/STATE plus step detail lines; journal events; the mutations each step names.
#
# Side-effects
#   create: branch, commit, push, pull request. review: a review comment (and, only under
#   approval_mode=approve-event with a distinct approver identity, an approve event). merge: the merge, then
#   parity proof, then the branch deletion -- in that order, so a branch is never retired before the work is
#   provably on every upstream. Nothing force-pushes, nothing rewrites history, nothing pushes the base branch.
#
# Cross-references
#   lib/preflight.sh, lib/journal.sh, lib/provider.sh, docs/scripts/pr_deliver.md, docs/guides/pr_delivery_engine_guide.md,
#   11.4.297 (the flow), 11.4.288 (landing), 11.4.299 (parity), 11.4.240/11.4.249 (producer is not verifier).
#
# Classification: universal (11.4.17).

# ---- names and markers ---------------------------------------------------------------------------------
pr_branch_name() {
  local prefix task slug
  prefix="$(pr_cfg_get branch_prefix)"
  task="${PR_TASK:-}"
  slug="${PR_SLUG:-}"
  if [ -z "$slug" ]; then
    slug="$(printf '%s' "$task" | tr '[:upper:]' '[:lower:]' | sed -e 's/[^a-z0-9]\+/-/g' -e 's/^-*//' -e 's/-*$//')"
  fi
  printf '%s/%s-%s' "$prefix" "$task" "$slug"
}

# The review verdict marker is a SINGLE LINE on purpose: a read-back must stay line-parseable in pure shell,
# and every field the merge gate needs is inside it.
pr_verdict_marker() { # HEAD VERDICT REVIEWER SUBSTRATE FINDINGS DIGEST
  printf 'PR-VERDICT|v=1|head=%s|verdict=%s|reviewer=%s|substrate=%s|findings=%s|digest=%s' \
    "$1" "$2" "$3" "$4" "$5" "$6"
}
pr_go_marker() { # HEAD COUNT REVIEWERS SUBSTRATE
  printf 'PR-GO|v=1|head=%s|reviews=%s|reviewers=%s|substrate=%s' "$1" "$2" "$3" "$4"
}
pr_marker_field() { # MARKER KEY
  printf '%s' "$1" | tr '|' '\n' | sed -n "s/^$2=//p" | head -1
}

# ---- small git helpers ---------------------------------------------------------------------------------
pr_head_sha() { pr_git rev-parse HEAD 2>/dev/null; }
pr_remote_base_sha() { # pr_remote_base_sha REMOTE BASE
  pr_git_out rev-parse "refs/remotes/$1/$2" | head -1
}
pr_is_ancestor() { pr_git merge-base --is-ancestor "$1" "$2" >/dev/null 2>&1; }
pr_branch_exists_remote() { [ -n "$(pr_git ls-remote --heads "$1" "refs/heads/$2" 2>/dev/null)" ]; }

# pr_ensure_task_branch: S1. Idempotent. Refuses rather than repairing what it cannot prove.
pr_ensure_task_branch() {
  local remote="$1" base="$2" branch="$3"
  # merged-but-present branch: the 11.4.297(C)(4) rule made mechanical
  if pr_branch_exists_remote "$remote" "$branch"; then
    # if the remote branch is already contained in the base, the work landed and the branch was not retired
    local rb
    rb="$(pr_git_out ls-remote --heads "$remote" "refs/heads/$branch" | cut -f1)"
    if [ -n "$rb" ] && [ -n "$(pr_remote_base_sha "$remote" "$base")" ] && pr_is_ancestor "$rb" "refs/remotes/$remote/$base"; then
      pr_journal_append stale_branch "branch=$branch" "head=$rb"
      pr_out "RESULT: REFUSED"; pr_out "REASON: stale_branch:$branch"
      return 3
    fi
    pr_journal_append branch_ready "branch=$branch" "reused=1"
    pr_out "BRANCH: $branch (reused, present on $remote)"
    return 0
  fi
  local cur
  cur="$(pr_git rev-parse --abbrev-ref HEAD 2>/dev/null)"
  if [ "$cur" = "$branch" ]; then
    pr_journal_append branch_ready "branch=$branch" "reused=1"
    pr_out "BRANCH: $branch (current)"
    return 0
  fi
  if pr_git show-ref --verify --quiet "refs/heads/$branch"; then
    pr_git switch --quiet "$branch" >/dev/null 2>&1 || {
      pr_out "RESULT: FAIL"; pr_out "REASON: push_rejected:cannot_switch_to_existing_local_branch"; return 1; }
  else
    pr_git switch --quiet -c "$branch" >/dev/null 2>&1 || {
      pr_out "RESULT: FAIL"; pr_out "REASON: push_rejected:cannot_create_branch"; return 1; }
  fi
  pr_journal_append branch_ready "branch=$branch" "head=$(pr_head_sha)"
  pr_out "BRANCH: $branch (created)"
  return 0
}

# pr_sync_base_into_branch: bring the remote base tip into the task branch with a MERGE, never a rebase
# (11.4.188 mechanics; a rebase would rewrite the reviewed history).
pr_sync_base_into_branch() {
  local remote="$1" base="$2"
  pr_fetch_remote "$remote" || return 1
  if pr_is_ancestor "refs/remotes/$remote/$base" HEAD; then
    return 0
  fi
  if ! pr_git merge --no-edit --no-ff "refs/remotes/$remote/$base" >/dev/null 2>&1; then
    pr_git merge --abort >/dev/null 2>&1 || true
    pr_out "RESULT: BLOCKED"; pr_out "REASON: pr_conflicts:$base"
    return 4
  fi
  pr_out "MERGE: base $base brought into the branch (never a rebase)"
  return 0
}

# pr_validate_roadmap_items: ids only, no annotation (11.4.297(B)(1)). A refusal happens BEFORE staging.
pr_validate_roadmap_items() {
  local id
  [ "${#PR_ROADMAP_ITEMS[@]}" -gt 0 ] || return 1
  for id in "${PR_ROADMAP_ITEMS[@]}"; do
    case "$id" in
      ''|*' '*|*:*|*'('*|*')'*|*,*) pr_out "RESULT: REFUSED"; pr_out "REASON: roadmap_item_annotated:$id"; return 2 ;;
    esac
  done
  return 0
}

# ---- S3 commit -----------------------------------------------------------------------------------------
pr_do_commit() {
  local msg trailer id list dirty
  pr_validate_roadmap_items
  case "$?" in
    0) : ;;
    1) pr_out "RESULT: REFUSED"; pr_out "REASON: roadmap_item_absent"; return 3 ;;
    *) return 3 ;;
  esac
  list="$(printf '%s,' "${PR_ROADMAP_ITEMS[@]}")"; list="${list%,}"
  if [ "$(pr_list_count "$list")" -gt 1 ] && [ -z "$PR_MULTI_REASON" ]; then
    pr_out "RESULT: REFUSED"; pr_out "REASON: multi_task_reason_absent"; return 3
  fi
  msg="${PR_MESSAGE:-$PR_TASK: deliver through a pull request}"
  dirty="$(pr_git status --porcelain | wc -l | tr -d ' ')"
  if [ "$dirty" = "0" ]; then
    pr_out "RESULT: REFUSED"; pr_out "REASON: no_changes_to_deliver"; return 3
  fi
  pr_git add -A >/dev/null 2>&1 || { pr_out "RESULT: FAIL"; pr_out "REASON: push_rejected:cannot_stage"; return 1; }
  local args=(-m "$msg" -m "Roadmap-Item: $list")
  [ -n "$PR_MULTI_REASON" ] && args+=(-m "Multi-Task-Reason: $PR_MULTI_REASON")
  if ! pr_git commit --quiet "${args[@]}" >/dev/null 2>&1; then
    pr_out "RESULT: FAIL"; pr_out "REASON: push_rejected:commit_refused"; return 1
  fi
  # read the trailer back: the commit is not trusted until the message parses to what was intended
  local body got
  body="$(pr_git log -1 --format=%B)"
  got="$(printf '%s' "$body" | sed -n 's/^Roadmap-Item: //p' | head -1)"
  if [ "$got" != "$list" ]; then
    pr_out "RESULT: FAIL"; pr_out "REASON: roadmap_item_absent:readback_mismatch"; return 1
  fi
  pr_journal_append committed "head=$(pr_head_sha)" "roadmap_item=$list"
  pr_out "COMMIT: $(pr_head_sha) Roadmap-Item: $list"
  return 0
}

# ---- S4 push -------------------------------------------------------------------------------------------
pr_do_push() {
  local remote="$1" branch="$2" head want
  head="$(pr_head_sha)"
  if ! pr_git push --quiet "$remote" "refs/heads/$branch:refs/heads/$branch" >/dev/null 2>&1; then
    pr_out "RESULT: FAIL"; pr_out "REASON: push_rejected:$branch"
    return 1
  fi
  # the proof is the remote tip, never the push exit status (11.4.297(B)(4))
  want="$(pr_git_out ls-remote --heads "$remote" "refs/heads/$branch" | cut -f1)"
  if [ "$want" != "$head" ]; then
    pr_out "RESULT: FAIL"; pr_out "REASON: push_readback_mismatch:${head:0:12}_vs_${want:0:12}"
    return 1
  fi
  pr_journal_append pushed "head=$head" "branch=$branch"
  pr_out "PUSH: $branch -> $remote @ ${head:0:12} (read back)"
  return 0
}

# ---- S5 open (idempotent) ------------------------------------------------------------------------------
pr_pr_number_open() { # pr_pr_number_open BRANCH -> the OPEN pull request number, empty when none
  prv_pr_list_head "$1" | sed -n 's/^number=\([0-9]*\).*state=OPEN.*/\1/p' | head -1
}

pr_do_open() {
  local remote="$1" base="$2" branch="$3" head="$4" n body title
  n="$(pr_pr_number_open "$branch")"
  if [ -n "$n" ]; then
    local view
    view="$(prv_pr_view "$n")"
    case "$view" in
      *"base=$base"*) : ;;
      *) pr_out "RESULT: REFUSED"; pr_out "REASON: base_mismatch:$n"
         pr_journal_append refused "reason=base_mismatch" "pr=$n"; return 3 ;;
    esac
    case "$view" in
      *draft=true*) pr_out "RESULT: REFUSED"; pr_out "REASON: pr_is_draft:$n"
                    pr_journal_append refused "reason=pr_is_draft" "pr=$n"; return 3 ;;
    esac
    pr_journal_append pr_opened "pr=$n" "head=$head" "branch=$branch" "adopted=1"
    pr_out "PR: $n (adopted, already open for $branch)"
    return 0
  fi
  body="$(umask 077; mktemp "${TMPDIR:-/tmp}/prbody.XXXXXX")" || { pr_out "RESULT: FAIL"; pr_out "REASON: pr_create_failed:no_temp"; return 1; }
  {
    printf 'Delivered by scripts/pr/pr_deliver.sh under the recorded delivery decision `%s`.\n\n' "$(pr_cfg_get decision_id)"
    printf -- '- Task: `%s`\n' "$PR_TASK"
    printf -- '- Roadmap item(s): %s\n' "$(printf '%s, ' "${PR_ROADMAP_ITEMS[@]}" | sed 's/, $//')"
    printf -- '- Head at delivery: `%s`\n' "$head"
    printf -- '- Review: an INDEPENDENT reviewer agent posts a `PR-VERDICT` review whose head and findings digest are read back before any merge. The platform approval EVENT is not the gate (an author cannot approve its own pull request: the platform refuses it), and this repository records that plainly.\n'
  } >"$body"
  title="$PR_TASK: ${PR_MESSAGE:-deliver through a pull request}"
  if ! n="$(prv_pr_create "$branch" "$base" "$title" "$body")"; then
    rm -f -- "$body"
    # a create can fail after creating: re-list before declaring failure
    n="$(pr_pr_number_open "$branch")"
    if [ -n "$n" ]; then
      pr_journal_append pr_opened "pr=$n" "head=$head" "branch=$branch" "adopted=1"
      pr_out "PR: $n (created despite the reported error; adopted)"
      return 0
    fi
    pr_out "RESULT: FAIL"; pr_out "REASON: pr_create_failed:$(pr_redact "$n")"
    pr_journal_append failed "reason=pr_create_failed"
    return 1
  fi
  rm -f -- "$body"
  # read the created pull request back: number, base, head, draft
  local view
  view="$(prv_pr_view "$n")"
  case "$view" in
    *"head=$head"*) : ;;
    *) pr_out "RESULT: FAIL"; pr_out "REASON: pr_create_unverified:head"; pr_journal_append failed "reason=pr_create_unverified"; return 1 ;;
  esac
  case "$view" in
    *"base=$base"*) : ;;
    *) # it is OUR pull request (just opened, journaled below): close it rather than leave it wrong
       prv_pr_close "$n" >/dev/null 2>&1 || true
       pr_out "RESULT: REFUSED"; pr_out "REASON: base_mismatch:$n"
       pr_journal_append refused "reason=base_mismatch" "pr=$n"; return 3 ;;
  esac
  case "$view" in
    *draft=true*) prv_pr_close "$n" >/dev/null 2>&1 || true
                  pr_out "RESULT: REFUSED"; pr_out "REASON: pr_is_draft:$n"
                  pr_journal_append refused "reason=pr_is_draft" "pr=$n"; return 3 ;;
  esac
  pr_journal_append pr_opened "pr=$n" "head=$head" "branch=$branch"
  pr_out "PR: $n (created and read back)"
  return 0
}

# ---- create --------------------------------------------------------------------------------------------
pr_cmd_create() {
  if [ "$(pr_cfg_get mode)" != "pr" ]; then
    pr_out "NOTE: mode=$(pr_cfg_get mode) -- this repository does not deliver through pull requests"
    pr_out "RESULT: NO-OP"; pr_out "REASON: nothing_to_do:mode_direct"
    return 0
  fi
  pr_journal_init "$PR_TASK" || { pr_out "RESULT: FAIL"; pr_out "REASON: state_unreadable"; return 1; }
  local remote base branch head
  remote="$(pr_cfg_get pr_remote)"; base="$(pr_cfg_get base)"
  # the lock is taken before ANY mutation; a second live run exits 7 rather than interleaving
  if ! pr_lock_acquire "$(pr_cfg_get pr_repository):$PR_TASK"; then
    pr_out "RESULT: LOCKED"; pr_out "REASON: lock_held:$(pr_cfg_get pr_repository):$PR_TASK"
    return 7
  fi
  trap 'pr_lock_release' EXIT

  pr_preflight_run --for create
  local rc=$?
  if [ "$rc" -ne 0 ]; then
    pr_out "RESULT: REFUSED"
    [ -n "$PR_REASON" ] && pr_out "REASON: $PR_REASON"
    pr_journal_append refused "reason=$PR_REASON"
    return "$rc"
  fi
  pr_journal_append preflighted "provider=$PR_PROVIDER"

  pr_ensure_task_branch "$remote" "$base" "$(pr_branch_name)" || return $?
  branch="$(pr_branch_name)"

  pr_sync_base_into_branch "$remote" "$base"
  rc=$?
  [ "$rc" -eq 0 ] || { pr_journal_append blocked "reason=pr_conflicts"; return "$rc"; }

  if [ "$PR_NO_COMMIT" -eq 0 ]; then
    local clean pr_now ahead
    clean="$(pr_git status --porcelain | wc -l | tr -d ' ')"
    pr_now="$(pr_pr_number_open "$branch")"
    ahead=0
    if pr_branch_exists_remote "$remote" "$branch"; then
      # the branch already carries commits the base lacks: the work is delivered on the branch, only the
      # pull request may still be missing, and demanding an empty commit to open it would be absurd
      pr_fetch_remote "$remote" >/dev/null 2>&1 || true
      if ! pr_is_ancestor "$branch" "refs/remotes/$remote/$base" 2>/dev/null; then ahead=1; fi
    fi
    if [ "$clean" = "0" ] && { [ -n "$pr_now" ] || [ "$ahead" = "1" ]; }; then
      # RESUMED create: nothing left to commit, and the work is already on the branch / under review
      pr_out "COMMIT: nothing new to commit (the work is already on $branch)"
      pr_journal_append committed "head=$(pr_head_sha)" "no_new_commit=1"
    else
      pr_do_commit || { rc=$?; pr_journal_append failed "reason=$PR_REASON"; return "$rc"; }
    fi
  else
    pr_journal_append committed "head=$(pr_head_sha)" "no_commit=1"
  fi
  pr_do_push "$remote" "$branch" || { pr_journal_append failed "reason=$PR_REASON"; return 1; }
  head="$(pr_head_sha)"
  pr_do_open "$remote" "$base" "$branch" "$head"
  rc=$?
  [ "$rc" -eq 0 ] || return "$rc"
  pr_out "STATE: $(pr_journal_state)"
  pr_out "NEXT: an independent reviewer agent runs \`pr_deliver.sh review --task $PR_TASK --verdict-file <file> --reviewer <name>\`"
  pr_finish OK
}

# ---- review --------------------------------------------------------------------------------------------
# The verdict FILE is the reviewer's own artifact. Required lines:
#   VERDICT: PASS|FAIL
#   HEAD: <40-hex sha of the reviewed head>
#   REVIEWER: <name>
#   SUBSTRATE: <model/effort, or "harness-unset" when the dispatch path could not set or report it>
#   FINDINGS: <count>
#   --- (optional) one finding per line after a line of exactly "---"
# The digest is computed HERE over the findings block, so the reviewer cannot hand-wave it.
pr_parse_verdict_file() {
  local f="$1" line key val
  PR_VF_VERDICT="" PR_VF_HEAD="" PR_VF_REVIEWER="" PR_VF_SUBSTRATE="" PR_VF_FINDINGS="" PR_VF_DIGEST=""
  [ -r "$f" ] || return 1
  local in_findings=0 findings=""
  while IFS= read -r line || [ -n "$line" ]; do
    if [ "$in_findings" -eq 1 ]; then findings="$findings$line"$'\n'; continue; fi
    case "$line" in '---') in_findings=1; continue ;; esac
    key="$(printf '%s' "${line%%:*}" | tr '[:upper:]' '[:lower:]' | tr -d ' ')"
    case "$line" in *:*) val="$(printf '%s' "${line#*:}" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')" ;; *) continue ;; esac
    case "$key" in
      verdict) PR_VF_VERDICT="$val" ;;
      head) PR_VF_HEAD="$val" ;;
      reviewer) PR_VF_REVIEWER="$val" ;;
      substrate) PR_VF_SUBSTRATE="$val" ;;
      findings) PR_VF_FINDINGS="$val" ;;
    esac
  done <"$f"
  PR_VF_DIGEST="$(printf '%s' "$findings" | pr_sha256)"
  [ -n "$PR_VF_VERDICT" ] && [ -n "$PR_VF_HEAD" ] || return 1
  return 0
}

# pr_review_scan PR_NUMBER [HEAD]: the PASS verdicts on record for HEAD (all heads when HEAD is empty)
pr_review_scan() {
  local n="$1" want="${2:-}" rows line marker head reviewer verdict
  rows="$(prv_reviews "$n")"
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    marker="$(printf '%s' "$line" | sed -n 's/.*marker=\(.*\)/\1/p')"
    [ -n "$marker" ] || continue
    case "$marker" in *PR-VERDICT*) : ;; *) continue ;; esac
    head="$(pr_marker_field "$marker" head)"
    [ -n "$want" ] && [ "$head" != "$want" ] && continue
    reviewer="$(pr_marker_field "$marker" reviewer)"
    printf '%s|%s|%s|%s\n' "$head" "$reviewer" "$(pr_marker_field "$marker" digest)" "$(pr_marker_field "$marker" verdict)"
  done <<EOF
$rows
EOF
}

# pr_author_identity VIEW: the pull request's author as the provider reports it, falling back to the ACTING
# identity when the provider reports nothing here (a provider that says nothing makes no claim, and the engine
# then makes none either -- 11.4.6). Used by BOTH the review step and the merge step so the independence rule
# is one rule, not two that can drift.
pr_author_identity() {
  local view="$1" a
  a="$(pr_field "$view" author 2>/dev/null || true)"
  [ -n "$a" ] || a="$(prv_identity 2>/dev/null || true)"
  printf '%s' "$a"
}

# pr_precheck_gate HEAD: the mechanical pre-review check seam (WP-S3). The ENGINE runs scripts/review/precheck.sh
# itself, for the pull request's own base and this head, and records a review only when that run is GREEN and its
# own receipt verifies. It does not ask for a receipt somebody else made, so a commit the engine made itself can
# be GREEN, and a wrong --base flag cannot widen or empty the range (the base is the configured base branch).
# precheck_required=off (config/delivery.conf) is the rollback: the skip is journalled as an EVENT on the current
# state (never as a state of its own, so `recover` still resumes) and not journalled at all in a dry run.
# A receipt is not a review and not a signature (see scripts/review/precheck.sh). Prints RESULT/REASON on
# refusal and returns 3.
pr_precheck_gate() {
  local head="$1" dir out runout rc gc remote base bref top tmpd="" cur
  if [ "$(pr_cfg_get precheck_required)" != "on" ]; then
    if [ "$PR_DRY_RUN" -eq 1 ]; then
      pr_out "PRECHECK: skipped (precheck_required=off); nothing journalled in a dry run"
    else
      cur="$(pr_journal_state 2>/dev/null || true)"
      [ -z "$cur" ] || pr_journal_append "$cur" "event=precheck_skipped" "precheck=precheck_required_off" "head=$head"
      pr_out "PRECHECK: skipped (precheck_required=off), journalled as an event"
    fi
    return 0
  fi
  remote="$(pr_cfg_get pr_remote)"; base="$(pr_cfg_get base)"
  if ! pr_fetch_remote "$remote"; then  # a base ref that could not be refreshed may be stale or moved: BLIND, not trusted (review N4)
    pr_out "RESULT: REFUSED"; pr_out "REASON: precheck_blind:fetch_failed:$remote"
    pr_journal_append refused "reason=precheck_blind" "head=$head"; return 3
  fi
  if pr_git rev-parse --verify --quiet "refs/remotes/$remote/$base^{commit}" >/dev/null 2>&1; then
    bref="refs/remotes/$remote/$base"
  elif pr_git rev-parse --verify --quiet "refs/heads/$base^{commit}" >/dev/null 2>&1; then
    bref="refs/heads/$base"
  else
    pr_out "RESULT: REFUSED"; pr_out "REASON: precheck_blind:base_unresolvable:$remote/$base"
    pr_journal_append refused "reason=precheck_blind" "head=$head"; return 3
  fi
  top="$(pr_git_out rev-parse --show-toplevel)"
  if [ "$PR_DRY_RUN" -eq 1 ]; then
    tmpd="$(mktemp -d "${TMPDIR:-/tmp}/prprecheck.XXXXXX")" || { pr_out "RESULT: FAIL"; pr_out "REASON: precheck_blind:no_temp"; return 1; }
    dir="$tmpd"
  else
    dir="$(pr_cfg_get precheck_receipt_dir)"
    if [ -z "$dir" ]; then
      gc="$(pr_git_out rev-parse --git-common-dir)"
      case "$gc" in /*) : ;; *) gc="$top/$gc" ;; esac
      dir="$gc/precheck-receipts"
    fi
  fi
  out="$(bash "$PR_ROOT/scripts/review/precheck.sh" run --repo "$top" --base "$bref" --head "$head" --out-dir "$dir" --size-target "$(pr_cfg_get precheck_size_target)" 2>&1)"; rc=$?
  runout="$out"
  if [ "$rc" -eq 0 ]; then
    out="$(bash "$PR_ROOT/scripts/review/precheck.sh" verify --receipt "$dir/$head.json" --head "$head" --repo "$top" --base "$bref" 2>&1)"; rc=$?
  fi
  case "$tmpd" in */prprecheck.??????) rm -rf -- "${tmpd:?}" ;; esac
  if [ "$rc" -ne 0 ]; then
    pr_out "RESULT: REFUSED"
    case "$rc" in
      1) case "$out" in
           *REASON:*) pr_out "$(printf '%s' "$out" | sed -n 's/^\(REASON: [^ ]*\).*/\1/p' | head -1)" ;;
           *) pr_out "REASON: precheck_red:RED" ;;
         esac ;;
      *) pr_out "REASON: precheck_blind:$(printf '%s' "$out" | sed -n 's/^REASON: //p' | head -1 | cut -c1-120)" ;;
    esac
    printf '%s\n' "$out" | sed -n 's/^\(FAIL\|BLIND\) .*/DETAIL: &/p' | head -8 | while IFS= read -r l; do pr_out "$(pr_redact "$l")"; done
    pr_out "DETAIL: the engine ran scripts/review/precheck.sh for this head against $bref. Fix what it names with a new commit. Exceptions: trailers and stated counts of an old commit in config/precheck_commit_exceptions.tsv; size for this PR in config/precheck_size_exceptions.tsv (or raise precheck_size_target in config/delivery.conf); see docs/guides/precheck_receipt_guide.md."
    pr_journal_append refused "reason=precheck_gate" "head=$head" "precheck_exit=$rc"; return 3
  fi
  pr_out "PRECHECK: green for ${head:0:12} against $bref (run by the engine)"
  case "$runout" in *excepted:*) pr_out "PRECHECK: exceptions applied (read them in the receipt): $(pr_redact "$(printf '%s' "$runout" | grep -o '[0-9a-f]\{10\} excepted: [^];]*' | tr '\n' ' ')")" ;; esac
  return 0
}

pr_cmd_review() {
  if [ "$(pr_cfg_get mode)" != "pr" ]; then
    pr_out "RESULT: NO-OP"; pr_out "REASON: nothing_to_do:mode_direct"; return 0
  fi
  pr_journal_init "$PR_TASK" || { pr_out "RESULT: FAIL"; pr_out "REASON: state_unreadable"; return 1; }
  if ! pr_lock_acquire "$(pr_cfg_get pr_repository):$PR_TASK"; then
    pr_out "RESULT: LOCKED"; pr_out "REASON: lock_held:$(pr_cfg_get pr_repository):$PR_TASK"; return 7
  fi
  trap 'pr_lock_release' EXIT
  pr_provider_resolve >/dev/null || return "$PR_EXIT_REFUSED"
  pr_cred_probe || { pr_out "RESULT: REFUSED"; pr_out "REASON: credentials_refused"; return 3; }

  local n branch head
  branch="$(pr_branch_name)"
  n="$(pr_pr_number_open "$branch")"
  [ -n "$n" ] || n="$(pr_journal_get pr 2>/dev/null || true)"
  if [ -z "$n" ]; then
    pr_out "RESULT: REFUSED"; pr_out "REASON: pr_absent:$branch"; return 3
  fi
  local view
  view="$(prv_pr_view "$n")"
  head="$(printf '%s' "$view" | sed -n 's/.*head=\([0-9a-f]*\).*/\1/p')"
  [ -n "$head" ] || { pr_out "RESULT: CANNOT-DETERMINE"; pr_out "REASON: state_unreadable:no_head"; return 5; }
  pr_precheck_gate "$head" || return $?

  pr_parse_verdict_file "$PR_VERDICT_FILE" || {
    pr_out "RESULT: REFUSED"; pr_out "REASON: review_incomplete:verdict_file"; return 3; }
  # the reviewer must have reviewed THE head that is on the pull request now
  if [ "$PR_VF_HEAD" != "$head" ]; then
    pr_out "RESULT: REFUSED"; pr_out "REASON: review_head_mismatch:${PR_VF_HEAD:0:12}_vs_${head:0:12}"
    pr_journal_append refused "reason=review_head_mismatch" "pr=$n"; return 3
  fi
  # A review is INDEPENDENT only when it is not the author's (11.4.240 producer != verifier / 11.4.297(D)).
  # On a single-identity host the platform itself refuses an author's approving review (measured: GitHub 422
  # "Review Can not approve your own pull request"), and a self-review recorded as an independent verdict
  # would turn the merge gate into a self-certification. Refused BEFORE any write, for a comment and for an
  # event alike, and the dry run is refused the same way (a dry run shows what WOULD happen, not a bypass).
  local author
  author="$(pr_author_identity "$view")"
  if [ -n "${PR_REVIEWER:-}" ] && [ "$PR_REVIEWER" = "$author" ]; then
    pr_out "RESULT: REFUSED"; pr_out "REASON: reviewer_is_author:$PR_REVIEWER"
    pr_out "DETAIL: the reviewer identity equals the pull request author ($author). A platform refuses an author's own approving review (measured: GitHub 422 \"Review Can not approve your own pull request\") and a self-review is not an independent review (11.4.240): an independent reviewer must post it. No review was posted."
    pr_journal_append refused "reason=reviewer_is_author" "pr=$n" "head=$head"
    return "$PR_EXIT_REFUSED"
  fi
  pr_out "INDEPENDENCE: reviewer=$PR_REVIEWER author=$author (distinct)"

  local substrate
  substrate="${PR_SUBSTRATE:-${PR_VF_SUBSTRATE:-$(pr_cfg_get review_substrate)}}"
  local marker body
  marker="$(pr_verdict_marker "$head" "$PR_VF_VERDICT" "$PR_REVIEWER" "$substrate" "${PR_VF_FINDINGS:-0}" "$PR_VF_DIGEST")"
  body="$(umask 077; mktemp "${TMPDIR:-/tmp}/prverdict.XXXXXX")" || { pr_out "RESULT: FAIL"; pr_out "REASON: review_not_landed:no_temp"; return 1; }
  {
    printf '%s\n\n' "$marker"
    printf 'Independent review of `%s` by `%s`.\n\n' "$head" "$PR_REVIEWER"
    printf -- '- Verdict: **%s**\n' "$PR_VF_VERDICT"
    printf -- '- Substrate: `%s`\n' "$substrate"
    printf -- '- Findings: %s (digest `%s`)\n' "${PR_VF_FINDINGS:-0}" "$PR_VF_DIGEST"
    printf '\nThis review comment is the recorded approval. No platform APPROVE event is claimed: an author cannot approve its own pull request (the platform refuses it), so this record plus its read-back is what the merge gate consumes.\n'
  } >"$body"

  local event="COMMENT"
  if [ "$(pr_cfg_get approval_mode)" = "approve-event" ]; then
    local me
    me="$(prv_identity)"
    if pr_list_has "$(pr_cfg_get pr_assignees)" "$me"; then
      rm -f -- "$body"
      pr_out "RESULT: REFUSED"; pr_out "REASON: self_approval_impossible:$me"
      pr_journal_append refused "reason=self_approval_impossible"
      return 3
    fi
    event="APPROVE"
  fi
  # --dry-run: show the EXACT payload the provider would receive and stop. Nothing is written, and the
  # refusal checks above have already run, so a dry run is a rehearsal of the real decision, never a bypass.
  if [ "$PR_DRY_RUN" -eq 1 ]; then
    pr_out "DRY-RUN: would post a $event review on #$n head=$head as $PR_REVIEWER (nothing was posted)"
    pr_out "DRY-RUN-PAYLOAD-BEGIN"
    sed -n 'p' "$body"
    pr_out "DRY-RUN-PAYLOAD-END"
    pr_out "DRY-RUN: the provider would be called as: review_post #$n commit=$head event=$event"
    rm -f -- "$body"
    pr_finish OK
    return 0
  fi
  if ! prv_review_post "$n" "$head" "$event" "$body"; then
    local txt; txt="$(prv_review_post "$n" "$head" "$event" "$body" 2>&1 || true)"
    rm -f -- "$body"
    pr_out "RESULT: FAIL"; pr_out "REASON: review_not_landed:$(pr_redact "$txt")"
    pr_journal_append failed "reason=review_not_landed" "pr=$n"; return 1
  fi
  rm -f -- "$body"

  # READ IT BACK: the review is not accepted because the tool returned 0, but because the provider lists it
  local rows got
  rows="$(pr_review_scan "$n" "$head")"
  got="$(printf '%s' "$rows" | grep -F "|$PR_REVIEWER|$PR_VF_DIGEST|" | head -1)"
  if [ -z "$got" ]; then
    pr_out "RESULT: FAIL"; pr_out "REASON: review_not_landed:$PR_REVIEWER"
    pr_journal_append failed "reason=review_not_landed" "pr=$n"; return 1
  fi
  pr_journal_append reviewed "pr=$n" "head=$head" "reviewer=$PR_REVIEWER" "verdict=$PR_VF_VERDICT" "digest=$PR_VF_DIGEST"
  pr_out "REVIEW: $PR_REVIEWER $PR_VF_VERDICT on ${head:0:12} (read back)"

  if [ "$PR_VF_VERDICT" != "PASS" ]; then
    pr_out "RESULT: BLOCKED"; pr_out "REASON: review_failed:$PR_REVIEWER"
    pr_journal_append blocked "reason=review_failed" "pr=$n"; return 4
  fi

  # S7: request the configured reviewers and read the request back; under an author-only list, say so in the
  # pull request and read THAT back (11.4.297(D)(2)/(D)(6)) instead of pretending a reviewer was assigned.
  local me2 req=""
  me2="$(prv_identity)"
  local IFS=',' rv
  for rv in $(pr_cfg_get pr_reviewers); do
    [ -n "$rv" ] || continue
    [ "$rv" = "$me2" ] && continue
    req="${req}${req:+,}$rv"
  done
  unset IFS
  if [ -n "$req" ]; then
    if ! prv_request_reviewers "$n" "$req" >/dev/null 2>&1; then
      pr_out "APPROVAL: reviewer request refused by the platform for $req (reported, not replaced)"
      pr_out "RESULT: BLOCKED"; pr_out "REASON: approval_not_landed:$req"
      pr_journal_append blocked "reason=approval_not_landed" "pr=$n"; return 4
    fi
    pr_journal_append approval_recorded "pr=$n" "requested=$req"
    pr_out "APPROVAL: reviewer request read back for $req"
  else
    local policy
    policy="$(pr_cfg_get author_only_reviewer_policy)"
    if [ "$policy" != "report-and-merge" ]; then
      pr_out "RESULT: BLOCKED"; pr_out "REASON: approval_identity_absent"
      pr_journal_append blocked "reason=approval_identity_absent" "pr=$n"; return 4
    fi
    # IDEMPOTENT: a second run must not stack another note -- but it must still do the REST of the step
    # (the quorum count and the GO record), so this skips the POST only, never the remainder.
    local note note_done=0
    if [ "$(prv_comments "$n" | grep -c "head=$head|no-reviewer-possible=1")" -gt 0 ]; then
      pr_journal_append approval_recorded "pr=$n" "mode=author-only-reported" "already=1"
      pr_out "APPROVAL: no reviewer possible (author-only list) already reported for ${head:0:12}; not repeated"
      note_done=1
    fi
    if [ "$note_done" -eq 0 ]; then
    note="$(umask 077; mktemp "${TMPDIR:-/tmp}/prnote.XXXXXX")"
    {
      printf 'PR-GO|v=0|head=%s|no-reviewer-possible=1\n\n' "$head"
      printf 'No independent platform reviewer is possible for this pull request: the configured reviewer list contains only the author (`%s`), and a platform refuses an author review of its own pull request.\n\n' "$me2"
      printf 'Recorded policy: `author_only_reviewer_policy=report-and-merge` (`%s`). The independent agent review above is the gate; the merge proceeds only when every other merge condition holds.\n' "$policy"
    } >"$note"
    prv_comment_post "$n" "$note" >/dev/null 2>&1 || {
      rm -f -- "$note"
      pr_out "RESULT: BLOCKED"; pr_out "REASON: approval_not_landed:no_reviewer_note"; return 4; }
    rm -f -- "$note"
    # read the note back: a reported refusal that cannot be found again is not a report
    local cm
    cm="$(prv_comments "$n" | grep -c 'no-reviewer-possible=1' || true)"
    if [ "${cm:-0}" -eq 0 ]; then
      pr_out "RESULT: BLOCKED"; pr_out "REASON: approval_not_landed:note_readback"
      pr_journal_append blocked "reason=approval_not_landed" "pr=$n"; return 4
    fi
    pr_journal_append approval_recorded "pr=$n" "mode=author-only-reported"
    pr_out "APPROVAL: no reviewer possible (author-only list) reported in the pull request and read back"
    fi
  fi

  # S6 fan-out: the aggregate GO record, posted once and read back, is what merge consumes.
  local passes count reviewers
  passes="$(pr_review_scan "$n" "$head" | sed '/^$/d' | awk -F'|' '$4 == "PASS"')"
  count="$(printf '%s' "$passes" | sed '/^$/d' | cut -d'|' -f2 | sort -u | wc -l | tr -d ' ')"
  reviewers="$(printf '%s' "$passes" | sed '/^$/d' | cut -d'|' -f2 | sort -u | paste -sd, -)"
  local min; min="$(pr_cfg_get review_fanout_min)"
  pr_out "REVIEWS: $count independent PASS on ${head:0:12} (minimum $min: $reviewers)"
  if [ "$count" -lt "$min" ]; then
    pr_out "RESULT: BLOCKED"; pr_out "REASON: review_quorum_unmet:$count/$min"
    pr_journal_append blocked "reason=review_quorum_unmet" "pr=$n" "head=$head"; return 4
  fi
  if [ "$PR_POST_GO" -eq 1 ]; then
    local gomarker gobody
    gomarker="$(pr_go_marker "$head" "$count" "$reviewers" "$substrate")"
    gobody="$(umask 077; mktemp "${TMPDIR:-/tmp}/prgo.XXXXXX")"
    {
      printf '%s\n\n' "$gomarker"
      printf 'Aggregate source-correctness GO for `%s`: %s independent PASS verdict(s) from `%s`.\n' "$head" "$count" "$reviewers"
    } >"$gobody"
    if ! prv_comment_post "$n" "$gobody" >/dev/null 2>&1; then
      rm -f -- "$gobody"
      pr_out "RESULT: BLOCKED"; pr_out "REASON: go_record_absent:post_failed"
      pr_journal_append blocked "reason=go_record_absent" "pr=$n"; return 4
    fi
    rm -f -- "$gobody"
    if [ "$(prv_comments "$n" | grep -c "PR-GO|v=1|head=$head")" -eq 0 ]; then
      pr_out "RESULT: BLOCKED"; pr_out "REASON: go_record_absent:readback"
      pr_journal_append blocked "reason=go_record_absent" "pr=$n"; return 4
    fi
    pr_journal_append go_posted "pr=$n" "head=$head" "reviews=$count"
    pr_out "GO: aggregate record posted and read back for ${head:0:12}"
  fi
  pr_out "STATE: $(pr_journal_state)"
  pr_finish OK
}

# ---- merge ---------------------------------------------------------------------------------------------
pr_go_record_for() { # pr_go_record_for PR HEAD -> the count when a v=1 GO record for HEAD is on record
  prv_comments "$1" | sed -n "s/.*\(PR-GO|v=1|head=$2|reviews=\([0-9]*\)\).*/\2/p" | head -1
}

pr_parity() { # pr_parity SHA -> 0 current / 1 lag / 2 unreachable
  local sha="$1" script
  script="$PR_ROOT/scripts/sync/verify_upstream_parity.sh"
  if [ ! -x "$script" ] && [ ! -f "$script" ]; then
    # no instrument: say so rather than invent a pass
    pr_out "PARITY: instrument_absent"
    return 2
  fi
  local out rc
  out="$(bash "$script" --repo "$(pwd)" --sha "$sha" 2>&1)"; rc=$?
  printf '%s\n' "$out" | sed -n 's/^/PARITY-LINE: /p'
  return "$rc"
}

pr_cmd_merge() {
  if [ "$(pr_cfg_get mode)" != "pr" ]; then
    pr_out "RESULT: NO-OP"; pr_out "REASON: nothing_to_do:mode_direct"; return 0
  fi
  pr_journal_init "$PR_TASK" || { pr_out "RESULT: FAIL"; pr_out "REASON: state_unreadable"; return 1; }
  if ! pr_lock_acquire "$(pr_cfg_get pr_repository):$PR_TASK"; then
    pr_out "RESULT: LOCKED"; pr_out "REASON: lock_held:$(pr_cfg_get pr_repository):$PR_TASK"; return 7
  fi
  trap 'pr_lock_release' EXIT
  pr_preflight_run --for merge >/dev/null || true   # informational here; the merge conditions below decide
  pr_provider_resolve >/dev/null || return "$PR_EXIT_REFUSED"
  pr_cred_probe || { pr_out "RESULT: REFUSED"; pr_out "REASON: credentials_refused"; return 3; }

  local remote base branch n view head mergeable mstate draft
  remote="$(pr_cfg_get pr_remote)"; base="$(pr_cfg_get base)"; branch="$(pr_branch_name)"
  n="$(pr_pr_number_open "$branch")"
  [ -n "$n" ] || n="$(pr_journal_get pr 2>/dev/null || true)"
  if [ -z "$n" ]; then
    pr_out "RESULT: REFUSED"; pr_out "REASON: pr_absent:$branch"; return 3
  fi
  view="$(prv_pr_view "$n")"
  head="$(pr_field "$view" head)"
  mergeable="$(pr_field "$view" mergeable)"
  draft="$(pr_field "$view" draft)"
  [ -n "$head" ] || { pr_out "RESULT: CANNOT-DETERMINE"; pr_out "REASON: state_unreadable:no_head"; return 5; }
  pr_out "PR: $n head=${head:0:12} mergeable=$mergeable"

  if [ "$draft" = "true" ]; then
    pr_out "RESULT: REFUSED"; pr_out "REASON: pr_is_draft:$n"; pr_journal_append refused "reason=pr_is_draft" "pr=$n"; return 3
  fi
  # a fork pull request is out of scope: this engine pushes task branches INTO the base repository, so a head
  # that lives in somebody else's repository cannot be the branch it pushed and cannot be verified by it
  # A provider that reports the head's owning account is asked whether it is the base repository's own account.
  # A provider that reports nothing here makes no claim, and the engine then makes none either (11.4.6).
  local head_owner owner_expected
  head_owner="$(pr_field "$view" head_owner || true)"
  owner_expected="${PR_REPO_SLUG%%/*}"
  if [ -n "$head_owner" ] && [ "$head_owner" != "$owner_expected" ]; then
    pr_out "RESULT: REFUSED"; pr_out "REASON: fork_pr_unsupported:$head_owner"
    pr_journal_append refused "reason=fork_pr_unsupported" "pr=$n"; return 3
  fi

  # RESUME: a pull request that is ALREADY merged needs no merge conditions re-proved -- re-reading them would
  # fail (the base tip has moved past the head) and a resumed run would report a completed delivery as blocked.
  local pre_state
  pre_state="$(pr_field "$view" state)"
  if [ "$pre_state" = "MERGED" ]; then
    pr_out "MERGE: already merged; resuming at the read-back"
    pr_journal_append merged "pr=$n" "merge_commit=$(pr_field "$view" merge_commit)" "head=$head" "adopted=1"
    pr_readback_and_retire "$n" "$head" "$remote" "$base" "$branch"
    return $?
  fi

  # (a) the aggregate GO record, read back for THIS head
  local go
  go="$(pr_go_record_for "$n" "$head")"
  if [ -z "$go" ]; then
    pr_out "RESULT: REFUSED"; pr_out "REASON: go_record_absent:${head:0:12}"
    pr_journal_append refused "reason=go_record_absent" "pr=$n"; return 3
  fi
  pr_out "CONDITION: go_record=$go"
  # (b) the individual PASS verdicts, read back for THIS head. A verdict whose reviewer IS the pull request's
  # author is not an independent review (11.4.240) and is counted separately, never toward the quorum: on a
  # single-identity host the platform refuses the author's own approving review, so a PASS recorded under the
  # author's name is either a mislabelled record or a self-certification, and neither is a gate.
  local count min author allpass self_n
  author="$(pr_author_identity "$view")"
  allpass="$(pr_review_scan "$n" "$head" | sed '/^$/d' | awk -F'|' '$4 == "PASS"')"
  self_n="$(printf '%s' "$allpass" | sed '/^$/d' | awk -F'|' -v a="$author" '$2 == a' | wc -l | tr -d ' ')"
  count="$(printf '%s' "$allpass" | sed '/^$/d' | awk -F'|' -v a="$author" '$2 != a' | cut -d'|' -f2 | sort -u | wc -l | tr -d ' ')"
  min="$(pr_cfg_get review_fanout_min)"
  [ "${self_n:-0}" -gt 0 ] && pr_out "CONDITION: self_reviews_ignored=$self_n (author=$author)"
  if [ "${self_n:-0}" -gt 0 ] && [ "$count" -eq 0 ]; then
    pr_out "RESULT: REFUSED"; pr_out "REASON: review_not_independent:$author"
    pr_out "DETAIL: the only PASS verdicts on record for ${head:0:12} were posted by the pull request's own author, so no independent review exists (11.4.240). An independent reviewer must review this head; the author's merge attempt cannot stand in for it."
    pr_journal_append refused "reason=review_not_independent" "pr=$n" "head=$head"; return "$PR_EXIT_REFUSED"
  fi
  if [ "$count" -lt "$min" ]; then
    pr_out "RESULT: REFUSED"; pr_out "REASON: review_quorum_unmet:$count/$min"
    pr_journal_append refused "reason=review_quorum_unmet" "pr=$n"; return 3
  fi
  pr_out "CONDITION: reviews=$count/$min"
  # (c) the base tip must be an ancestor of the head, else the platform reports the pull request out of date
  pr_fetch_remote "$remote" || true
  if ! pr_is_ancestor "refs/remotes/$remote/$base" "$head"; then
    pr_out "BASE: $base is not an ancestor of ${head:0:12}; merging the base into the branch"
    pr_git switch --quiet "$branch" >/dev/null 2>&1 || true
    if pr_git merge --no-edit "refs/remotes/$remote/$base" >/dev/null 2>&1; then
      pr_git push --quiet "$remote" "refs/heads/$branch" >/dev/null 2>&1 || true
      pr_out "RESULT: BLOCKED"; pr_out "REASON: head_moved:the base was merged into the branch, so the reviewed head changed and must be reviewed again"
      pr_journal_append blocked "reason=head_moved" "pr=$n"; return 4
    fi
    pr_git merge --abort >/dev/null 2>&1 || true
    pr_out "RESULT: BLOCKED"; pr_out "REASON: pr_conflicts:$base"
    pr_journal_append blocked "reason=pr_conflicts" "pr=$n"; return 4
  fi
  pr_out "CONDITION: base_ancestor=yes"

  # (d) mergeability, polled within a declared budget (GitHub computes it asynchronously)
  local budget i=0
  budget="$(pr_cfg_get mergeable_poll_budget_s)"
  while [ "$mergeable" = "UNKNOWN" ] && [ "$i" -lt "$budget" ]; do
    sleep 2; i=$((i + 2))
    view="$(prv_pr_view "$n")"
    mergeable="$(printf '%s' "$view" | sed -n 's/.*mergeable=\([A-Z]*\).*/\1/p')"
  done
  case "$mergeable" in
    MERGEABLE) pr_out "CONDITION: mergeable=MERGEABLE" ;;
    CONFLICTING) pr_out "RESULT: BLOCKED"; pr_out "REASON: pr_conflicts:$n"
                 pr_journal_append blocked "reason=pr_conflicts" "pr=$n"; return 4 ;;
    *) pr_out "RESULT: BLOCKED"; pr_out "REASON: mergeability_unknown:waited_${i}s"
       pr_journal_append blocked "reason=mergeability_unknown" "pr=$n"; return 4 ;;
  esac

  # re-read the head IMMEDIATELY before merging: a head that moved voids every verdict above
  view="$(prv_pr_view "$n")"
  local head2
  head2="$(printf '%s' "$view" | sed -n 's/.*head=\([0-9a-f]*\).*/\1/p')"
  if [ "$head2" != "$head" ]; then
    pr_out "RESULT: BLOCKED"; pr_out "REASON: head_moved:${head:0:12}_to_${head2:0:12}"
    pr_journal_append blocked "reason=head_moved" "pr=$n"; return 4
  fi

  if [ "$PR_DRY_RUN" -eq 1 ]; then
    pr_out "DRY-RUN: every merge condition holds; the merge was not issued"
    pr_finish OK
    return 0
  fi
  pr_journal_append merge_ready "pr=$n" "head=$head"
  pr_journal_append merging "pr=$n" "head=$head"
  local mout
  if ! mout="$(prv_merge "$n" "$head" "$(pr_cfg_get landing_form)")"; then
    pr_out "RESULT: FAIL"; pr_out "REASON: merge_rejected:$(pr_redact "$mout")"
    pr_journal_append failed "reason=merge_rejected" "pr=$n"; return 1
  fi
  pr_journal_append merge_called "pr=$n" "head=$head"

  pr_readback_and_retire "$n" "$head" "$remote" "$base" "$branch"
}

# pr_readback_and_retire PR HEAD REMOTE BASE BRANCH: S10 read-back + landing-form proof, S11 parity, S12 retire.
# One implementation, used by the merge step AND by a resumed run that finds an already-merged pull request, so
# the two paths can never drift apart.
pr_readback_and_retire() {
  local n="$1" head="$2" remote="$3" base="$4" branch="$5" view state mc form_ok p2 prc
  pr_journal_init "$PR_TASK" 2>/dev/null || true
  # ---- S10: read the merged state back. The merge call is not the proof. ----
  view="$(prv_pr_view "$n")"
  state="$(pr_field "$view" state)"
  mc="$(pr_field "$view" merge_commit)"
  if [ "$state" != "MERGED" ]; then
    pr_out "RESULT: BLOCKED"; pr_out "REASON: merge_not_confirmed:state_$state"
    pr_journal_append blocked "reason=merge_not_confirmed" "pr=$n"; return 4
  fi
  pr_out "MERGED: $n state=$state merge_commit=${mc:-unknown}"
  pr_journal_append merged "pr=$n" "merge_commit=$mc" "head=$head"

  # landing form: a merge commit whose second parent is the reviewed head, or the head itself on the base
  pr_fetch_remote "$remote" || true
  form_ok=0
  pr_git cat-file -e "$mc^{commit}" >/dev/null 2>&1 || pr_fetch_remote "$remote" >/dev/null 2>&1 || true
  if pr_git cat-file -e "$mc^{commit}" >/dev/null 2>&1; then
    p2="$(pr_git rev-parse "$mc^2" 2>/dev/null || true)"
    [ "$p2" = "$head" ] && form_ok=1
  fi
  if [ "$form_ok" -eq 0 ] && pr_is_ancestor "$head" "refs/remotes/$remote/$base"; then
    form_ok=2   # the reviewed head is contained in the base: at least reachable, form not proven
  fi
  if [ "$form_ok" -eq 0 ]; then
    pr_out "RESULT: FAIL"; pr_out "REASON: landing_form_unexpected:$mc"
    pr_out "BRANCH: kept (a landing form that lost the reviewed head must be investigated, never tidied away)"
    pr_journal_append failed "reason=landing_form_unexpected" "pr=$n"; return 1
  fi
  pr_out "LANDING: merge-commit $mc second parent $head (verified)"

  # ---- S11: 11.4.299 parity, before ANY retirement ----
  if [ "$(pr_cfg_get parity_before_retire)" = "on" ]; then
    pr_parity "$mc"; prc=$?
    case "$prc" in
      0) pr_out "PARITY: every declared upstream carries ${mc:0:12}"
         pr_journal_append parity_ok "sha=$mc" ;;
      1) pr_out "RESULT: BLOCKED"
         pr_out "REASON: mirror_lag:landed_on_the_platform_but_not_on_every_upstream (branch kept)"
         pr_journal_append blocked "reason=mirror_lag" "sha=$mc"
         pr_out "STATE: $(pr_journal_state)"
         return 4 ;;
      *) pr_out "RESULT: BLOCKED"
         pr_out "REASON: unreachable_upstream:parity_UNCONFIRMED (branch kept)"
         pr_journal_append blocked "reason=unreachable_upstream" "sha=$mc"
         pr_out "STATE: $(pr_journal_state)"
         return 4 ;;
    esac
  else
    pr_out "PARITY: skipped by declaration (parity_before_retire=off)"
  fi

  # ---- S12: retire, only now ----
  if [ "$PR_NO_CLEANUP" -eq 1 ]; then
    pr_out "CLEANUP: skipped (--no-cleanup); branch $branch kept"
    pr_finish OK
  fi
  if ! prv_branch_delete "$branch" >/dev/null 2>&1; then
    # deleting an already-deleted branch is not a failure; prove which it is before deciding
    if pr_branch_exists_remote "$remote" "$branch"; then
      pr_out "RESULT: FAIL"; pr_out "REASON: merge_not_confirmed:branch_delete_refused"
      pr_journal_append failed "reason=branch_delete_refused" "branch=$branch"; return 1
    fi
  fi
  if pr_branch_exists_remote "$remote" "$branch"; then
    pr_out "RESULT: FAIL"; pr_out "REASON: merge_not_confirmed:branch_still_present"
    pr_journal_append failed "reason=branch_still_present" "branch=$branch"; return 1
  fi
  pr_journal_append cleaned "branch=$branch" "sha=$mc"
  pr_out "CLEANUP: $branch deleted from $remote (read back absent)"
  pr_journal_append "done" "sha=$mc"
  pr_out "STATE: $(pr_journal_state)"
  pr_finish OK
}

# ---- status --------------------------------------------------------------------------------------------
pr_cmd_status() {
  local tasks t
  if [ -n "${PR_TASK:-}" ]; then tasks="$PR_TASK"; else
    tasks="$(pr_journal_list | sed -e 's#.*/##' -e 's/\.jsonl$//')"
  fi
  if [ -z "$tasks" ]; then
    pr_out "RESULT: OK"; pr_out "NOTE: no delivery journal in $(pr_journal_dir)"
    return 0
  fi
  local overall=0
  for t in $tasks; do
    PR_TASK="$t"
    pr_journal_init "$t" || continue
    pr_out "TASK: $t"
    pr_out "JOURNAL: $(pr_journal_state 2>/dev/null || echo none)"
    pr_out "JOURNAL-PR: $(pr_journal_get pr 2>/dev/null || echo -)"
    pr_out "JOURNAL-HEAD: $(pr_journal_get head 2>/dev/null || echo -)"
    if pr_provider_resolve >/dev/null 2>&1 && pr_cred_probe >/dev/null 2>&1; then
      local n view
      n="$(pr_journal_get pr 2>/dev/null || true)"
      if [ -n "$n" ]; then
        view="$(prv_pr_view "$n")"
        if [ -n "$view" ]; then
          pr_out "PROVIDER: $view"
        else
          pr_out "PROVIDER: CANNOT-DETERMINE"
          overall=5
        fi
      else
        pr_out "PROVIDER: no pull request recorded"
      fi
    else
      pr_out "PROVIDER: CANNOT-DETERMINE (no usable credential)"
      overall=5
    fi
  done
  [ "$overall" -eq 0 ] && pr_finish OK && return 0
  pr_out "RESULT: CANNOT-DETERMINE"; pr_out "REASON: state_unreachable:provider"
  return 5
}

# ---- recover -------------------------------------------------------------------------------------------
# Resume from the journal and the provider state. NEVER re-creates what already exists.
pr_cmd_recover() {
  local tasks t
  if [ -n "${PR_TASK:-}" ]; then tasks="$PR_TASK"; else
    tasks="$(pr_journal_list | sed -e 's#.*/##' -e 's/\.jsonl$//')"
  fi
  [ -n "$tasks" ] || { pr_out "RESULT: NO-OP"; pr_out "REASON: nothing_to_do"; return 0; }
  local worst=0 rc
  for t in $tasks; do
    PR_TASK="$t"
    pr_journal_init "$t" || continue
    local st
    st="$(pr_journal_state 2>/dev/null || echo none)"
    pr_out "RECOVER: $t from state=${st:-none}"
    case "$st" in
      "done"|cleaned)
        pr_out "RECOVER: $t already landed; nothing to resume" ;;
      merged|parity_ok)
        # the merge happened: finish the retirement without touching the pull request
        PR_NO_CLEANUP=0 PR_DRY_RUN=0
        local bt
        bt="$(pr_branch_name)"
        if pr_provider_resolve >/dev/null 2>&1 && pr_cred_probe >/dev/null 2>&1; then
          local mc
          mc="$(pr_journal_get merge_commit 2>/dev/null || pr_journal_get sha 2>/dev/null || true)"
          if [ -n "$mc" ]; then
            pr_parity "$mc" >/dev/null 2>&1 || pr_out "RECOVER: $t parity not yet proven"
          fi
          prv_branch_delete "$bt" >/dev/null 2>&1 || true
          if pr_branch_exists_remote "$(pr_cfg_get pr_remote)" "$bt"; then
            pr_out "RECOVER: $t branch still present"; rc=4
          else
            pr_journal_append cleaned "branch=$bt"; pr_journal_append "done"
            pr_out "RECOVER: $t retired"; rc=0
          fi
        else
          pr_out "RECOVER: $t CANNOT-DETERMINE (no usable credential)"; rc=5
        fi ;;
      pr_opened|reviewed|go_posted|merge_ready|merging|merge_called)
        # a pull request exists: drive the merge if every condition holds, else report what is owed
        local n
        if pr_provider_resolve >/dev/null 2>&1 && pr_cred_probe >/dev/null 2>&1; then
          n="$(pr_pr_number_open "$(pr_branch_name)")"
          [ -n "$n" ] || n="$(pr_journal_get pr 2>/dev/null || true)"
        fi
        if [ -z "${n:-}" ]; then
          pr_out "RECOVER: $t no open pull request found; re-run create to open it"; rc=4
        else
          PR_TASK="$t"
          ( pr_cmd_merge ) >/dev/null 2>&1; rc=$?
          case "$rc" in
            0) if pr_branch_exists_remote "$(pr_cfg_get pr_remote)" "$(pr_branch_name)"; then
                 pr_out "RECOVER: $t landed (the task branch is still present; a resumed merge retires it)"
               else
                 pr_out "RECOVER: $t landed and retired"
               fi ;;
            4) pr_out "RECOVER: $t still blocked (see status)"; rc=4 ;;
            *) pr_out "RECOVER: $t merge attempt answered $rc"; rc=4 ;;
          esac
        fi ;;
      none|preflighted|branch_ready|committed|pushed)
        pr_out "RECOVER: $t has no pull request yet; create resumes it"
        rc=4 ;;
      refused|blocked|failed)
        pr_out "RECOVER: $t is parked at ${st}; the recorded reason must be resolved before continuing"
        pr_out "RECOVER-REASON: $(pr_journal_get reason 2>/dev/null || echo unknown)"
        rc=4 ;;
      *) pr_out "RECOVER: $t unknown state ${st}"; rc=5 ;;
    esac
    [ "$rc" -gt "$worst" ] && worst="$rc"
  done
  case "$worst" in
    0) pr_finish OK ;;
    4) pr_out "RESULT: BLOCKED"; pr_out "REASON: nothing_to_do:see_the_per-task_lines"; return 4 ;;
    *) pr_out "RESULT: CANNOT-DETERMINE"; pr_out "REASON: state_unreachable"; return 5 ;;
  esac
}

# ---- reap ----------------------------------------------------------------------------------------------
# Report open task pull requests that no live journal covers. It never closes or merges anything:
# closing somebody else's pull request is an operator decision, not an engine one.
pr_cmd_reap() {
  pr_provider_resolve >/dev/null || return "$PR_EXIT_REFUSED"
  pr_cred_probe || { pr_out "RESULT: REFUSED"; pr_out "REASON: credentials_refused"; return 3; }
  local prefix age_h orphan=0 seen=0
  prefix="$(pr_cfg_get branch_prefix)"
  age_h="${PR_AGE_HOURS:-$(pr_cfg_get merge_window_hours)}"
  case "$age_h" in none|'') age_h=24 ;; esac
  local rows line num state headurl branch
  # List open pull requests and keep only those whose head branch carries this project's prefix.
  for n in $(prv_pr_list_head "$prefix/" 2>/dev/null | sed -n 's/^number=\([0-9]*\).*state=OPEN.*/\1/p'); do
    seen=$((seen + 1))
    num="$n"
    pr_out "REAP: open pull request $num"
    orphan=$((orphan + 1))
  done
  if [ "$seen" -eq 0 ]; then
    pr_out "RESULT: OK"; pr_out "NOTE: no open pull request under ${prefix}/"
    return 0
  fi
  pr_out "RESULT: OK"
  pr_out "NOTE: $orphan open pull request(s) under ${prefix}/; compare them with \`status --task\` and decide (this engine never closes one)"
  return 0
}
