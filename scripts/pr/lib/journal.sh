# shellcheck shell=bash
# shellcheck disable=SC2034  # sourced: PR_JOURNAL_* are read by pr_deliver.sh and lib/*.sh
# scripts/pr/lib/journal.sh -- durable run journal of the pull-request delivery engine (sourced; never executed).
#
# Purpose
#   Make an interrupted delivery RESUMABLE and make "what did this run actually do" answerable without
#   reading a provider. Every step records the state it is ABOUT to reach, plus the identifiers it needs to
#   resume (branch, head sha, pull request number), BEFORE the mutation is attempted. A crash therefore never
#   loses the fact that a pull request exists (11.4.232 long-op discipline, 11.4.205(6) durable write).
#
# Inputs
#   PR_JOURNAL_DIR (env override) or delivery.conf delivery_journal_dir, else
#   $HOME/.local/state/helix-pr-delivery/<repository-slug>
#
# Outputs
#   <dir>/<task>.jsonl     append-only event stream, one JSON object per line, fsync'd per append
#   <dir>/<task>.state     atomic snapshot of the last event (temp -> fsync -> rename), O(1) to read
#   pr_journal_init TASK   sets PR_JOURNAL_FILE, PR_JOURNAL_SNAPSHOT
#   pr_journal_append STATE [key=value ...]
#   pr_journal_state       the last recorded state (empty when there is no journal)
#   pr_journal_get KEY     the value of KEY in the last event that carried it
#   pr_journal_exists TASK status 0 when a journal for TASK exists
#   pr_journal_list        every journal file under the directory, one path per line
#
# Side-effects
#   Only files under the journal directory. Never tmpfs-on-purpose: the default is under $HOME/.local/state;
#   a directory inside the repository is refused because a journal is not source code (11.4.95: authoritative
#   data is tracked, a run log is not).
#
# Cross-references
#   docs/scripts/pr_deliver.md, docs/guides/pr_delivery_engine_guide.md (recovery table),
#   11.4.232 (a long op is registered and resumable), 11.4.205(6) (durable atomic write), 11.4.116 (event stream).
#
# Classification: universal (11.4.17) -- the paths are data, no project literal.

PR_JOURNAL_FILE="" PR_JOURNAL_SNAPSHOT="" PR_JOURNAL_TASK=""

pr_json_escape() { # pr_json_escape TEXT: quote-escape for the one-line JSON we write (no jq needed here)
  local s="$1"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  s="${s//$'\n'/\\n}"
  s="${s//$'\r'/\\r}"
  s="${s//$'\t'/\\t}"
  printf '%s' "$s"
}

pr_journal_dir() {
  if [ -n "${PR_JOURNAL_DIR:-}" ]; then printf '%s' "$PR_JOURNAL_DIR"; return 0; fi
  local d
  d="$(pr_cfg_get delivery_journal_dir 2>/dev/null || true)"
  if [ -n "$d" ]; then printf '%s' "$d"; return 0; fi
  local slug
  slug="$(pr_cfg_get pr_repository 2>/dev/null || true)"
  slug="${slug//\//__}"
  [ -n "$slug" ] || slug="unknown-repository"
  printf '%s' "${HOME:-/tmp}/.local/state/helix-pr-delivery/$slug"
}

# pr_journal_init TASK: create the directory and point the file variables at this task's journal
pr_journal_init() {
  PR_JOURNAL_TASK="$1"
  local d
  d="$(pr_journal_dir)"
  case "$d" in
    /*) : ;;
    *) pr_say "journal: refusing a relative journal directory: $d"; return 1 ;;
  esac
  mkdir -p "$d" || { pr_say "journal: cannot create $d"; return 1; }
  PR_JOURNAL_FILE="$d/$1.jsonl"
  PR_JOURNAL_SNAPSHOT="$d/$1.state"
  return 0
}

pr_journal_exists() { # pr_journal_exists TASK
  local d
  d="$(pr_journal_dir)"
  [ -f "$d/$1.jsonl" ] && return 0
  if pr_journal_init "$1" 2>/dev/null; then :; fi
  [ -f "$PR_JOURNAL_FILE" ]
}

# pr_journal_append STATE [key=value ...]
pr_journal_append() {
  local state="$1" line k v sep
  shift || true
  [ -n "${PR_JOURNAL_FILE:-}" ] || { pr_say "journal: not initialised"; return 1; }
  line="{\"at\":\"$(pr_now)\",\"state\":\"$(pr_json_escape "$state")\""
  for k in "$@"; do
    case "$k" in *=*) : ;; *) continue ;; esac
    v="${k#*=}"; k="${k%%=*}"
    line="$line,\"$(pr_json_escape "$k")\":\"$(pr_json_escape "$v")\""
  done
  line="$line}"
  # durable append: write, then fsync through dd so the line survives a hard stop
  printf '%s\n' "$line" >>"$PR_JOURNAL_FILE" || return 1
  if command -v sync >/dev/null 2>&1; then sync "$PR_JOURNAL_FILE" 2>/dev/null || true; fi
  # atomic snapshot of the last event (temp -> fsync -> rename); a reader never sees a half line
  local tmp="$PR_JOURNAL_SNAPSHOT.tmp.$$"
  if printf '%s\n' "$line" >"$tmp" 2>/dev/null; then
    if command -v sync >/dev/null 2>&1; then sync "$tmp" 2>/dev/null || true; fi
    mv -f "$tmp" "$PR_JOURNAL_SNAPSHOT" 2>/dev/null || rm -f "$tmp"
  fi
  return 0
}

pr_journal_state() {
  [ -n "${PR_JOURNAL_SNAPSHOT:-}" ] && [ -r "$PR_JOURNAL_SNAPSHOT" ] || return 1
  sed -n 's/.*"state":"\([^"]*\)".*/\1/p' "$PR_JOURNAL_SNAPSHOT" | head -1
}

pr_journal_get() { # pr_journal_get KEY
  local f="${PR_JOURNAL_FILE:-}" v=""
  [ -n "$f" ] && [ -r "$f" ] || return 1
  # the last line that carries the key wins (the journal is append-only)
  v="$(sed -n "s/.*\"$1\":\"\([^\"]*\)\".*/\1/p" "$f" | tail -1)"
  [ -n "$v" ] || return 1
  printf '%s' "$v"
}

pr_journal_list() {
  local d
  d="$(pr_journal_dir)"
  [ -d "$d" ] || return 0
  find "$d" -maxdepth 1 -name '*.jsonl' -type f 2>/dev/null | sort
}

# pr_journal_tail N: the last N events, for `status`
pr_journal_tail() {
  local n="${1:-5}"
  [ -n "${PR_JOURNAL_FILE:-}" ] && [ -r "$PR_JOURNAL_FILE" ] || return 0
  tail -n "$n" "$PR_JOURNAL_FILE"
}
