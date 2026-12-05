# shellcheck shell=bash
# shellcheck disable=SC2034  # sourced: the PR_* it sets are read by provider.sh/preflight.sh/steps.sh
# scripts/pr/lib/provider_rest.sh -- the GitLab and Gitea adapters of the delivery engine.
#
# Purpose
#   Implement the provider-neutral verb surface of lib/provider.sh over the REST APIs, because on this host the
#   GitLab CLI is UNUSABLE (measured: /snap/bin/glab answers "cannot create temporary directory for the root file
#   system" before it parses any argument) while the REST API with a token works. Gitea covers Codeberg and any
#   self-hosted Gitea/Forgejo.
#
# Inputs
#   PR_API_BASE, PR_REPO_SLUG, PR_CRED_NAME (set by lib/provider.sh), PR_CURL_BIN (default: curl)
#   the token VALUE is read by name and handed to curl through a 0600 config file -- never an argv, never the
#   child environment, never the output (lib/provider.sh pr_rest_call).
#   jq is required: it parses the JSON responses. A missing jq is reported as pr_tool_absent:jq by preflight.
#
# Outputs
#   The same `key=value ...` one-line-per-record shape as the GitHub adapter, so no caller learns a provider name.
#
# Side-effects
#   Read verbs: GETs. Write verbs: the named mutation. Every write prints the provider's own error text on
#   failure and returns 1.
#
# HONEST BOUNDARY (11.4.6)
#   Measured on this host (capability report of 2026-12-04): the GitLab token carries `api`, the account is
#   Owner (access_level 50) against a required Maintainer (40), `approvals_before_merge` is 0, and
#   `remove_source_branch_after_merge` is true on both GitLab projects. NO merge request was ever merged there
#   (none exists), so GitLab MERGE is UNCONFIRMED-live. Codeberg/m3w answered repo, permission and branch
#   protection GETs, but no pull request was created or merged, so the Gitea WRITE verbs are UNCONFIRMED-live
#   too. The hermetic suites prove how this code DECIDES on given answers; they never prove these APIs.
#   Gitea's merge endpoint accepts no head pin, so the engine re-reads the head immediately before the call and
#   re-verifies after it (see steps.sh S9/S10) -- a narrower guarantee than GitHub's --match-head-commit,
#   recorded rather than glossed over.
#
# Cross-references
#   lib/provider.sh, lib/provider_github.sh, docs/guides/supported_git_providers.md,
#   docs/guides/pr_delivery_engine_guide.md (the provider matrix and the UNCONFIRMED list), 11.4.6, 11.4.201.
#
# Classification: universal (11.4.17).

# _pr_jq FILTER  (reads JSON on stdin) -- a missing jq is a refusal, never a silent empty answer
_pr_jq() {
  if ! command -v jq >/dev/null 2>&1; then
    pr_say "provider: jq is required for a REST provider and is not installed"
    return 1
  fi
  jq "$@"
}

_pr_urlenc() { printf '%s' "$1" | sed -e 's#/#%2F#g'; }

# pr_rest_body TMPVAR JSON: write JSON to a bounded temp file, name it in TMPVAR (no quoting risk in an argv)
_pr_rest_body() {
  local __v="$1" json="$2" f
  f="$(umask 077; mktemp "${TMPDIR:-/tmp}/prbody.XXXXXX")" || return 1
  printf '%s' "$json" >"$f"
  eval "$__v=\$f"
}

# pr_rest_write METHOD PATH JSON -> prints the provider's answer on success, the provider's error text on failure
pr_rest_write() {
  local method="$1" path="$2" json="$3" body="" out
  if [ -n "$json" ]; then _pr_rest_body body "$json" || return 1; fi
  if out="$(pr_rest_call "$method" "$path" "$body")"; then
    [ -n "$body" ] && rm -f -- "$body"
    printf '%s' "$out"
    return 0
  fi
  [ -n "$body" ] && rm -f -- "$body"
  printf '%s' "$out"
  return 1
}

# ================================ GitLab ================================================================
prv_gitlab_pid() { _pr_urlenc "$PR_REPO_SLUG"; }

prv_gitlab_identity() {
  pr_rest_call GET /user | _pr_jq -r '.username // ""'
}

prv_gitlab_repo_probe() {
  local pid; pid="$(prv_gitlab_pid)"
  pr_rest_call GET "/projects/$pid" | _pr_jq -r '
    "archived=\(.archived // false) default_branch=\(.default_branch // "") " +
    "allow_merge_commit=\((.merge_method // "merge") == "merge") " +
    "allow_squash_merge=\((.merge_method // "merge") == "squash") " +
    "allow_rebase_merge=\((.merge_method // "merge") == "rebase_merge") " +
    "delete_branch_on_merge=\(.remove_source_branch_after_merge // false) " +
    "push=true admin=\(((.permissions.project_access.access_level // .permissions.group_access.access_level // 0) >= 40))"'
}

prv_gitlab_rules() {
  local pid; pid="$(prv_gitlab_pid)"
  local appr prot
  appr="$(pr_rest_call GET "/projects/$pid/approvals" 2>/dev/null | _pr_jq -r '.approvals_before_merge // 0' 2>/dev/null)"
  [ -n "$appr" ] || appr=0
  printf 'rule=pull_request approvals=%s contexts=' "$appr"
  prot="$(pr_rest_call GET "/projects/$pid/protected_branches" 2>/dev/null)"
  if [ -n "$prot" ]; then
    printf '%s' "$prot" | _pr_jq -r --arg b "$1" '.[] | select(.name == $b) | "\nrule=protected context_profile=\(.id // "")"' 2>/dev/null
  fi
  printf '\n'
}

prv_gitlab_pr_list_head() {
  local pid; pid="$(prv_gitlab_pid)"
  pr_rest_call GET "/projects/$pid/merge_requests?state=all&source_branch=$(_pr_urlenc "$1")&per_page=50" | _pr_jq -r '
    .[] | "number=\(.iid) state=\((.state // "") | ascii_upcase) head=\(.sha // "") base=\(.target_branch // "") " +
          "draft=\(.draft // .work_in_progress // false) url=\(.web_url // "")"'
}

prv_gitlab_pr_view() {
  local pid; pid="$(prv_gitlab_pid)"
  pr_rest_call GET "/projects/$pid/merge_requests/$1" | _pr_jq -r '
    "number=\(.iid) state=\((.state // "") | ascii_upcase) head=\(.sha // "") base=\(.target_branch // "") draft=\(.draft // false) " +
    "mergeable=\(if (.detailed_merge_status // .merge_status // "") == "mergeable" then "MERGEABLE" elif (.detailed_merge_status // .merge_status // "") == "cannot_be_merged" then "CONFLICTING" else "UNKNOWN" end) " +
    "merge_state=\(.detailed_merge_status // .merge_status // "") merge_commit=\(.merge_commit_sha // .squash_commit_sha // "") " +
    "url=\(.web_url // "") head_owner= author=\(.author.username // "")"'
}

prv_gitlab_pr_create() {
  local head="$1" base="$2" title="$3" bodyfile="$4" pid text json
  pid="$(prv_gitlab_pid)"
  text="$(_pr_jq -Rs . <"$bodyfile")"
  json="$(printf '{"source_branch":%s,"target_branch":%s,"title":%s,"description":%s}' \
    "$(_pr_jq -Rn --arg v "$head" '$v')" "$(_pr_jq -Rn --arg v "$base" '$v')" \
    "$(_pr_jq -Rn --arg v "$title" '$v')" "$text")"
  local out
  if ! out="$(pr_rest_write POST "/projects/$pid/merge_requests" "$json")"; then
    printf '%s' "$out"; return 1
  fi
  printf '%s' "$out" | _pr_jq -r '.iid'
}

# prv_gitlab_reviews N: the free tier has no review OBJECT; the recorded verdict is a merge-request note, so
# notes are the review surface here and the marker inside the note is what gets verified.
prv_gitlab_reviews() {
  local pid; pid="$(prv_gitlab_pid)"
  pr_rest_call GET "/projects/$pid/merge_requests/$1/notes?per_page=100&sort=desc" | _pr_jq -r '
    .[] | select(((.body // "") | contains("PR-VERDICT")) or ((.body // "") | contains("PR-GO"))) |
    "id=\(.id) state=NOTE commit=\((.body | split("\n") | map(select(startswith("PR-VERDICT"))) | .[0] // "" | capture("head=(?<h>[0-9a-f]{7,64})").h // "")) user=\(.author.username // "") " +
    "marker=\((.body | split("\n") | map(select(startswith("PR-VERDICT"))) | join(" ;; ")))"'
}

prv_gitlab_review_post() {
  local n="$1" commit="$2" event="$3" bodyfile="$4" pid text json
  pid="$(prv_gitlab_pid)"
  text="$(_pr_jq -Rs . <"$bodyfile")"
  json="$(printf '{"body":%s}' "$text")"
  local out
  if ! out="$(pr_rest_write POST "/projects/$pid/merge_requests/$n/notes" "$json")"; then
    printf '%s' "$out"; return 1
  fi
  return 0
}

# prv_gitlab_comments N: the same note surface, restricted to the single-line markers the read-backs consume
prv_gitlab_comments() {
  local pid; pid="$(prv_gitlab_pid)"
  pr_rest_call GET "/projects/$pid/merge_requests/$1/notes?per_page=100&sort=desc" | _pr_jq -r '
    .[] | select((.body // "") | test("PR-VERDICT|PR-GO")) |
    "id=\(.id) marker=\((.body | split("\n") | map(select(startswith("PR-VERDICT") or startswith("PR-GO"))) | join(" ;; ")))"'
}

prv_gitlab_comment_post() {
  prv_gitlab_review_post "$1" "" "COMMENT" "$2"
}

# prv_gitlab_merge N HEAD METHOD: GitLab's merge endpoint takes `sha`, which refuses a head that moved --
# the same guarantee as GitHub's --match-head-commit.
prv_gitlab_merge() {
  local n="$1" head="$2" method="$3" pid json out
  pid="$(prv_gitlab_pid)"
  case "$method" in
    merge-commit) : ;;
    *) printf 'landing_form %s is not offered by this provider: only a merge commit keeps the reviewed head reachable' "$method"; return 1 ;;
  esac
  json="$(printf '{"sha":%s,"should_remove_source_branch":false}' "$(_pr_jq -Rn --arg v "$head" '$v')")"
  if ! out="$(pr_rest_write PUT "/projects/$pid/merge_requests/$n/merge" "$json")"; then
    printf '%s' "$out"; return 1
  fi
  return 0
}

prv_gitlab_branch_delete() {
  local pid; pid="$(prv_gitlab_pid)"
  local out
  if ! out="$(pr_rest_write DELETE "/projects/$pid/repository/branches/$(_pr_urlenc "$1")" "")"; then
    printf '%s' "$out"; return 1
  fi
  return 0
}

prv_gitlab_pr_close() {
  local pid; pid="$(prv_gitlab_pid)"
  local out
  if ! out="$(pr_rest_write PUT "/projects/$pid/merge_requests/$1" '{"state_event":"close"}')"; then
    printf '%s' "$out"; return 1
  fi
  return 0
}

prv_gitlab_assign() {
  local pid id out; pid="$(prv_gitlab_pid)"
  id="$(pr_rest_call GET "/users?username=$(_pr_urlenc "${2%%,*}")" | _pr_jq -r '.[0].id // ""')"
  [ -n "$id" ] || { printf 'assignee %s not found' "${2%%,*}"; return 1; }
  if ! out="$(pr_rest_write PUT "/projects/$pid/merge_requests/$1" "{\"assignee_id\":$id}")"; then
    printf '%s' "$out"; return 1
  fi
  return 0
}

prv_gitlab_request_reviewers() {
  local pid id out; pid="$(prv_gitlab_pid)"
  id="$(pr_rest_call GET "/users?username=$(_pr_urlenc "${2%%,*}")" | _pr_jq -r '.[0].id // ""')"
  [ -n "$id" ] || { printf 'reviewer %s not found' "${2%%,*}"; return 1; }
  if ! out="$(pr_rest_write PUT "/projects/$pid/merge_requests/$1" "{\"reviewer_ids\":[$id]}")"; then
    printf '%s' "$out"; return 1
  fi
  return 0
}

# ================================ Gitea / Forgejo =======================================================
prv_gitea_identity() { pr_rest_call GET /user | _pr_jq -r '.login // ""'; }

prv_gitea_repo_probe() {
  pr_rest_call GET "/repos/$PR_REPO_SLUG" | _pr_jq -r '
    "archived=\(.archived // false) default_branch=\(.default_branch // "") " +
    "allow_merge_commit=\(.allow_merge_commit // true) allow_squash_merge=\(.allow_squash_merge // false) " +
    "allow_rebase_merge=\(.allow_rebase_merge // false) delete_branch_on_merge=false " +
    "push=\(.permissions.push // false) admin=\(.permissions.admin // false)"'
}

prv_gitea_rules() {
  local out
  out="$(pr_rest_call GET "/repos/$PR_REPO_SLUG/branch_protections" 2>/dev/null)"
  if [ -z "$out" ]; then printf 'rule=none approvals=0 contexts='; return 0; fi
  printf '%s' "$out" | _pr_jq -r --arg b "$1" '
    .[] | select(.branch_name == $b) |
    "rule=pull_request approvals=\(.required_approvals // 0) contexts=\((.status_check_contexts // []) | join(","))"'
}

prv_gitea_pr_list_head() {
  pr_rest_call GET "/repos/$PR_REPO_SLUG/pulls?state=all&limit=50" | _pr_jq -r --arg h "$1" '
    .[] | select(.head.ref == $h) |
    "number=\(.number) state=\(if .merged then "MERGED" elif .state == "open" then "OPEN" else "CLOSED" end) " +
    "head=\(.head.sha // "") base=\(.base.ref // "") draft=\(.draft // false) url=\(.html_url // "")"'
}

prv_gitea_pr_view() {
  pr_rest_call GET "/repos/$PR_REPO_SLUG/pulls/$1" | _pr_jq -r '
    "number=\(.number) state=\(if .merged then "MERGED" elif .state == "open" then "OPEN" else "CLOSED" end) " +
    "head=\(.head.sha // "") base=\(.base.ref // "") draft=\(.draft // false) " +
    "mergeable=\(if .mergeable then "MERGEABLE" else "CONFLICTING" end) " +
    "merge_state=\(if .mergeable then "clean" else "dirty" end) merge_commit=\(.merge_commit_sha // "") url=\(.html_url // "") " +
    "head_owner=\(.head.repo.owner.login // "") author=\(.user.login // "")'
}

prv_gitea_pr_create() {
  local head="$1" base="$2" title="$3" bodyfile="$4" text json out
  text="$(_pr_jq -Rs . <"$bodyfile")"
  json="$(printf '{"head":%s,"base":%s,"title":%s,"body":%s}' \
    "$(_pr_jq -Rn --arg v "$head" '$v')" "$(_pr_jq -Rn --arg v "$base" '$v')" \
    "$(_pr_jq -Rn --arg v "$title" '$v')" "$text")"
  if ! out="$(pr_rest_write POST "/repos/$PR_REPO_SLUG/pulls" "$json")"; then
    printf '%s' "$out"; return 1
  fi
  printf '%s' "$out" | _pr_jq -r '.number'
}

prv_gitea_reviews() {
  pr_rest_call GET "/repos/$PR_REPO_SLUG/pulls/$1/reviews" | _pr_jq -r '
    .[] | select((.body // "") | contains("PR-VERDICT")) |
    "id=\(.id) state=\(.state // "COMMENT") commit=\(.commit_id // "") user=\(.user.login // "") " +
    "marker=\((.body | split("\n") | map(select(startswith("PR-VERDICT"))) | join(" ;; ")))"'
}

prv_gitea_review_post() {
  local n="$1" commit="$2" event="$3" bodyfile="$4" text json out gitea_event
  text="$(_pr_jq -Rs . <"$bodyfile")"
  case "$event" in
    APPROVE) gitea_event=APPROVED ;;
    *) gitea_event=COMMENT ;;
  esac
  json="$(printf '{"body":%s,"event":%s}' "$text" "$(_pr_jq -Rn --arg v "$gitea_event" '$v')")"
  if ! out="$(pr_rest_write POST "/repos/$PR_REPO_SLUG/pulls/$n/reviews" "$json")"; then
    printf '%s' "$out"; return 1
  fi
  return 0
}

prv_gitea_comments() {
  pr_rest_call GET "/repos/$PR_REPO_SLUG/issues/$1/comments" | _pr_jq -r '
    .[] | "id=\(.id) marker=\((.body // "" | split("\n") | map(select(startswith("PR-VERDICT") or startswith("PR-GO"))) | join(" ;; ")))"'
}

prv_gitea_comment_post() {
  local n="$1" bodyfile="$2" text json out
  text="$(_pr_jq -Rs . <"$bodyfile")"
  json="$(printf '{"body":%s}' "$text")"
  if ! out="$(pr_rest_write POST "/repos/$PR_REPO_SLUG/issues/$n/comments" "$json")"; then
    printf '%s' "$out"; return 1
  fi
  return 0
}

# prv_gitea_merge N HEAD METHOD: the endpoint carries NO head pin, so the caller has already re-read the head
# immediately before this call and re-verifies after it (steps.sh S9/S10). Recorded, not glossed over.
prv_gitea_merge() {
  local n="$1" head="$2" method="$3" json out
  case "$method" in
    merge-commit) : ;;
    *) printf 'landing_form %s is not offered by this provider: only a merge commit keeps the reviewed head reachable' "$method"; return 1 ;;
  esac
  json='{"Do":"merge","delete_branch_after_merge":false}'
  if ! out="$(pr_rest_write POST "/repos/$PR_REPO_SLUG/pulls/$n/merge" "$json")"; then
    printf '%s' "$out"; return 1
  fi
  return 0
}

prv_gitea_branch_delete() {
  local out
  if ! out="$(pr_rest_write DELETE "/repos/$PR_REPO_SLUG/branches/$(_pr_urlenc "$1")" "")"; then
    printf '%s' "$out"; return 1
  fi
  return 0
}

prv_gitea_pr_close() {
  local out
  if ! out="$(pr_rest_write PATCH "/repos/$PR_REPO_SLUG/pulls/$1" '{"state":"closed"}')"; then
    printf '%s' "$out"; return 1
  fi
  return 0
}

prv_gitea_assign() {
  local n="$1" json out
  json="$(printf '{"assignees":[%s]}' "$(_pr_jq -Rn --arg v "${2%%,*}" '$v')")"
  if ! out="$(pr_rest_write POST "/repos/$PR_REPO_SLUG/issues/$n/assignees" "$json")"; then
    printf '%s' "$out"; return 1
  fi
  return 0
}

prv_gitea_request_reviewers() {
  local n="$1" json out
  json="$(printf '{"reviewers":[%s]}' "$(_pr_jq -Rn --arg v "${2%%,*}" '$v')")"
  if ! out="$(pr_rest_write POST "/repos/$PR_REPO_SLUG/pulls/$n/requested_reviewers" "$json")"; then
    printf '%s' "$out"; return 1
  fi
  return 0
}
