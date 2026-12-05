# shellcheck shell=bash
# shellcheck disable=SC2034  # sourced: the PR_* it sets are read by provider.sh/preflight.sh/steps.sh
# scripts/pr/lib/provider_github.sh -- the GitHub adapter of the delivery engine (sourced by provider.sh).
#
# Purpose
#   Implement the provider-neutral verb surface of lib/provider.sh over the `gh` CLI. GitHub is the one
#   provider whose full lifecycle was MEASURED on this host (create a pull request, review it, merge it, delete
#   the branch all answered successfully; an author self-approval answers 422 by platform policy).
#
# Inputs
#   PR_REPO_SLUG, PR_CRED_NAME, PR_CRED_KIND (set by lib/provider.sh), PR_GH_BIN (default: gh)
#   PR_API_BASE is not used: gh owns the endpoint and the authentication.
#
# Outputs
#   One line per record, `key=value` pairs separated by single spaces, so the caller parses with sed/awk and
#   never needs a JSON parser. Bodies are reduced to their single-line `PR-*` marker, which is what makes a
#   read-back verification possible in pure shell.
#
# Side-effects
#   Read verbs: provider GETs only. Write verbs: the named mutation, and nothing else. Every write verb
#   prints the provider's OWN error text on failure and returns 1, so a refusal can quote it (11.4.6).
#
# Cross-references
#   lib/provider.sh (the verb contract), docs/scripts/pr_deliver.md, 11.4.297(D)(1)-(6), 11.4.201.
#
# Classification: universal (11.4.17) -- no account name; the repository comes from the declaration.

# _pr_gh_write ARGS...: a mutating call; on failure prints the provider's stderr and returns 1
_pr_gh_write() {
  local outf errf rc
  outf="$(mktemp "${TMPDIR:-/tmp}/prghout.XXXXXX")" || { printf 'pr: cannot capture stdout'; return 1; }
  errf="$(mktemp "${TMPDIR:-/tmp}/prgherr.XXXXXX")" || { rm -f "$outf"; printf 'pr: cannot capture stderr'; return 1; }
  if [ "${PR_CRED_KIND:-}" = "keyring" ]; then
    env -u GITHUB_TOKEN -u GH_TOKEN -u GITHUB_TOKEN_PR_WRITE "$PR_GH_BIN" "$@" >"$outf" 2>"$errf"
  elif [ -n "${PR_CRED_NAME:-}" ]; then
    env -u GITHUB_TOKEN -u GH_TOKEN -u GITHUB_TOKEN_PR_WRITE "$PR_CRED_NAME=$(pr_cred_value "$PR_CRED_NAME")" \
      "$PR_GH_BIN" "$@" >"$outf" 2>"$errf"
  else
    "$PR_GH_BIN" "$@" >"$outf" 2>"$errf"
  fi
  rc=$?
  if [ "$rc" -eq 0 ]; then rm -f "$outf" "$errf"; return 0; fi
  local msg
  msg="$(cat "$errf" 2>/dev/null)"
  [ -n "$msg" ] || msg="$(cat "$outf" 2>/dev/null)"
  rm -f "$outf" "$errf"
  # ONE invocation, its own stderr: a mutating call is never re-issued to fetch its error text
  printf '%s' "$(printf '%s' "$msg" | tr '\n' ' ' | cut -c1-400)"
  return 1
}

prv_github_identity() { _pr_gh_api api user --jq '.login'; }

prv_github_repo_probe() {
  _pr_gh_api api "repos/$PR_REPO_SLUG" --jq \
    '"archived=\(.archived) default_branch=\(.default_branch) allow_merge_commit=\(.allow_merge_commit) allow_squash_merge=\(.allow_squash_merge) allow_rebase_merge=\(.allow_rebase_merge) delete_branch_on_merge=\(.delete_branch_on_merge) push=\(.permissions.push) admin=\(.permissions.admin)"'
}

# prv_github_rules BASE: the EFFECTIVE rules of BASE.
#   The legacy `/branches/{b}/protection` endpoint answers 404 "Branch not protected" on a repository whose
#   protection lives in a RULESET (measured on this organisation), so reading only that endpoint would report
#   "unprotected" for a protected branch -- a false pass. `/rules/branches/{b}` returns the effective set
#   including organisation rulesets, so it is read FIRST and the classic endpoint only as a fallback for a
#   server too old to have the rules API.
prv_github_rules() {
  local base="$1" out
  out="$(_pr_gh_api api "repos/$PR_REPO_SLUG/rules/branches/$base" --jq \
    '.[] | "rule=\(.type) approvals=\(.parameters.required_approving_review_count // 0) contexts=\((.parameters.required_status_checks // []) | map(.context) | join(","))"' 2>/dev/null)"
  if [ -n "$out" ]; then printf '%s' "$out"; return 0; fi
  # fallback: classic protection, translated into the same line shape
  out="$(_pr_gh_api api "repos/$PR_REPO_SLUG/branches/$base/protection" --jq \
    '"rule=pull_request approvals=\(.required_pull_request_reviews.required_approving_review_count // 0) contexts=\((.required_status_checks.contexts // []) | join(","))"' 2>/dev/null)"
  if [ -n "$out" ]; then printf '%s' "$out"; return 0; fi
  printf 'rule=none approvals=0 contexts='
  return 0
}

prv_github_pr_list_head() {
  _pr_gh_api pr list -R "$PR_REPO_SLUG" --head "$1" --state all \
    --json number,state,headRefOid,baseRefName,isDraft,url --jq \
    '.[] | "number=\(.number) state=\(.state) head=\(.headRefOid) base=\(.baseRefName) draft=\(.isDraft) url=\(.url)"'
}

prv_github_pr_view() {
  _pr_gh_api pr view "$1" -R "$PR_REPO_SLUG" \
    --json number,state,headRefOid,baseRefName,isDraft,mergeable,mergeStateStatus,mergeCommit,url,headRepositoryOwner,author --jq \
    '"number=\(.number) state=\(.state) head=\(.headRefOid) base=\(.baseRefName) draft=\(.isDraft) mergeable=\(.mergeable) merge_state=\(.mergeStateStatus) merge_commit=\(.mergeCommit.oid // "") url=\(.url) head_owner=\(.headRepositoryOwner.login // "") author=\(.author.login // "")"'
}

# prv_github_pr_create HEAD BASE TITLE BODY_FILE -> the created pull request number on stdout
prv_github_pr_create() {
  local head="$1" base="$2" title="$3" body="$4" url num
  url="$(_pr_gh_api pr create -R "$PR_REPO_SLUG" --head "$head" --base "$base" \
          --title "$title" --body-file "$body" 2>/dev/null)" || {
    local err; err="$(_pr_gh_err pr create -R "$PR_REPO_SLUG" --head "$head" --base "$base" --title "$title" --body "see body")"
    printf '%s' "$(printf '%s' "$err" | tr '\n' ' ' | cut -c1-400)"
    return 1
  }
  num="$(printf '%s' "$url" | sed -n 's#.*/pull/\([0-9][0-9]*\).*#\1#p' | tail -1)"
  if [ -z "$num" ]; then
    printf 'pr: create answered without a pull request URL: %s' "$(printf '%s' "$url" | tr '\n' ' ' | cut -c1-200)"
    return 1
  fi
  printf '%s' "$num"
}

# prv_github_reviews N: id/state/commit/user plus the verdict marker this engine reads back
prv_github_reviews() {
  _pr_gh_api api "repos/$PR_REPO_SLUG/pulls/$1/reviews" --paginate --jq \
    '.[] | "id=\(.id) state=\(.state) commit=\(.commit_id // "") user=\(.user.login // "") verdict=\(if (.body // "" | contains("VERDICT: PASS")) then "PASS" elif (.body // "" | contains("VERDICT: FAIL")) then "FAIL" else "-" end)"'
}

# prv_github_review_post N COMMIT EVENT BODY_FILE
prv_github_review_post() {
  local n="$1" commit="$2" event="$3" body="$4"
  _pr_gh_write api -X POST "repos/$PR_REPO_SLUG/pulls/$n/reviews" \
    -f "commit_id=$commit" -f "event=$event" -F "body=@$body"
}

# prv_github_comments N: only the single-line markers, so a read-back stays line-parseable
prv_github_comments() {
  _pr_gh_api api "repos/$PR_REPO_SLUG/issues/$1/comments" --paginate --jq \
    '.[] | "id=\(.id) marker=\((.body // "" | split("\n") | map(select(startswith("PR-VERDICT") or startswith("PR-GO"))) | join(" ;; ")))"'
}

prv_github_comment_post() {
  local n="$1" body="$2"
  _pr_gh_write api -X POST "repos/$PR_REPO_SLUG/issues/$n/comments" -F "body=@$body"
}

# prv_github_merge N HEAD METHOD: the head pin is --match-head-commit, so a head that moved between the
# read-back and the merge is refused BY THE PLATFORM, not by our own timing (11.4.297(C)(2)(d)).
# Method: only merge-commit is offered. `gh pr merge` has no fast-forward mode and this platform's settings
# allow merge_commit; a squash or rebase would violate 11.4.297(A.3) (the landing form must keep the reviewed
# head reachable), so those are refused here rather than requested and silently accepted.
prv_github_merge() {
  local n="$1" head="$2" method="$3"
  case "$method" in
    merge-commit) : ;;
    *)
      printf 'landing_form %s is not offered by this provider: only a merge commit keeps the reviewed head reachable' "$method"
      return 1 ;;
  esac
  _pr_gh_write pr merge "$n" -R "$PR_REPO_SLUG" --merge --match-head-commit "$head"
}

prv_github_branch_delete() {
  _pr_gh_write api -X DELETE "repos/$PR_REPO_SLUG/git/refs/heads/$1"
}

prv_github_pr_close() {
  _pr_gh_write pr close "$1" -R "$PR_REPO_SLUG"
}

prv_github_assign() {
  local n="$1" list="$2" a args=()
  local IFS=','
  for a in $list; do [ -n "$a" ] && args+=("--add-assignee" "$a"); done
  unset IFS
  [ "${#args[@]}" -gt 0 ] || return 0
  _pr_gh_write pr edit "$n" -R "$PR_REPO_SLUG" "${args[@]}"
}

prv_github_request_reviewers() {
  local n="$1" list="$2" a args=()
  local IFS=','
  for a in $list; do [ -n "$a" ] && args+=("--add-reviewer" "$a"); done
  unset IFS
  [ "${#args[@]}" -gt 0 ] || return 0
  _pr_gh_write pr edit "$n" -R "$PR_REPO_SLUG" "${args[@]}"
}
