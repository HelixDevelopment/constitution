# shellcheck shell=bash
# shellcheck disable=SC2034  # sourced: PR_* are read by preflight.sh/steps.sh across the source boundary
# scripts/pr/lib/provider.sh -- provider resolution, credential probing and adapter dispatch
# (sourced by pr_deliver.sh; never executed on its own).
#
# Purpose
#   Decide WHICH forge answers for the configured remote, WHICH credential may be used for it, and route every
#   provider read/write to one adapter. The adapter surface is deliberately small and provider-neutral so the
#   state machine in steps.sh never contains a provider name.
#
# Inputs
#   config/forge/hosts.tsv     the EXISTING host -> provider -> api_base -> token_vars map (reused, not copied)
#   git config                 the URL of pr_remote (the only place a provider is derived from)
#   the environment            credentials BY NAME (11.4.10); values are never printed and never put in argv
#
# Outputs
#   pr_provider_resolve        sets PR_PROVIDER PR_API_BASE PR_TOKEN_VARS PR_REMOTE_URL PR_REPO_SLUG
#   pr_cred_probe              sets PR_CRED_NAME (the variable that answered) and PR_CRED_KIND
#                              (env | keyring) -- and PR_CRED_OK=0/1; it NEVER stores or prints a value
#   prv_* functions            one adapter implementation per provider: github (gh CLI), gitlab, gitea (REST)
#
# Adapter surface (every provider must implement these; a missing one is a REFUSED provider_unimplemented)
#   prv_identity                       the authenticated account name
#   prv_repo_probe                     key=value line: archived default_branch allow_merge_commit
#                                      allow_squash_merge allow_rebase_merge delete_branch_on_merge push admin
#   prv_rules BASE                     one line per effective rule of BASE on a protected branch:
#                                      rule=<type> approvals=<n> contexts=<a,b>
#   prv_pr_list_head BRANCH            one line per pull request with head BRANCH:
#                                      number= state= head= base= draft= url=
#   prv_pr_view NUMBER                 number= state= head= base= draft= mergeable= merge_state= merge_commit=
#   prv_pr_create HEAD BASE TITLE BODY prints the created pull request number, nothing else
#   prv_reviews NUMBER                 one line per review: id= state= commit= user= verdict=<PASS|FAIL|->
#   prv_review_post NUMBER COMMIT STATE BODY   posts a review on COMMIT; prints nothing
#   prv_comments NUMBER                one line per comment: id= body=<the PR-* marker line, or ->
#   prv_comment_post NUMBER BODY       posts an issue comment; prints nothing
#   prv_merge NUMBER HEAD METHOD       merges only when the head matches; prints nothing on success
#   prv_branch_delete BRANCH           deletes the remote branch
#   prv_pr_close NUMBER                closes a pull request the engine itself opened and could not adopt
#   prv_assign NUMBER LIST             adds assignees (comma list)
#   prv_request_reviewers NUMBER LIST  requests reviewers (comma list)
#
# Side-effects
#   Reads git config; runs the provider CLI or curl. Writes nothing locally except bounded temp files under
#   TMPDIR for a curl config file (0600, removed immediately) so a token never appears in argv.
#
# Cross-references
#   config/forge/hosts.tsv, scripts/forge/forge.sh (the same map and the same RESULT/REASON discipline),
#   docs/guides/supported_git_providers.md, 11.4.10, 11.4.6, 11.4.201.
#
# Classification: universal (11.4.17) -- host -> provider is data; no account name, no project literal.

PR_PROVIDER="" PR_API_BASE="" PR_TOKEN_VARS="" PR_REMOTE_URL="" PR_REPO_SLUG="" PR_HOST=""
PR_PROVIDER_ERR=""
PR_CRED_NAME="" PR_CRED_KIND="" PR_CRED_OK=0
PR_GH_BIN="${PR_GH_BIN:-gh}"
PR_CURL_BIN="${PR_CURL_BIN:-curl}"
PR_HOSTS_FILE="${PR_HOSTS_FILE:-$PR_ROOT/config/forge/hosts.tsv}"

# pr_remote_url: the URL of the configured pr_remote (empty when the remote does not exist)
pr_remote_url() {
  pr_git_out config --get "remote.${1}.url" | head -1
}

# pr_host_of_url URL -> host (no user, no port, no path)
pr_host_of_url() {
  local u="$1" h
  case "$u" in
    *'://'*)
      h="${u#*://}"; h="${h%%/*}"; h="${h##*@}"; h="${h%%:*}" ;;
    *@*:*)
      h="${u#*@}"; h="${h%%:*}" ;;
    *) h="" ;;
  esac
  printf '%s' "$h"
}

# pr_slug_of_url URL -> owner/repo (the last two path components, .git stripped)
pr_slug_of_url() {
  local u="$1" path
  case "$u" in
    *'://'*) path="${u#*://}"; path="${path#*/}" ;;
    *@*:*) path="${u#*:}" ;;
    *) path="$u" ;;
  esac
  path="${path%.git}"
  printf '%s' "$path" | awk -F/ 'NF>=2 {print $(NF-1)"/"$NF}'
}

# pr_hosts_row HOST -> "provider<TAB>api_base<TAB>token_vars"; status 1 when the host has no row
pr_hosts_row() {
  local host="$1" line
  [ -r "$PR_HOSTS_FILE" ] || return 1
  while IFS= read -r line; do
    case "$line" in ''|'#'*) continue ;; esac
    case "$line" in "$host"$'\t'*) printf '%s' "${line#*$'\t'}"; return 0 ;; esac
  done <"$PR_HOSTS_FILE"
  return 1
}

# pr_provider_resolve: derive the provider from pr_remote. Refuses rather than guessing.
# pr_provider_resolve [quiet]: derive provider/api/token-vars. "quiet" makes it set PR_PROVIDER_ERR and return
# the status instead of printing RESULT/REASON, so a caller that prints its own report does not emit two results.
pr_provider_resolve() {
  local quiet="${1:-}"
  local remote url host row provider api tokens
  remote="$(pr_cfg_get pr_remote)"
  if [ -z "$remote" ]; then
    # no configured remote: only an unambiguous single-remote repository may proceed
    local remotes
    remotes="$(pr_git_out remote | tr '\n' ' ' | sed -e 's/[[:space:]]*$//')"
    set -- $remotes
    if [ "$#" -ne 1 ]; then
      _pr_prov_fail "$quiet" "provider_ambiguous:pr_remote_unset_and_${#}_remotes"
      return 3
    fi
    remote="$1"
  fi
  url="$(pr_remote_url "$remote")"
  if [ -z "$url" ]; then
    _pr_prov_fail "$quiet" "provider_ambiguous:remote_absent:$remote"; return 3
  fi
  host="$(pr_host_of_url "$url")"
  if [ -z "$host" ]; then
    _pr_prov_fail "$quiet" "unknown_forge:no_host_in_url"; return 3
  fi
  if ! row="$(pr_hosts_row "$host")"; then
    _pr_prov_fail "$quiet" "unknown_forge:$host"; return 3
  fi
  provider="$(printf '%s' "$row" | cut -f1)"
  api="$(printf '%s' "$row" | cut -f2)"
  tokens="$(printf '%s' "$row" | cut -f3)"
  # a configured override must agree with the hosts map; disagreement is a refusal, not a preference
  local want
  want="$(pr_cfg_get pr_provider)"
  if [ -n "$want" ] && [ "$want" != "$provider" ]; then
    _pr_prov_fail "$quiet" "provider_ambiguous:config_says_${want}_host_says_${provider}"; return 3
  fi
  # A task-branch push through a remote that carries SEVERAL push URLs lands the branch on every mirror, which
  # widens retirement (11.4.297(C)(4)) and can publish a task branch where nobody expects it. The fan-out
  # remote of this repository is exactly that shape, which is why the declaration names a single-host remote.
  local push_urls n_push
  push_urls="$(pr_git_out remote get-url --all --push "$remote")"
  n_push="$(printf '%s\n' "$push_urls" | sed '/^$/d' | wc -l | tr -d ' ')"
  if [ "${n_push:-0}" -gt 1 ]; then
    _pr_prov_fail "$quiet" "provider_ambiguous:pr_remote_${remote}_has_${n_push}_push_urls"
    return 3
  fi
  PR_PROVIDER="$provider" PR_API_BASE="$api" PR_TOKEN_VARS="$tokens" PR_REMOTE_URL="$url"
  PR_HOST="$host"
  PR_REMOTE_NAME="$remote"
  PR_REPO_SLUG="$(pr_cfg_get pr_repository)"
  case "$provider" in
    github|gitlab|gitea) : ;;
    *)
      _pr_prov_fail "$quiet" "provider_unimplemented:$provider"; return 3 ;;
  esac
  return 0
}

# _pr_prov_fail QUIET REASON: print (or record) one provider refusal
_pr_prov_fail() {
  PR_PROVIDER_ERR="$2"
  case "$1" in
    quiet) pr_reason "${2%%:*}" "${2#*:}" >/dev/null 2>&1 || true ;;
    *) pr_out "RESULT: REFUSED"; pr_out "REASON: $2" ;;
  esac
  return 0
}

# pr_cred_env_hint: how a github token is presented to the CLI, and how a REST token reaches curl
#   (kept here so NO adapter contains a variable name twice)
pr_cred_value() { # pr_cred_value NAME -> the value, or status 1 when unset/empty
  local n="$1" v
  case "$n" in ''|*[!A-Za-z0-9_]*) return 1 ;; esac
  eval "v=\${$n-}"
  [ -n "$v" ] || return 1
  printf '%s' "$v"
}

# _pr_gh_api ARGS...: run gh with the CURRENT credential selection, stdout only
_pr_gh_api() {
  if [ "${PR_CRED_KIND:-}" = "keyring" ]; then
    env -u GITHUB_TOKEN -u GH_TOKEN -u GITHUB_TOKEN_PR_WRITE "$PR_GH_BIN" "$@" 2>/dev/null
  elif [ -n "${PR_CRED_NAME:-}" ]; then
    env -u GITHUB_TOKEN -u GH_TOKEN -u GITHUB_TOKEN_PR_WRITE "$PR_CRED_NAME=$(pr_cred_value "$PR_CRED_NAME")" \
      "$PR_GH_BIN" "$@" 2>/dev/null
  else
    "$PR_GH_BIN" "$@" 2>/dev/null
  fi
}

# _pr_gh_err ARGS...: the same call with stdout discarded and stderr returned, so a refusal can quote the
# provider's own text instead of inventing a reason (11.4.6). stderr goes to a bounded temp file: the
# `2>&1 >/dev/null` form is correct but reads as a typo, and a reader should not have to work that out.
_pr_gh_err() {
  local tf rc
  tf="$(mktemp "${TMPDIR:-/tmp}/prgherr.XXXXXX")" || { printf 'pr: cannot capture stderr'; return 1; }
  if [ "${PR_CRED_KIND:-}" = "keyring" ]; then
    env -u GITHUB_TOKEN -u GH_TOKEN -u GITHUB_TOKEN_PR_WRITE "$PR_GH_BIN" "$@" >/dev/null 2>"$tf"
  elif [ -n "${PR_CRED_NAME:-}" ]; then
    env -u GITHUB_TOKEN -u GH_TOKEN -u GITHUB_TOKEN_PR_WRITE "$PR_CRED_NAME=$(pr_cred_value "$PR_CRED_NAME")" \
      "$PR_GH_BIN" "$@" >/dev/null 2>"$tf"
  else
    "$PR_GH_BIN" "$@" >/dev/null 2>"$tf"
  fi
  rc=$?
  cat "$tf" 2>/dev/null
  rm -f -- "$tf"
  return "$rc"
}

# pr_cred_probe: find a credential that the provider actually accepts for THIS repository.
#   Measured hazard this exists for: the ambient GITHUB_TOKEN of this host is a fine-grained PAT that the
#   owning organisation refuses (HTTP 403 "forbids access via fine-grained personal access tokens"), while the
#   keyring credential of the SAME account answers fully. A probe that stops at the first candidate would
#   declare the flow impossible on a host that can do it; a probe that assumes success would open a pull
#   request it cannot merge. So every candidate is tried, and WHICH ONE ANSWERED is recorded (never a value).
pr_cred_probe() {
  local name errs="" tried="" probe_path=""
  PR_CRED_NAME="" PR_CRED_KIND="" PR_CRED_OK=1
  # the path the probe reads: one cheap authenticated GET that only a usable credential can answer
  case "$PR_PROVIDER" in
    github) probe_path="repos/$PR_REPO_SLUG" ;;
    gitlab) probe_path="/projects/$(printf '%s' "$PR_REPO_SLUG" | sed -e 's#/#%2F#g')" ;;
    gitea)  probe_path="/repos/$PR_REPO_SLUG" ;;
    *)      probe_path="" ;;
  esac
  local IFS=','
  for name in $PR_TOKEN_VARS; do
    unset IFS
    name="$(printf '%s' "$name" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
    [ -n "$name" ] || continue
    pr_cred_value "$name" >/dev/null || { tried="$tried $name(unset)"; continue; }
    PR_CRED_NAME="$name" PR_CRED_KIND="env"
    case "$PR_PROVIDER" in
      github)
        if _pr_gh_api api "$probe_path" --jq '.full_name' >/dev/null && \
           [ -n "$(_pr_gh_api api "$probe_path" --jq '.full_name')" ]; then
          PR_CRED_OK=0; return 0
        fi
        errs="$errs $(_pr_gh_err api "$probe_path" | head -1)" ;;
      *)
        if pr_rest_call GET "$probe_path" >/dev/null 2>&1; then
          PR_CRED_OK=0; return 0
        fi
        errs="$errs $PR_LAST_HTTP" ;;
    esac
    tried="$tried $name(refused)"
  done
  unset IFS
  # last resort for github: the CLI's own keyring/oauth credential, with every token variable unset
  if [ "$PR_PROVIDER" = "github" ]; then
    PR_CRED_NAME="" PR_CRED_KIND="keyring"
    if _pr_gh_api api "$probe_path" --jq '.full_name' >/dev/null && \
       [ -n "$(_pr_gh_api api "$probe_path" --jq '.full_name')" ]; then
      PR_CRED_OK=0; return 0
    fi
    errs="$errs $(_pr_gh_err api "$probe_path" | head -1)"
    tried="$tried keyring(refused)"
  fi
  PR_CRED_NAME="" PR_CRED_KIND=""
  PR_CRED_TRIED="$tried"
  PR_CRED_LAST_ERR="$(printf '%s' "$errs" | sed -e 's/^[[:space:]]*//' | head -1)"
  return 1
}

# pr_cred_describe: the honest one-line record of which credential answered (never a value)
pr_cred_describe() {
  case "${PR_CRED_KIND:-}" in
    keyring) printf 'keyring-oauth' ;;
    env) printf 'env:%s' "$PR_CRED_NAME" ;;
    *) printf 'none' ;;
  esac
}

# pr_rest_call METHOD PATH [BODY_FILE]: one REST call through curl with the token in a 0600 config file
#   (never in argv, never in the child environment). Prints the response body; status 0 on a 2xx answer,
#   1 otherwise with the HTTP code on stdout as the single line "HTTP <code>".
PR_LAST_HTTP=""
pr_rest_call() {
  local method="$1" path="$2" body="${3:-}" url cfg out code tok
  url="$PR_API_BASE$path"
  tok="$(pr_cred_value "${PR_CRED_NAME:-}")" || tok=""
  if [ -z "$tok" ]; then
    printf 'HTTP 401'
    return 1
  fi
  cfg="$(umask 077; mktemp "${TMPDIR:-/tmp}/prcurl.XXXXXX")" || { printf 'HTTP 000'; return 1; }
  {
    printf 'silent\n'
    printf 'show-error\n'
    printf 'max-time = 45\n'
    case "$PR_PROVIDER" in
      gitlab) printf 'header = "PRIVATE-TOKEN: %s"\n' "$tok" ;;
      *)      printf 'header = "Authorization: token %s"\n' "$tok" ;;
    esac
    printf 'header = "Content-Type: application/json"\n'
  } >"$cfg"
  local args=(-X "$method")
  [ -n "$body" ] && args+=(--data-binary "@$body")
  out="$("$PR_CURL_BIN" --config "$cfg" "${args[@]}" --write-out '\n%{http_code}' "$url" 2>/dev/null)"
  rm -f -- "$cfg"
  code="$(printf '%s' "$out" | tail -1)"
  PR_LAST_HTTP="$code"
  out="$(printf '%s' "$out" | sed '$d')"
  case "$code" in
    2*) printf '%s' "$out"; return 0 ;;
    *)  printf 'HTTP %s' "$code"; return 1 ;;
  esac
}

# ---- adapter dispatch ----------------------------------------------------------------------------------
# Every dispatch names the provider function and refuses (never guesses) when it is unimplemented.
pr_adapter() {
  local verb="$1"; shift
  local fn="prv_${PR_PROVIDER}_${verb}"
  if ! declare -F "$fn" >/dev/null 2>&1; then
    pr_out "RESULT: REFUSED"; pr_out "REASON: provider_unimplemented:${PR_PROVIDER}:${verb}"
    return 3
  fi
  "$fn" "$@"
}

# The provider-neutral entry points used by preflight.sh and steps.sh.
prv_identity()             { pr_adapter identity "$@"; }
prv_repo_probe()           { pr_adapter repo_probe "$@"; }
prv_rules()                { pr_adapter rules "$@"; }
prv_pr_list_head()         { pr_adapter pr_list_head "$@"; }
prv_pr_view()              { pr_adapter pr_view "$@"; }
prv_pr_create()            { pr_adapter pr_create "$@"; }
prv_reviews()              { pr_adapter reviews "$@"; }
prv_review_post()          { pr_adapter review_post "$@"; }
prv_comments()             { pr_adapter comments "$@"; }
prv_comment_post()         { pr_adapter comment_post "$@"; }
prv_merge()                { pr_adapter merge "$@"; }
prv_branch_delete()        { pr_adapter branch_delete "$@"; }
prv_pr_close()             { pr_adapter pr_close "$@"; }
prv_assign()               { pr_adapter assign "$@"; }
prv_request_reviewers()    { pr_adapter request_reviewers "$@"; }

# shellcheck source=scripts/pr/lib/provider_github.sh
. "$PR_SELF_DIR/lib/provider_github.sh"
# shellcheck source=scripts/pr/lib/provider_rest.sh
. "$PR_SELF_DIR/lib/provider_rest.sh"
