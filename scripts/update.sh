#!/usr/bin/env bash
# update.sh — rebase-based, recursive update of a constitution checkout and ALL of its submodules.
#
# ── Usage ─────────────────────────────────────────────────────────────────
#   bash scripts/update.sh [--root DIR] [--dry-run] [--no-fetch] [--only PATH] [--timeout SEC]
#                          [--own-org PATTERN] [--no-init] [--init-third-party] [--max-depth N] [--no-hook]
#                          [--no-color] [--quiet] [--verbose] [--restore FILE] [--help]
#   (from a consuming project: bash submodules/constitution/scripts/update.sh --root submodules/constitution)
#
# ── What it does ──────────────────────────────────────────────────────────
#   For the repository at --root (default: the checkout this script lives in) and then, recursively, every
#   submodule at every depth:
#     1. refuses to touch a repository with an operation in progress (rebase, merge, cherry-pick, revert),
#        unmerged files or a held index.lock (SKIPPED, state unchanged);
#     2. fetches every remote (the branch's configured remote first, then origin, then the rest), each under
#        a timeout (`timeout`/`gtimeout`, else a built-in watchdog that cannot reap helper processes git
#        started); the FRESHEST remote that has the branch wins (a descendant of the others), a diverging one
#        is reported;
#     3. records its HEAD in a safety snapshot (after the fetch, BEFORE the first change; JSON Lines, mode
#        0600, see --restore);
#     4. own-org repositories (the root, and submodules whose declared URL names an own org: exact org/repo
#        segment match against --own-org / $UPDATE_OWN_ORGS, and not marked `third_party: true` in
#        helix-deps.yaml) are REBASED onto the upstream branch:
#        `git rebase --autostash --rebase-merges <remote>/<branch>` (rebase.updateRefs forced off).
#        Local commits go back on top; uncommitted tracked changes are stashed and re-applied (never
#        discarded). When the local range contains MERGE commits the result is verified against a plain merge
#        (`git merge-tree --write-tree`): a rebase that would drop manual changes made inside a local merge
#        commit is UNDONE (CONFLICT + `merge --no-ff` advice); without merge-tree (git < 2.38) such a
#        repository is SKIPPED. A detached HEAD follows upstream `main` (or `master`); only commits on NO remote
#        ref count as local, and a HEAD sitting on another remote branch is only fast-forwarded (SKIPPED when
#        it would need a rebase: no copies of pushed commits are made). Third-party
#        submodules are only moved to the commit the parent records (pinned ref), never to upstream;
#     5. on a rebase conflict the rebase is ABORTED and the pre-update state restored; the repository is
#        reported as CONFLICT with the exact files and the commands to resolve it, and the run continues
#        with the other repositories;
#     6. prints one progress line per repository and a final table (UPDATED / UP-TO-DATE / REBASED /
#        CONFLICT / SKIPPED / FAILED), the parent gitlinks that moved, and the elapsed time;
#     7. runs scripts/post_update_hook.sh of the constitution checkout when its HEAD changed (a failing hook
#        never fails the update).
#   It NEVER pushes, never forces, never deletes a branch, and takes no network action other than
#   `git fetch` (and `git submodule update --init` for a submodule that is not checked out yet). The only
#   history move it undoes is its own (`git reset --keep` back to the recorded pre-update commit, verified,
#   after a rebase that would have lost manual merge fixups). Nested submodules are initialised only where
#   helix-deps.yaml allows it (`recursive_init: false` / `third_party: true` are honoured, canon §11.4.28(C);
#   --init-third-party overrides).
#   After a clean run there is nothing to push unless you had local work, and a parent whose submodule
#   pointer moved shows the gitlink as modified: commit it only when the pointer is a PUSHED commit that is
#   not older than the one recorded (the report says when it is not).
#
# ── Flags ─────────────────────────────────────────────────────────────────
#   --root DIR       repository to update (default: the checkout holding this script)
#   --dry-run        print the plan from the refs already present; no fetch, no lock, no snapshot, no change
#   --no-fetch       do not contact any remote; use the remote-tracking refs already present
#   --only PATH      update only PATH (relative to --root) and the repositories below it
#   --timeout SEC    per-network-call timeout (default 60, env UPDATE_TIMEOUT)
#   --own-org PAT    marks submodules as own-org (repeatable): an org or repo name matches an EXACT path segment of the
#                    declared URL, "org/repo" matches that path; env UPDATE_OWN_ORGS holds the default list:
#                    "vasic-digital helixdevelopment helix helixconstitution"
#   --no-init        do not initialise submodules that are not checked out (reported as SKIPPED)
#   --init-third-party  also initialise third-party / `recursive_init: false` nested submodules (off by default)
#   --max-depth N    deepest submodule level visited (default 8)
#   --no-hook        do not run post_update_hook.sh
#   --no-color       no colour/icons (also NO_COLOR=1, or stdout not a terminal)
#   --quiet          print only problems and the one-line result
#   --verbose        also print every git call (credentials removed) and details
#   --restore FILE   PRINT the commands that would put every repository of a snapshot back (nothing is run)
#   --help           this text
#   Env: UPDATE_STATE_DIR (default ${XDG_STATE_HOME:-~/.local/state}/constitution-update), UPDATE_BRANCH (main),
#        UPDATE_TIMEOUT, UPDATE_OWN_ORGS, NO_COLOR.
#
# ── Exit codes ────────────────────────────────────────────────────────────
#   0 every repository updated or already current (SKIPPED for a documented reason does not fail the run)
#   1 at least one FAILED (e.g. every remote unreachable, rebase could not start) and no CONFLICT
#   2 usage error
#   3 at least one CONFLICT (rebase conflict, or re-applying your uncommitted changes conflicted)
#   4 another update run holds the lock
#   130 interrupted (INT/TERM/HUP): the git step in flight finishes (git children ignore SIGINT, so a Ctrl-C to
#       the process group does not kill them), nothing new starts, the summary is printed. A kill -9, or a TERM sent
#       straight to a git child, can still leave an operation in progress; the next run SKIPs that repository.
#
# Classification: universal (§11.4.17). Honours §11.4.113 (no force, no push), §9.2 (no commit or change lost),
# §11.4.287 (no recursive delete), §11.4.288 (own-org on main). Documentation: docs/guides/update_script.md.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first
set -uo pipefail

UPD_SOURCED=0; (return 0 2>/dev/null) && UPD_SOURCED=1
UPD_SELF="${BASH_SOURCE[0]}"

# ── defaults ──────────────────────────────────────────────────────────────
ROOT=""; DRY=0; NOFETCH=0; ONLY=""; TIMEOUT="${UPDATE_TIMEOUT:-60}"; INIT=1; INITTP=0; MAXDEPTH=8; HOOK=1
COLOR=auto; QUIET=0; VERBOSE=0; RESTORE=""
OWN_ORGS="${UPDATE_OWN_ORGS:-vasic-digital helixdevelopment helix helixconstitution}"
EXTRA_OWN=()
BRANCH_DEFAULT="${UPDATE_BRANCH:-main}"

# ── output ────────────────────────────────────────────────────────────────
C_RESET=""; C_RED=""; C_GREEN=""; C_YELLOW=""; C_BLUE=""; C_DIM=""; C_BOLD=""; USE_ICONS=0
setup_color() {
  local on=0
  case "$COLOR" in
    always) on=1 ;;
    never) on=0 ;;
    *) if [ -t 1 ] && [ -z "${NO_COLOR:-}" ] && [ "${TERM:-dumb}" != dumb ]; then on=1; fi ;;
  esac
  if [ "$on" = 1 ]; then
    C_RESET=$'\033[0m'; C_RED=$'\033[31m'; C_GREEN=$'\033[32m'; C_YELLOW=$'\033[33m'
    C_BLUE=$'\033[34m'; C_DIM=$'\033[2m'; C_BOLD=$'\033[1m'; USE_ICONS=1
  fi
}
# sanitise text from git / the filesystem: remove URL credentials and token-looking values, control characters.
san() {
  local s
  s=$(printf '%s' "$1" | sed -E \
    -e 's#(://)[^/@[:space:]]*@#\1#g' \
    -e 's#(([Tt][Oo][Kk][Ee][Nn]|[Pp][Aa][Ss][Ss][Ww][Oo][Rr][Dd]|[Pp][Aa][Ss][Ss][Ww][Dd]|[Ss][Ee][Cc][Rr][Ee][Tt]|[Aa][Pp][Ii][Kk][Ee][Yy]|[Aa][Pp][Ii]_[Kk][Ee][Yy]|[Aa][Cc][Cc][Ee][Ss][Ss]_[Tt][Oo][Kk][Ee][Nn]|[Aa][Uu][Tt][Hh])=)[^&[:space:]]*#\1REDACTED#g' \
    -e 's#(ghp_|glpat-|github_pat_|sk-)[A-Za-z0-9_-]{8,}#REDACTED#g' | tr -d '\000-\010\013-\037\177')
  printf '%s' "$s"
}
say() { [ "$QUIET" = 1 ] && return 0; printf '%s\n' "$*"; }
warn() { printf '%s\n' "$(san "$*")" >&2; }
vsay() { [ "$VERBOSE" = 1 ] && printf '%s  %s%s\n' "$C_DIM" "$(san "$*")" "$C_RESET"; return 0; }
icon_for() {
  case "$1" in
    UPDATED) echo "✔" ;; UP-TO-DATE) echo "=" ;; REBASED) echo "↻" ;; CONFLICT) echo "✖" ;;
    SKIPPED) echo "↷" ;; FAILED) echo "✖" ;; WOULD-UPDATE|WOULD-REBASE) echo "→" ;; *) echo "?" ;;
  esac
}
color_for() {
  case "$1" in
    UPDATED|REBASED) printf '%s' "$C_GREEN" ;; UP-TO-DATE) printf '%s' "$C_DIM" ;;
    CONFLICT|FAILED) printf '%s' "$C_RED" ;; SKIPPED) printf '%s' "$C_YELLOW" ;;
    WOULD-UPDATE|WOULD-REBASE) printf '%s' "$C_BLUE" ;; *) ;;
  esac
}

# ── pure helpers (unit-tested) ────────────────────────────────────────────
# classify_counts AHEAD BEHIND → UP-TO-DATE | UPDATE (fast-forward) | REBASE
classify_counts() {
  local a="$1" b="$2"
  if [ "$b" -eq 0 ]; then echo UP-TO-DATE
  elif [ "$a" -eq 0 ]; then echo UPDATE
  else echo REBASE; fi
}
plural() { if [ "$1" = 1 ]; then printf '%s commit' "$1"; else printf '%s commits' "$1"; fi; }
json_esc() {
  local s="$1"
  s=${s//\\/\\\\}; s=${s//\"/\\\"}; s=${s//$'\t'/\\t}; s=${s//$'\n'/\\n}; s=${s//$'\r'/\\r}
  printf '%s' "$s"
}
# url_path URL → "org/repo"-style lower-case path of a git URL (scp-like, scheme://, file://, plain path); host, user,
# port, leading/trailing slashes and ".git" removed. Empty for an empty URL.
url_path() {
  local u x y; u=$(printf '%s' "$1" | tr 'A-Z' 'a-z')
  case "$u" in
    *://*) x="${u#*://}"; y="${x#*/}"; if [ "$y" = "$x" ]; then x=""; else x="$y"; fi ;;
    /*|./*|../*) x="$u" ;;
    *:*) case "${u%%:*}" in */*) x="$u" ;; *) x="${u#*:}" ;; esac ;;
    *) x="$u" ;;
  esac
  printf '%s' "$x" | sed -e 's#/*$##' -e 's#\.git$##' -e 's#^/*##'
}
# is_own_url URL → 0 when the DECLARED url names an own org/repo: a pattern without "/" must equal one whole path
# segment (org or repo), a pattern with "/" must equal a run of whole segments ("notvasic-digital" and
# "helixdevelopment-notes" do not match "vasic-digital" / "helixdevelopment").
is_own_url() {
  local up pn p; up=$(url_path "$1"); [ -n "$up" ] || return 1
  for p in $OWN_ORGS ${EXTRA_OWN[@]+"${EXTRA_OWN[@]}"}; do
    [ -n "$p" ] || continue
    pn=$(url_path "$p"); [ -n "$pn" ] || continue
    case "/$up/" in *"/$pn/"*) return 0 ;; esac
  done
  return 1
}

usage_text() { sed -n '2,/^# Classification/p' "$UPD_SELF" | sed -e 's/^# \{0,1\}//' -e '$d'; }

parse_args() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --root) [ $# -ge 2 ] || { warn "update.sh: --root needs a value"; return 2; }; ROOT="$2"; shift 2 ;;
      --root=*) ROOT="${1#--root=}"; shift ;;
      --dry-run) DRY=1; shift ;;
      --no-fetch) NOFETCH=1; shift ;;
      --only) [ $# -ge 2 ] || { warn "update.sh: --only needs a value"; return 2; }; ONLY="$2"; shift 2 ;;
      --only=*) ONLY="${1#--only=}"; shift ;;
      --timeout) [ $# -ge 2 ] || { warn "update.sh: --timeout needs a value"; return 2; }; TIMEOUT="$2"; shift 2 ;;
      --timeout=*) TIMEOUT="${1#--timeout=}"; shift ;;
      --own-org) [ $# -ge 2 ] || { warn "update.sh: --own-org needs a value"; return 2; }; EXTRA_OWN+=("$2"); shift 2 ;;
      --own-org=*) EXTRA_OWN+=("${1#--own-org=}"); shift ;;
      --max-depth) [ $# -ge 2 ] || { warn "update.sh: --max-depth needs a value"; return 2; }; MAXDEPTH="$2"; shift 2 ;;
      --max-depth=*) MAXDEPTH="${1#--max-depth=}"; shift ;;
      --no-init) INIT=0; shift ;;
      --init-third-party) INITTP=1; shift ;;
      --no-hook) HOOK=0; shift ;;
      --no-color) COLOR=never; shift ;;
      --quiet) QUIET=1; shift ;;
      --verbose) VERBOSE=1; shift ;;
      --restore) [ $# -ge 2 ] || { warn "update.sh: --restore needs a file"; return 2; }; RESTORE="$2"; shift 2 ;;
      --restore=*) RESTORE="${1#--restore=}"; shift ;;
      -h|--help) usage_text; return 10 ;;
      *) warn "update.sh: unknown argument: $(san "$1") (see --help)"; return 2 ;;
    esac
  done
  case "$TIMEOUT" in ''|*[!0-9]*) warn "update.sh: --timeout must be a positive integer"; return 2 ;; esac
  [ "$TIMEOUT" -ge 1 ] || { warn "update.sh: --timeout must be at least 1"; return 2; }
  case "$MAXDEPTH" in ''|*[!0-9]*) warn "update.sh: --max-depth must be a non-negative integer"; return 2 ;; esac
  if [ "$VERBOSE" = 1 ] && [ "$QUIET" = 1 ]; then warn "update.sh: --quiet and --verbose together: --verbose wins"; QUIET=0; fi
  return 0
}

# ── git plumbing ──────────────────────────────────────────────────────────
# A bound for network calls: `timeout`, else `gtimeout` (coreutils on macOS), else the built-in watchdog below.
TIMEOUT_CMD=""
if command -v timeout >/dev/null 2>&1; then TIMEOUT_CMD=timeout; elif command -v gtimeout >/dev/null 2>&1; then TIMEOUT_CMD=gtimeout; fi
GITENV=(env GIT_TERMINAL_PROMPT=0 GIT_EDITOR=true GIT_MERGE_AUTOEDIT=no LC_ALL=C LANG=C GIT_OPTIONAL_LOCKS=0)
GBASE=(git -c advice.detachedHead=false -c core.fsmonitor=false)
# Every git child runs in a subshell that (1) ignores SIGINT (the disposition is inherited through exec, so a Ctrl-C
# sent to the whole process group cannot kill a rebase half-way; this script notes it and stops after the step) and
# (2) has the lock fd (9) closed, so a process git leaves behind can never keep the update lock.
# g DIR args… : local git, no timeout.
g() { local d="$1"; shift; vsay "git -C ${d##*/} $*"; ( trap '' INT; exec 9>&-; exec "${GITENV[@]}" "${GBASE[@]}" -C "$d" "$@" ); }
# bounded_fallback SEC cmd… : portable watchdog for hosts without timeout/gtimeout. The output goes through a file, so a
# helper that git started and that outlives it cannot keep our pipe open. A watchdog kill is reported as 124.
bounded_fallback() {
  local sec="$1" tf cp wp rc; shift
  tf=$(mktemp "${TMPDIR:-/tmp}/update-sh.XXXXXX") || return 1
  "$@" >"$tf" 2>&1 </dev/null & cp=$!
  ( sleep "$sec"; kill -TERM "$cp"; sleep 3; kill -KILL "$cp" ) >/dev/null 2>&1 9>&- & wp=$!
  wait "$cp"; rc=$?
  while [ "$rc" -gt 128 ] && kill -0 "$cp" 2>/dev/null; do wait "$cp"; rc=$?; done
  kill "$wp" 2>/dev/null; wait "$wp" 2>/dev/null
  case "$rc" in 137|143) rc=124 ;; esac
  cat -- "$tf"; rm -f -- "${tf:?}"
  return "$rc"
}
# ssh_default DIR → 0 when the user configured NO ssh command (GIT_SSH_COMMAND, GIT_SSH, core.sshCommand); only then
# is the non-interactive default used. A configured command is never overridden.
ssh_default() {
  [ -n "${GIT_SSH_COMMAND:-}" ] && return 1
  [ -n "${GIT_SSH:-}" ] && return 1
  [ -n "$(g "$1" config --get core.sshCommand 2>/dev/null)" ] && return 1
  return 0
}
# gn DIR args… : network git under a timeout.
gn() {
  local d="$1"; shift
  local -a se=(); if ssh_default "$d"; then se=(GIT_SSH_COMMAND='ssh -o BatchMode=yes -o ConnectTimeout=10'); fi
  vsay "git -C ${d##*/} $* (timeout ${TIMEOUT}s)"
  local -a cmd=("${GITENV[@]}" ${se[@]+"${se[@]}"} "${GBASE[@]}" -C "$d" "$@")
  if [ -n "$TIMEOUT_CMD" ]; then ( trap '' INT; exec 9>&-; exec "$TIMEOUT_CMD" -k 3 "$TIMEOUT" "${cmd[@]}" )
  else ( trap '' INT; exec 9>&-; bounded_fallback "$TIMEOUT" "${cmd[@]}" ); fi
}
first_line() { local s="$1"; s="${s%%$'\n'*}"; printf '%s' "${s:0:300}"; }
# last meaningful error line (git prints "fatal:/error:" last)
err_line() {
  local s="$1" l r=""
  while IFS= read -r l; do case "$l" in fatal:*|error:*|*"Could not"*|*"could not"*) r="$l" ;; esac; done <<<"$s"
  [ -n "$r" ] || r="$(first_line "$s")"
  printf '%s' "${r:0:300}"
}
stash_count() { local n; n=$(g "$1" rev-list --walk-reflogs --count refs/stash 2>/dev/null) || n=0; printf '%s' "${n:-0}"; }
gitpath() { local fp; fp=$(g "$1" rev-parse --git-path "$2" 2>/dev/null); case "$fp" in /*) ;; *) fp="$1/$fp" ;; esac; printf '%s' "$fp"; }
op_in_progress() { # dir → prints the operation name, returns 0 when one is in progress
  local d="$1" p
  for p in rebase-merge rebase-apply; do [ -e "$(gitpath "$d" "$p")" ] && { echo rebase; return 0; }; done
  for p in MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD BISECT_LOG; do
    if [ -e "$(gitpath "$d" "$p")" ]; then
      case "$p" in MERGE_HEAD) echo merge ;; CHERRY_PICK_HEAD) echo cherry-pick ;; REVERT_HEAD) echo revert ;; *) echo bisect ;; esac
      return 0
    fi
  done
  return 1
}
index_locked() { [ -e "$(gitpath "$1" index.lock)" ]; }

# ── results ───────────────────────────────────────────────────────────────
R_PATH=(); R_STATUS=(); R_DETAIL=(); R_ORDER=0
CONFLICT_BLOCKS=()
INTERRUPTED=0
TOTAL_SEEN=0
rec() { # rel STATUS detail
  local rel="$1" st="$2" det="${3:-}"
  R_PATH+=("$rel"); R_STATUS+=("$st"); R_DETAIL+=("$det")
  R_ORDER=$((R_ORDER+1))
  local line
  if [ "$USE_ICONS" = 1 ]; then
    line=$(printf '%s%s %-12s%s %s%s' "$(color_for "$st")" "$(icon_for "$st")" "$st" "$C_RESET" "$rel" "${det:+  $C_DIM($det)$C_RESET}")
  else
    line=$(printf '[%3d] %-12s %s%s' "$R_ORDER" "$st" "$rel" "${det:+  ($det)}")
  fi
  case "$st" in
    CONFLICT|FAILED) printf '%s\n' "$line" ;;
    *) say "$line" ;;
  esac
}

# ── snapshot ──────────────────────────────────────────────────────────────
STATE_DIR=""; SNAP=""
snapshot_init() {
  local base="${UPDATE_STATE_DIR:-${XDG_STATE_HOME:-${HOME:-}/.local/state}/constitution-update}"
  [ -n "$base" ] && [ "$base" != "/.local/state/constitution-update" ] || { warn "update.sh: cannot determine a state directory (HOME unset); set UPDATE_STATE_DIR"; return 1; }
  ( umask 077; mkdir -p -- "$base" ) 2>/dev/null || { warn "update.sh: cannot create state dir $(san "$base")"; return 1; }
  chmod 700 -- "$base" 2>/dev/null
  STATE_DIR="$base"
  SNAP="$STATE_DIR/$(date -u +%Y%m%dT%H%M%SZ)-$$.jsonl"
  ( umask 077; : >"$SNAP" ) 2>/dev/null && chmod 600 -- "$SNAP" 2>/dev/null || { warn "update.sh: cannot write snapshot $(san "$SNAP")"; return 1; }
  return 0
}
snapshot_add() { # rel abs head branch stashn
  [ -n "$SNAP" ] || return 0
  printf '{"repo":"%s","path":"%s","head":"%s","branch":"%s","stash_count":%s}\n' \
    "$(json_esc "$1")" "$(json_esc "$2")" "$(json_esc "$3")" "$(json_esc "$4")" "${5:-0}" >>"$SNAP" 2>/dev/null
}
do_restore() {
  [ -f "$RESTORE" ] || { warn "update.sh: snapshot not found: $(san "$RESTORE")"; return 2; }
  command -v python3 >/dev/null 2>&1 || { warn "update.sh: --restore needs python3 to read the snapshot"; return 2; }
  echo "# Snapshot: $(san "$RESTORE")"
  echo "# NOTHING below was run. Review each line; 'reset --hard' discards uncommitted work in that repository."
  echo "# Your uncommitted changes of the run are in 'git stash list' only when a stash conflict was reported."
  python3 -I - "$RESTORE" <<'PY'
import json, shlex, sys
for n, line in enumerate(open(sys.argv[1], encoding="utf-8"), 1):
    line = line.strip()
    if not line:
        continue
    try:
        d = json.loads(line)
    except ValueError:
        print("# line %d unreadable, skipped" % n)
        continue
    p = shlex.quote(d["path"])
    d["repo"] = str(d["repo"]).replace("\r", "\\r").replace("\n", "\\n")   # a comment must stay on one line
    if d.get("branch"):
        print("git -C %s checkout %s && git -C %s reset --hard %s   # %s" % (p, shlex.quote(d["branch"]), p, d["head"], d["repo"]))
    else:
        print("git -C %s checkout --detach %s   # %s (was detached)" % (p, d["head"], d["repo"]))
PY
  return 0
}

# ── lock ──────────────────────────────────────────────────────────────────
LOCK_DIR=""
acquire_lock() { # abs-root
  local key; key=$(printf '%s' "$1" | cksum | tr -d ' \t' | cut -c1-16)
  if command -v flock >/dev/null 2>&1; then
    exec 9>"$STATE_DIR/lock-$key" || return 1
    flock -n 9 || return 4
    return 0
  fi
  LOCK_DIR="$STATE_DIR/lock-$key.d"
  if mkdir "$LOCK_DIR" 2>/dev/null; then printf '%s\n' "$$" >"$LOCK_DIR/pid"; return 0; fi
  local op stale=0; op=$(cat "$LOCK_DIR/pid" 2>/dev/null)
  if [ -n "$op" ]; then
    kill -0 "$op" 2>/dev/null || stale=1
  elif [ -n "$(find "$LOCK_DIR" -maxdepth 0 -mmin +1 2>/dev/null)" ]; then
    stale=1    # no pid file and older than the grace minute: the run that created it died before writing its pid
  fi
  if [ "$stale" = 1 ]; then
    rm -f -- "${LOCK_DIR:?}/pid"; rmdir -- "$LOCK_DIR" 2>/dev/null
    if mkdir "$LOCK_DIR" 2>/dev/null; then printf '%s\n' "$$" >"$LOCK_DIR/pid"; return 0; fi
  fi
  return 4
}
release_lock() {
  if [ -n "$LOCK_DIR" ]; then rm -f -- "${LOCK_DIR:?}/pid"; rmdir -- "${LOCK_DIR:?}" 2>/dev/null; fi
}

on_signal() { INTERRUPTED=1; }

# ── per-repository logic ──────────────────────────────────────────────────
ROOT_ABS=""
CONST_HEAD_BEFORE=""   # root-level hook trigger bookkeeping

order_remotes() { # dir branch → remote names, preferred first
  local d="$1" br="$2" all pref first="" r seen=" "
  all=$(g "$d" remote 2>/dev/null)
  pref=""
  if [ -n "$br" ]; then pref=$(g "$d" config --get "branch.$br.remote" 2>/dev/null); fi
  [ "$pref" = "." ] && pref=""
  for r in $pref origin; do
    case "$seen" in *" $r "*) continue ;; esac
    if printf '%s\n' "$all" | grep -qx -- "$r"; then printf '%s\n' "$r"; seen="$seen$r "; fi
  done
  while IFS= read -r r; do
    [ -n "$r" ] || continue
    case "$seen" in *" $r "*) continue ;; esac
    printf '%s\n' "$r"; seen="$seen$r "
  done < <(printf '%s\n' "$all" | LC_ALL=C sort)
}
has_ref() { g "$1" rev-parse -q --verify "refs/remotes/$2^{commit}" >/dev/null 2>&1; }

# fetch_target DIR BRANCHES(space list) PREFERRED_BR → sets TARGET (ref), TARGET_REMOTE, TARGET_BRANCH, FETCH_NOTE
# Every remote is fetched (each bounded); the candidates are compared and the FRESHEST one wins: a remote whose branch
# is a descendant of the others. Diverging remotes are reported and the preferred one (the branch's own remote, then
# origin, then alphabetical) is used. A remote that fails is only a fallback problem unless none answers.
TARGET=""; TARGET_REMOTE=""; TARGET_BRANCH=""; FETCH_NOTE=""; FETCH_FAILS=""
fetch_target() {
  local d="$1" cands="$2" ubr="$3" r b out rc fails="" found i j first=""
  TARGET=""; TARGET_REMOTE=""; TARGET_BRANCH=""; FETCH_NOTE=""; FETCH_FAILS=""
  local remotes; remotes=$(order_remotes "$d" "$ubr")
  [ -n "$remotes" ] || { FETCH_FAILS="no remote configured"; return 3; }
  local -a refs=() rems=() brs=()
  for r in $remotes; do
    [ -n "$first" ] || first="$r"
    if [ "$NOFETCH" = 0 ] && [ "$DRY" = 0 ]; then
      out=$(gn "$d" fetch --no-recurse-submodules "$r" 2>&1); rc=$?
      if [ "$rc" -ne 0 ]; then
        if [ "$rc" = 124 ] || [ "$rc" = 137 ]; then fails="${fails:+$fails; }$r: timed out after ${TIMEOUT}s"
        else fails="${fails:+$fails; }$r: $(san "$(err_line "$out")")"; fi
        continue
      fi
    fi
    found=0
    for b in $cands; do
      if ! has_ref "$d" "$r/$b" && [ "$NOFETCH" = 0 ] && [ "$DRY" = 0 ]; then
        gn "$d" fetch --no-recurse-submodules "$r" "+refs/heads/$b:refs/remotes/$r/$b" >/dev/null 2>&1 || true
      fi
      if has_ref "$d" "$r/$b"; then refs+=("refs/remotes/$r/$b"); rems+=("$r"); brs+=("$b"); found=1; break; fi
    done
    [ "$found" = 1 ] || fails="${fails:+$fails; }$r: branch ${cands%% *} not found"
  done
  FETCH_FAILS="$fails"
  [ "${#refs[@]}" -gt 0 ] || return 1
  local best=0 bs cs
  for ((i=1;i<${#refs[@]};i++)); do
    cs=$(g "$d" rev-parse "${refs[$i]}" 2>/dev/null); bs=$(g "$d" rev-parse "${refs[$best]}" 2>/dev/null)
    [ "$cs" = "$bs" ] && continue
    if g "$d" merge-base --is-ancestor "${refs[$best]}" "${refs[$i]}" 2>/dev/null; then
      FETCH_NOTE="${FETCH_NOTE:+$FETCH_NOTE; }${rems[$i]} is ahead of ${rems[$best]}, using ${rems[$i]}"; best=$i
    fi
  done
  bs=$(g "$d" rev-parse "${refs[$best]}" 2>/dev/null)
  for ((j=0;j<${#refs[@]};j++)); do
    [ "$j" = "$best" ] && continue
    cs=$(g "$d" rev-parse "${refs[$j]}" 2>/dev/null); [ "$cs" = "$bs" ] && continue
    if ! g "$d" merge-base --is-ancestor "${refs[$j]}" "${refs[$best]}" 2>/dev/null && ! g "$d" merge-base --is-ancestor "${refs[$best]}" "${refs[$j]}" 2>/dev/null; then
      FETCH_NOTE="${FETCH_NOTE:+$FETCH_NOTE; }${rems[$j]} diverges from ${rems[$best]} (using ${rems[$best]})"
    fi
  done
  # shellcheck disable=SC2034  # TARGET_BRANCH is part of the fetch_target result
  TARGET="${refs[$best]}"; TARGET_REMOTE="${rems[$best]}"; TARGET_BRANCH="${brs[$best]}"
  if [ -n "$fails" ]; then
    if [ "${rems[$best]}" != "$first" ]; then FETCH_NOTE="via ${rems[$best]} after: $fails${FETCH_NOTE:+; $FETCH_NOTE}"
    else FETCH_NOTE="${FETCH_NOTE:+$FETCH_NOTE; }other remotes: $fails"; fi
  fi
  return 0
}

matches_only() { # rel → 0 when this repo is selected by --only
  [ -z "$ONLY" ] && return 0
  local o="${ONLY#./}"; o="${o%/}"
  [ "$o" = "." ] && return 0
  case "$1" in "$o"|"$o"/*) return 0 ;; esac
  return 1
}
is_ancestor_of_only() { # rel → 0 when rel is on the way to --only
  [ -z "$ONLY" ] && return 0
  local o="${ONLY#./}"; o="${o%/}"
  [ "$1" = "." ] && return 0
  case "$o" in "$1"/*) return 0 ;; esac
  return 1
}

# join_files "a\nb" → records separated by \036 (so a path can hold any character but a newline-free separator)
join_files() { local x; x=$(printf '%s' "$1" | tr '\n' '\036'); printf '%s' "${x%$'\036'}"; }
# blk REL KIND FILES DIR PRE ON → one conflict block (fields separated by \037)
blk() { local rel="${1//$'\n'/ }"; CONFLICT_BLOCKS+=("$(printf '%s\037%s\037%s\037%s\037%s\037%s' "$rel" "$2" "$3" "$4" "$5" "${6:-}")"); }
unmerged_files() { g "$1" -c core.quotepath=off diff --name-only --diff-filter=U 2>/dev/null; }
# merge_tree_ok DIR → 0 when this git has `merge-tree --write-tree` (git >= 2.38); UPDATE_ASSUME_NO_MERGE_TREE=1 simulates a git without it
merge_tree_ok() { [ -z "${UPDATE_ASSUME_NO_MERGE_TREE:-}" ] && g "$1" merge-tree --write-tree HEAD HEAD >/dev/null 2>&1; }

# process_repo REL ABS KIND(own|third) PINNED
process_repo() {
  local rel="$1" d="$2" kind="$3" pinned="$4"
  TOTAL_SEEN=$((TOTAL_SEEN+1))
  local op
  if op=$(op_in_progress "$d"); then rec "$rel" SKIPPED "a $op is in progress here; finish or abort it, then re-run"; return; fi
  if index_locked "$d"; then rec "$rel" SKIPPED "index.lock is held (another git process, or a stale lock); state unchanged"; return; fi
  if [ -n "$(unmerged_files "$d")" ]; then rec "$rel" SKIPPED "unmerged files present; resolve them first"; return; fi
  local pre brn dirty="" shallow=""
  pre=$(g "$d" rev-parse -q --verify HEAD 2>/dev/null) || { rec "$rel" SKIPPED "no commits yet (unborn HEAD)"; return; }
  brn=$(g "$d" symbolic-ref -q --short HEAD 2>/dev/null) || brn=""
  [ "$(g "$d" rev-parse --is-shallow-repository 2>/dev/null)" = true ] && shallow=" (shallow)"
  [ -n "$(g "$d" status --porcelain --ignore-submodules=all --untracked-files=no 2>/dev/null)" ] && dirty=1

  if [ "$kind" = third ]; then process_third "$rel" "$d" "$pre" "$pinned" "$dirty" "$shallow"; return; fi

  # candidate branches and the branch's own upstream name
  local ubr="" cands="" mref
  if [ -n "$brn" ]; then
    mref=$(g "$d" config --get "branch.$brn.merge" 2>/dev/null)
    ubr="$brn"
    cands="${mref#refs/heads/}"; [ -n "$cands" ] || cands="$brn"
  else
    cands="$BRANCH_DEFAULT"; [ "$BRANCH_DEFAULT" = main ] && cands="main master"
  fi
  if ! fetch_target "$d" "$cands" "$ubr"; then
    if [ -z "$(g "$d" remote 2>/dev/null)" ]; then rec "$rel" SKIPPED "no remote configured"; return; fi
    if [ "$NOFETCH" = 1 ] || [ "$DRY" = 1 ]; then rec "$rel" SKIPPED "no cached remote-tracking ref for ${cands%% *}; run without --no-fetch/--dry-run"; return; fi
    case "$FETCH_FAILS" in
      *"not found"*) if ! printf '%s' "$FETCH_FAILS" | grep -qE 'timed out|fatal|error|unable|Could not|resolve|refused|denied'; then
                       rec "$rel" SKIPPED "no upstream branch ${cands%% *} on any remote"; return; fi ;;
    esac
    rec "$rel" FAILED "could not update, local state unchanged: $FETCH_FAILS"; return
  fi
  local ahead behind
  if ! g "$d" merge-base HEAD "$TARGET" >/dev/null 2>&1; then
    if [ -n "$shallow" ] && [ "$NOFETCH" = 0 ] && [ "$DRY" = 0 ]; then
      gn "$d" fetch --no-recurse-submodules --unshallow "$TARGET_REMOTE" >/dev/null 2>&1 || gn "$d" fetch --no-recurse-submodules --deepen=100000 "$TARGET_REMOTE" >/dev/null 2>&1 || true
    fi
    g "$d" merge-base HEAD "$TARGET" >/dev/null 2>&1 || { rec "$rel" FAILED "no common history with ${TARGET#refs/remotes/}${shallow}; state unchanged"; return; }
  fi
  ahead=$(g "$d" rev-list --count "$TARGET..HEAD" 2>/dev/null) || ahead=0
  behind=$(g "$d" rev-list --count "HEAD..$TARGET" 2>/dev/null) || behind=0
  local cls note=""; cls=$(classify_counts "$ahead" "$behind")
  [ -n "$FETCH_NOTE" ] && note=", $FETCH_NOTE"
  local on="${TARGET#refs/remotes/}"
  case "$cls" in
    UP-TO-DATE)
      if [ "$ahead" -gt 0 ]; then rec "$rel" UP-TO-DATE "$on; $(plural "$ahead") local, not on upstream$note"
      else rec "$rel" UP-TO-DATE "$on$note"; fi
      return ;;
  esac
  # A detached HEAD is never rebased into COPIES of pushed commits. Its local commits are those on NO remote ref; when
  # every commit that is not on the target is such a commit, the rebase replays only those (as for a branch). When the
  # HEAD is on another remote branch (pushed commits that are not on the target), only a fast-forward is done.
  if [ -z "$brn" ] && [ "$cls" = REBASE ]; then
    local unp; unp=$(g "$d" rev-list --count HEAD --not --remotes 2>/dev/null) || unp=0
    if [ "$unp" -ne "$ahead" ]; then
      rec "$rel" SKIPPED "detached HEAD ${pre:0:7} is on another remote branch but not on $on ($(plural $((ahead-unp))) of it already pushed elsewhere); only a fast-forward is done. Check out a branch to rebase"; return
    fi
  fi
  # Local MERGE commits: `rebase --rebase-merges` re-creates a merge commit by re-merging, which silently DROPS any manual
  # change made inside it. The result is verified against a plain merge below; without `merge-tree --write-tree` it is not attempted.
  local nmerges=0 expect=""
  [ "$cls" = REBASE ] && nmerges=$(g "$d" rev-list --merges --count "$TARGET..HEAD" 2>/dev/null)
  case "$nmerges" in ''|*[!0-9]*) nmerges=0 ;; esac
  if [ "$nmerges" -gt 0 ]; then
    if ! merge_tree_ok "$d"; then
      rec "$rel" SKIPPED "$(plural "$nmerges" | sed 's/commit/merge commit/') among the local commits; this git has no 'merge-tree --write-tree' (git < 2.38) to verify a rebase of merges, so none is attempted. Merge instead: git -C $(printf '%q' "$d") merge --no-ff $on"
      return
    fi
    expect=$(g "$d" merge-tree --write-tree "$TARGET" "$pre" 2>/dev/null) && expect="${expect%%$'\n'*}" || expect=""
  fi
  if [ "$DRY" = 1 ]; then
    local d2=""; [ -n "$dirty" ] && d2="; local changes would be stashed and re-applied"
    if [ "$cls" = UPDATE ]; then rec "$rel" WOULD-UPDATE "fast-forward $(plural "$behind") to $on$d2"
    else rec "$rel" WOULD-REBASE "$(plural "$ahead") local on top of $(plural "$behind") from $on$d2"; fi
    return
  fi
  [ "$INTERRUPTED" = 1 ] && return
  # safety snapshot BEFORE the first change of this repository
  local sc_pre; sc_pre=$(stash_count "$d")
  snapshot_add "$rel" "$d" "$pre" "$brn" "$sc_pre"
  local out rc
  out=$(g "$d" -c rebase.updateRefs=false rebase --autostash --rebase-merges "$TARGET" 2>&1); rc=$?
  if [ "$rc" -eq 0 ]; then
    local post sc_post unmerged
    post=$(g "$d" rev-parse -q --verify HEAD 2>/dev/null)
    sc_post=$(stash_count "$d")
    unmerged=$(unmerged_files "$d")
    if [ "$sc_post" -gt "$sc_pre" ] || [ -n "$unmerged" ]; then
      local files="${unmerged//$'\n'/, }"
      rec "$rel" CONFLICT "rebased, but re-applying your uncommitted changes conflicted: ${files:-see git status}"
      blk "$rel" stash "$(join_files "$unmerged")" "$d" "$pre" "$on"
      return
    fi
    if [ "$nmerges" -gt 0 ]; then
      local ptree; ptree=$(g "$d" rev-parse -q --verify 'HEAD^{tree}' 2>/dev/null)
      if [ -z "$expect" ] || [ "$ptree" != "$expect" ]; then
        # the rebased tree is not the plain merge of both sides: manual changes in a local merge commit were dropped. Undo.
        local rout rrc; rout=$(g "$d" reset --keep "$pre" 2>&1); rrc=$?
        local p2 sc2; p2=$(g "$d" rev-parse -q --verify HEAD 2>/dev/null); sc2=$(stash_count "$d")
        if [ "$rrc" -eq 0 ] && [ "$p2" = "$pre" ] && [ "$sc2" = "$sc_pre" ] && ! op_in_progress "$d" >/dev/null; then
          rec "$rel" CONFLICT "rebasing onto $on would drop manual changes made inside a local merge commit (the result differs from a plain merge of both sides); undone, state restored"
          blk "$rel" evilmerge "" "$d" "$pre" "$on"
        else
          rec "$rel" CONFLICT "rebasing onto $on dropped manual changes made inside a local merge commit and the UNDO FAILED (HEAD ${p2:0:7}, expected ${pre:0:7}): $(san "$(err_line "$rout")")"
          blk "$rel" unrestored "" "$d" "$pre" "$on"
        fi
        return
      fi
    fi
    if [ "$cls" = UPDATE ]; then rec "$rel" UPDATED "$(plural "$behind") from $on, ${pre:0:7}..${post:0:7}${dirty:+; local changes kept}$note"
    else rec "$rel" REBASED "$(plural "$ahead") local on top of $(plural "$behind") from $on, ${pre:0:7}..${post:0:7}${dirty:+; local changes kept}$note"; fi
    return
  fi
  # failure: a rebase in progress = conflict → abort and restore
  if op=$(op_in_progress "$d") && [ "$op" = rebase ]; then
    local files
    files=$(unmerged_files "$d")
    local abort_out; abort_out=$(g "$d" rebase --abort 2>&1); local arc=$?
    local post sc_post; post=$(g "$d" rev-parse -q --verify HEAD 2>/dev/null); sc_post=$(stash_count "$d")
    local restored=1
    [ "$arc" -eq 0 ] && [ "$post" = "$pre" ] && [ "$sc_post" = "$sc_pre" ] && ! op_in_progress "$d" >/dev/null || restored=0
    local fl="${files//$'\n'/, }"
    if [ "$restored" = 1 ]; then
      rec "$rel" CONFLICT "rebase onto $on conflicts in: ${fl:-unknown files}; aborted, state restored"
      blk "$rel" rebase "$(join_files "$files")" "$d" "$pre" "$on"
    else
      rec "$rel" CONFLICT "rebase onto $on conflicts in: ${fl:-unknown files}; ABORT DID NOT FULLY RESTORE (HEAD ${post:0:7}, expected ${pre:0:7}, stash $sc_post/$sc_pre): $(san "$(err_line "$abort_out")")"
      blk "$rel" unrestored "$(join_files "$files")" "$d" "$pre" "$on"
    fi
    return
  fi
  rec "$rel" FAILED "rebase did not start, state unchanged: $(san "$(err_line "$out")")"
}

process_third() { # rel d pre pinned dirty shallow
  local rel="$1" d="$2" pre="$3" pinned="$4" dirty="$5" shallow="$6"
  if [ -z "$pinned" ]; then rec "$rel" SKIPPED "third-party: no pinned ref recorded by the parent"; return; fi
  if [ "$pre" = "$pinned" ]; then rec "$rel" UP-TO-DATE "third-party, at pinned ${pinned:0:7}${shallow}"; return; fi
  if ! g "$d" cat-file -e "$pinned^{commit}" 2>/dev/null; then
    if [ "$NOFETCH" = 1 ] || [ "$DRY" = 1 ]; then rec "$rel" SKIPPED "third-party: pinned ${pinned:0:7} not present locally (no fetch)"; return; fi
    local r out rc ok=0 fails=""
    for r in $(order_remotes "$d" ""); do
      out=$(gn "$d" fetch --no-recurse-submodules "$r" 2>&1); rc=$?
      if [ "$rc" -eq 0 ] && g "$d" cat-file -e "$pinned^{commit}" 2>/dev/null; then ok=1; break; fi
      fails="${fails:+$fails; }$r: $([ "$rc" -eq 0 ] && echo 'commit not found' || san "$(err_line "$out")")"
    done
    if [ "$ok" = 0 ]; then rec "$rel" FAILED "could not fetch pinned ${pinned:0:7}, local state unchanged: ${fails:-no remote}"; return; fi
  fi
  if [ -n "$dirty" ]; then rec "$rel" SKIPPED "third-party: local changes present; not moved to pinned ${pinned:0:7}"; return; fi
  if g "$d" merge-base --is-ancestor "$pinned" "$pre" 2>/dev/null; then
    rec "$rel" SKIPPED "third-party: checkout is ahead of the pinned ${pinned:0:7} (left as is)"; return
  fi
  if ! g "$d" merge-base --is-ancestor "$pre" "$pinned" 2>/dev/null; then
    rec "$rel" SKIPPED "third-party: checkout diverged from pinned ${pinned:0:7} (left as is)"; return
  fi
  if [ "$DRY" = 1 ]; then rec "$rel" WOULD-UPDATE "third-party: move ${pre:0:7} to pinned ${pinned:0:7}"; return; fi
  [ "$INTERRUPTED" = 1 ] && return
  snapshot_add "$rel" "$d" "$pre" "$(g "$d" symbolic-ref -q --short HEAD 2>/dev/null)" 0
  local out rc
  out=$(g "$d" checkout --detach "$pinned" 2>&1); rc=$?
  if [ "$rc" -eq 0 ]; then rec "$rel" UPDATED "third-party: pinned ${pre:0:7}..${pinned:0:7}"
  else rec "$rel" FAILED "could not check out pinned ${pinned:0:7}, state unchanged: $(san "$(err_line "$out")")"; fi
}

# ── recursion ─────────────────────────────────────────────────────────────
# manifest_flags DIR SUBPATH → "<recursive_init> <third_party>" ("-" = not stated) from DIR/helix-deps.yaml for the dep
# whose `path` is SUBPATH (a dep without `path` is matched by `name`). Plain-text read of the §11.4.31 strings-only schema.
manifest_flags() {
  local f="$1/helix-deps.yaml"
  [ -f "$f" ] || { printf '%s' '- -'; return 0; }
  awk -v want="$2" '
    function strip(s) { sub(/^[^:]*:[ \t]*/, "", s); sub(/[ \t]+#.*$/, "", s); gsub(/\r/, "", s); sub(/^[ \t"\047]+/, "", s); sub(/[ \t"\047]+$/, "", s); return tolower(s) }
    function flush(   b) {
      if (!inent || done) return
      b = w; sub(/.*\//, "", b)
      if ((path != "" && path == w) || (path == "" && (name == w || name == b))) { res = (rec == "" ? "-" : rec) " " (third == "" ? "-" : third); done = 1 }
    }
    BEGIN { w = tolower(want) }
    { line = $0
      if (line ~ /^[ \t]*-[ \t]+[A-Za-z_]+:/) { flush(); inent = 1; name = ""; path = ""; rec = ""; third = ""; sub(/^[ \t]*-[ \t]+/, "", line) }
      else if (line ~ /^[^ \t#-]/) { flush(); inent = 0 }
      if (inent) {
        if (line ~ /^[ \t]*name:/) name = strip(line)
        else if (line ~ /^[ \t]*path:/) path = strip(line)
        else if (line ~ /^[ \t]*recursive_init:/) rec = strip(line)
        else if (line ~ /^[ \t]*third_party:/) third = strip(line)
      } }
    END { flush(); print (res == "" ? "- -" : res) }' "$f" 2>/dev/null
}

VISITED=" "
walk_repo() { # rel abs kind pinned depth norec
  local rel="$1" d="$2" kind="$3" pinned="$4" depth="$5" norec="${6:-0}"
  [ "$INTERRUPTED" = 1 ] && return
  local real; real=$(cd "$d" 2>/dev/null && pwd -P) || return
  case "$VISITED" in *" $real "*) return ;; esac
  VISITED="$VISITED$real "
  if matches_only "$rel"; then process_repo "$rel" "$d" "$kind" "$pinned"; fi
  [ "$INTERRUPTED" = 1 ] && return
  [ "$depth" -ge "$MAXDEPTH" ] && { [ -f "$d/.gitmodules" ] && say "  (max depth $MAXDEPTH reached below $rel)"; return; }
  [ -f "$d/.gitmodules" ] || return
  local line key sp name subs=()
  while IFS= read -r line; do
    key="${line%% *}"; sp="${line#* }"
    name="${key#submodule.}"; name="${name%.path}"
    subs+=("$name"$'\t'"$sp")
  done < <(g "$d" config -f .gitmodules --get-regexp '^submodule\..*\.path$' 2>/dev/null)
  local ent
  for ent in ${subs[@]+"${subs[@]}"}; do
    [ "$INTERRUPTED" = 1 ] && return
    name="${ent%%$'\t'*}"; sp="${ent#*$'\t'}"
    local srel; if [ "$rel" = "." ]; then srel="$sp"; else srel="$rel/$sp"; fi
    if ! matches_only "$srel" && ! is_ancestor_of_only "$srel"; then continue; fi
    local sabs="$d/$sp" spin skind mf mrec mthird
    spin=$(g "$d" ls-tree HEAD -- "$sp" 2>/dev/null | awk '$1=="160000"{print $3}')
    if [ -z "$spin" ]; then continue; fi    # declared in .gitmodules but not recorded by HEAD: nothing to follow
    # helix-deps.yaml of the parent (canon §11.4.28(C), §11.4.31): `third_party: true` = not ours to initialise,
    # `recursive_init: false` = initialise this repository but not the submodules nested below it.
    mf=$(manifest_flags "$d" "$sp"); mrec="${mf%% *}"; mthird="${mf##* }"
    if [ ! -e "$sabs/.git" ]; then
      if [ "$INIT" = 0 ] || [ "$DRY" = 1 ]; then
        matches_only "$srel" && rec "$srel" SKIPPED "submodule not checked out$([ "$DRY" = 1 ] && echo ' (dry-run: would initialise at recorded commit)')"
        continue
      fi
      if [ "$INITTP" = 0 ] && [ "$mthird" = true ]; then
        matches_only "$srel" && rec "$srel" SKIPPED "third-party per helix-deps.yaml: not initialised (--init-third-party initialises it)"
        continue
      fi
      if [ "$INITTP" = 0 ] && [ "$norec" = 1 ]; then
        matches_only "$srel" && rec "$srel" SKIPPED "not initialised: $rel is recursive_init: false in helix-deps.yaml (--init-third-party overrides)"
        continue
      fi
      local iout irc
      iout=$(gn "$d" submodule update --init -- "$sp" 2>&1); irc=$?
      if [ "$irc" -ne 0 ] || [ ! -e "$sabs/.git" ]; then
        matches_only "$srel" && rec "$srel" FAILED "could not initialise submodule, nothing changed: $(san "$(err_line "$iout")")"
        continue
      fi
      say "  initialised $srel at its recorded commit"
    fi
    if [ "$kind" = third ]; then skind=third
    else
      # own-org = the DECLARED url (.gitmodules) names an own org/repo and the manifest does not say third_party: true.
      # The remotes of the checkout are not consulted: a fork remote added to a third-party checkout does not change its class.
      skind=third
      local u; u=$(g "$d" config -f .gitmodules --get "submodule.$name.url" 2>/dev/null)
      if [ "$mthird" != true ] && is_own_url "$u"; then skind=own; fi
    fi
    local cnorec=0; [ "$mrec" = false ] && cnorec=1
    walk_repo "$srel" "$sabs" "$skind" "$spin" $((depth+1)) "$cnorec"
  done
}

# parent pointers that differ from what the parent records (after the run), with advice that never invites recording
# an older pin or a commit that exists only on this machine
pointer_report() { # rel abs
  local rel="$1" d="$2" l
  [ -f "$d/.gitmodules" ] || return 0
  while IFS= read -r l; do
    case "$l" in :160000\ 160000*) ;; *) continue ;; esac
    local meta="${l%%$'\t'*}" p="${l#*$'\t'}" oldf newf adv="" cd
    cd="$d/$p"; set -- $meta; oldf="$3"; newf="$4"
    case "$newf" in 0000000*) newf=$(g "$cd" rev-parse -q --verify HEAD 2>/dev/null); newf="${newf:-unknown}" ;; esac
    if [ "$newf" != unknown ] && [ -e "$cd/.git" ]; then
      if g "$cd" cat-file -e "$oldf^{commit}" 2>/dev/null; then
        if g "$cd" merge-base --is-ancestor "$newf" "$oldf" 2>/dev/null; then adv="  <-- OLDER than the recorded pin: do not record this"
        elif ! g "$cd" merge-base --is-ancestor "$oldf" "$newf" 2>/dev/null; then adv="  <-- DIVERGED from the recorded pin: do not record this without checking"; fi
      fi
      if [ -z "$adv" ] && [ -n "$(g "$cd" rev-list -n1 "$newf" --not --remotes 2>/dev/null)" ]; then adv="  <-- not on any remote yet: push it before anyone records it"; fi
    fi
    POINTERS+=("$([ "$rel" = . ] && echo "$p" || echo "$rel/$p"): recorded ${oldf:0:7}, checked out ${newf:0:7}  [in $rel]$adv")
  done < <(g "$d" diff-index HEAD 2>/dev/null)
  local sp
  while IFS= read -r l; do
    sp="${l#* }"
    [ -e "$d/$sp/.git" ] && pointer_report "$([ "$rel" = . ] && echo "$sp" || echo "$rel/$sp")" "$d/$sp"
  done < <(g "$d" config -f .gitmodules --get-regexp '^submodule\..*\.path$' 2>/dev/null)
}
POINTERS=()

# hook_declares_project_root TEXT → 0 when a "# HELIX_HOOK_CAPABILITIES:" line declares project-root (same rule as update_constitution.sh)
hook_declares_project_root() {
  local LC_ALL=C l re='^#[[:space:]]*HELIX_HOOK_CAPABILITIES:([^[:cntrl:]]*[[:space:]])?project-root([[:space:]]|$)'
  while IFS= read -r l; do [[ $l =~ $re ]] && return 0; done <<<"$1"
  return 1
}

find_constitution() { # → dir holding scripts/post_update_hook.sh
  local c
  for c in "$ROOT_ABS" "$ROOT_ABS/submodules/constitution" "$ROOT_ABS/constitution"; do
    [ -f "$c/scripts/post_update_hook.sh" ] && { printf '%s' "$c"; return 0; }
  done
  return 1
}

# tally → counts of the results so far (called before the hook decision and again for the summary)
UPD_C_CF=0; UPD_C_FL=0; UPD_C_UP=0; UPD_C_UT=0; UPD_C_RB=0; UPD_C_SK=0; UPD_C_W=0
tally() {
  local i n=${#R_PATH[@]}
  UPD_C_CF=0; UPD_C_FL=0; UPD_C_UP=0; UPD_C_UT=0; UPD_C_RB=0; UPD_C_SK=0; UPD_C_W=0
  for ((i=0;i<n;i++)); do
    case "${R_STATUS[$i]}" in
      UPDATED) UPD_C_UP=$((UPD_C_UP+1)) ;; UP-TO-DATE) UPD_C_UT=$((UPD_C_UT+1)) ;; REBASED) UPD_C_RB=$((UPD_C_RB+1)) ;;
      CONFLICT) UPD_C_CF=$((UPD_C_CF+1)) ;; SKIPPED) UPD_C_SK=$((UPD_C_SK+1)) ;; FAILED) UPD_C_FL=$((UPD_C_FL+1)) ;;
      WOULD-*) UPD_C_W=$((UPD_C_W+1)) ;;
    esac
  done
}
shq() { printf '%q' "$1"; }

print_summary() {
  local i n=${#R_PATH[@]}
  tally
  local c_up=$UPD_C_UP c_ut=$UPD_C_UT c_rb=$UPD_C_RB c_cf=$UPD_C_CF c_sk=$UPD_C_SK c_fl=$UPD_C_FL c_w=$UPD_C_W
  if [ "$QUIET" = 0 ]; then
    echo
    echo "${C_BOLD}Summary${C_RESET}$([ "$DRY" = 1 ] && echo ' (dry-run: nothing was changed)')"
    printf '  %-12s %s\n' STATUS REPOSITORY
    for ((i=0;i<n;i++)); do
      printf '  %s%-12s%s %s%s\n' "$(color_for "${R_STATUS[$i]}")" "${R_STATUS[$i]}" "$C_RESET" "${R_PATH[$i]}" "${R_DETAIL[$i]:+  (${R_DETAIL[$i]})}"
    done
  fi
  if [ "${#POINTERS[@]}" -gt 0 ] && [ "$DRY" = 0 ] && [ "$QUIET" = 0 ]; then
    echo
    echo "Submodule pointers that now differ from what their parent records (expected after an update; this script"
    echo "never commits). Record a pointer in the parent only when it is a PUSHED commit that is not older than the"
    echo "recorded one; entries marked with <-- should not be recorded as they are:"
    local p; for p in "${POINTERS[@]}"; do echo "  - $p"; done
  fi
  if [ "${#CONFLICT_BLOCKS[@]}" -gt 0 ]; then
    echo
    echo "${C_RED}${C_BOLD}CONFLICTS need your attention${C_RESET}"
    local b rel kind files dir pre on fl f x qd; local -a fa
    for b in "${CONFLICT_BLOCKS[@]}"; do
      IFS=$'\037' read -r rel kind files dir pre on <<<"$b"
      fl="${files//$'\036'/, }"; qd=$(shq "$dir")
      echo "  $rel"
      case "$kind" in
        rebase)
          echo "    files: $fl"
          echo "    your repository is back in its pre-update state (HEAD ${pre:0:7}). To resolve by hand:"
          echo "      git -C $qd fetch && git -C $qd rebase --autostash $on"
          echo "      # fix the files above, then: git add <files> && git rebase --continue"
          echo "      # to give up on that rebase: git rebase --abort" ;;
        stash)
          echo "    files: $fl"
          echo "    the rebase succeeded; your uncommitted changes are SAFE in 'git stash list' (stash@{0})."
          echo "    resolve the conflict markers in the files above, then: git -C $qd add <files> && git -C $qd reset -q && git -C $qd stash drop"
          fa=(); IFS=$'\036' read -r -a fa <<<"$files"; f=""
          for x in ${fa[@]+"${fa[@]}"}; do f="$f $(shq "$x")"; done
          echo "    or discard the merge attempt and retry: git -C $qd checkout HEAD --$f && git -C $qd stash pop" ;;
        evilmerge)
          echo "    a local merge commit of yours contains manual changes (conflict resolutions or edits made while merging)."
          echo "    'rebase --rebase-merges' re-creates merge commits by merging again and would have dropped those manual changes,"
          echo "    so it was undone: your repository is back in its pre-update state (HEAD ${pre:0:7}). To bring in upstream safely, merge:"
          echo "      git -C $qd merge --no-ff $on" ;;
        *)
          echo "    files: $fl"
          echo "    the automatic abort did not restore everything; nothing was discarded. Inspect: git -C $qd status; git -C $qd stash list"
          echo "    pre-update HEAD was $pre (see the snapshot: $SNAP)" ;;
      esac
    done
  fi
  echo
  local tag=OK
  [ "$c_fl" -gt 0 ] && tag=FAILED
  [ "$c_cf" -gt 0 ] && tag=CONFLICT
  [ "$INTERRUPTED" = 1 ] && tag=INTERRUPTED
  printf 'RESULT: %s  repositories=%d updated=%d rebased=%d up-to-date=%d conflict=%d skipped=%d failed=%d%s elapsed=%ss\n' \
    "$tag" "$n" "$c_up" "$c_rb" "$c_ut" "$c_cf" "$c_sk" "$c_fl" "$([ "$DRY" = 1 ] && printf ' would=%d' "$c_w")" "$SECONDS"
  [ -n "$SNAP" ] && [ "$DRY" = 0 ] && [ -s "$SNAP" ] && echo "snapshot: $SNAP  (restore commands: update.sh --restore <file>; printed, never run)"
}

main() {
  parse_args "$@"; local prc=$?
  [ "$prc" -eq 10 ] && return 0
  [ "$prc" -ne 0 ] && return "$prc"
  setup_color
  if [ -n "$RESTORE" ]; then do_restore; return $?; fi
  command -v git >/dev/null 2>&1 || { warn "update.sh: git not found"; return 2; }
  if [ -z "$ROOT" ]; then ROOT="$(cd "$(dirname "$UPD_SELF")/.." && pwd)" || return 2; fi
  [ -d "$ROOT" ] || { warn "update.sh: --root is not a directory: $(san "$ROOT")"; return 2; }
  ROOT_ABS=$(cd "$ROOT" && pwd -P) || return 2
  local top; top=$(g "$ROOT_ABS" rev-parse --show-toplevel 2>/dev/null) || { warn "update.sh: not a git repository: $(san "$ROOT_ABS")"; return 2; }
  [ "$(cd "$top" && pwd -P)" = "$ROOT_ABS" ] || { warn "update.sh: --root must be the top of a repository (top is $(san "$top"))"; return 2; }
  if [ -n "$ONLY" ]; then
    local o="${ONLY#./}"; o="${o%/}"
    case "$o" in /*|*..*) warn "update.sh: --only must be a relative path inside the root"; return 2 ;; esac
  fi
  say "${C_BOLD}Constitution update${C_RESET}: $(san "$ROOT_ABS")$([ "$DRY" = 1 ] && echo '  [dry-run]')$([ "$NOFETCH" = 1 ] && echo '  [no-fetch]')"
  say "  policy: own-org repositories are rebased onto upstream; third-party submodules stay at their pinned ref; nothing is pushed"
  if [ -z "$TIMEOUT_CMD" ]; then warn "update.sh: neither 'timeout' nor 'gtimeout' found: using the built-in watchdog (a hung fetch is killed after ${TIMEOUT}s; a helper process git started may outlive it)"; fi

  if [ "$DRY" = 0 ]; then
    snapshot_init || return 1
    acquire_lock "$ROOT_ABS"; local lrc=$?
    if [ "$lrc" -eq 4 ]; then warn "update.sh: another update run holds the lock for $(san "$ROOT_ABS"); nothing was done"; return 4; fi
    [ "$lrc" -eq 0 ] || { warn "update.sh: cannot take the lock"; return 1; }
    trap on_signal INT TERM HUP
    trap release_lock EXIT
  fi

  local cdir; cdir=$(find_constitution) || cdir=""
  [ -n "$cdir" ] && CONST_HEAD_BEFORE=$(g "$cdir" rev-parse -q --verify HEAD 2>/dev/null)
  walk_repo "." "$ROOT_ABS" own "" 0
  [ "$DRY" = 0 ] && pointer_report "." "$ROOT_ABS"

  tally    # the conflict state is known BEFORE the hook decision (it used to be computed after, so the guard never held)
  if [ "$HOOK" = 1 ] && [ "$DRY" = 0 ] && [ "$INTERRUPTED" = 0 ] && [ -n "$cdir" ]; then
    local after; after=$(g "$cdir" rev-parse -q --verify HEAD 2>/dev/null)
    if [ -n "$CONST_HEAD_BEFORE" ] && [ "$after" != "$CONST_HEAD_BEFORE" ]; then
      if [ "$UPD_C_CF" -gt 0 ]; then
        say "  scripts/post_update_hook.sh NOT run: $UPD_C_CF conflict(s) reported; resolve them and run it again (the constitution moved ${CONST_HEAD_BEFORE:0:7}..${after:0:7})"
      else
        say "  running scripts/post_update_hook.sh (the constitution moved ${CONST_HEAD_BEFORE:0:7}..${after:0:7})"
        # CONST_DIR / PROJECT_ROOT come from the paths resolved here, never from the caller's environment (an exported
        # value would point the hook at another project). A hook that declares the `project-root` capability also gets
        # --project-root; a hook of a repository that IS the constitution gets no PROJECT_ROOT (it derives its owner itself).
        local hrc hhead; local -a hargs=()
        hhead=$(head -n 80 -- "$cdir/scripts/post_update_hook.sh" 2>/dev/null)
        if [ "$cdir" != "$ROOT_ABS" ] && hook_declares_project_root "$hhead"; then hargs=(--project-root "$ROOT_ABS"); fi
        (
          cd "$ROOT_ABS" || exit 1
          for v in ${!GIT_*}; do case "$v" in GIT_CONFIG_GLOBAL|GIT_CONFIG_SYSTEM|GIT_CONFIG_NOSYSTEM|GIT_CEILING_DIRECTORIES|GIT_AUTHOR_*|GIT_COMMITTER_*|GIT_SSL_CAINFO|GIT_SSL_CAPATH|GIT_ALLOW_PROTOCOL|GIT_PROTOCOL_FROM_USER|GIT_TERMINAL_PROMPT|GIT_SSH|GIT_SSH_COMMAND) ;; *) unset "$v" ;; esac; done
          unset PROJECT_ROOT CONST_DIR
          export CONST_DIR="$cdir" CONSTITUTION_JEV_HOOK="${CONSTITUTION_JEV_HOOK:-off}"
          [ "$cdir" != "$ROOT_ABS" ] && export PROJECT_ROOT="$ROOT_ABS"
          exec 9>&-
          bash "$cdir/scripts/post_update_hook.sh" ${hargs[@]+"${hargs[@]}"}
        ) >&2
        hrc=$?
        [ "$hrc" -eq 0 ] || warn "update.sh: post_update_hook.sh exited $hrc; the update itself is kept"
      fi
    fi
  fi

  print_summary
  [ "$INTERRUPTED" = 1 ] && return 130
  [ "$UPD_C_CF" -gt 0 ] && return 3
  [ "$UPD_C_FL" -gt 0 ] && return 1
  return 0
}

if [ "$UPD_SOURCED" = 0 ]; then main "$@"; exit $?; fi
