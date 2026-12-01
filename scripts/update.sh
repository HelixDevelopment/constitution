#!/usr/bin/env bash
# update.sh — rebase-based, recursive update of a constitution checkout and ALL of its submodules.
#
# ── Usage ─────────────────────────────────────────────────────────────────
#   bash scripts/update.sh [--root DIR] [--dry-run] [--no-fetch] [--only PATH] [--timeout SEC]
#                          [--own-org PATTERN] [--no-init] [--max-depth N] [--no-hook]
#                          [--no-color] [--quiet] [--verbose] [--restore FILE] [--help]
#   (from a consuming project: bash submodules/constitution/scripts/update.sh --root submodules/constitution)
#
# ── What it does ──────────────────────────────────────────────────────────
#   For the repository at --root (default: the checkout this script lives in) and then, recursively, every
#   submodule at every depth:
#     1. refuses to touch a repository with an operation in progress (rebase, merge, cherry-pick, revert),
#        unmerged files or a held index.lock (SKIPPED, state unchanged);
#     2. records its HEAD in a safety snapshot BEFORE any change (JSON Lines, mode 0600, see --restore);
#     3. fetches the remotes in order (the branch's configured remote, then origin, then the rest), each under
#        a timeout; the first remote that answers and has the branch wins, the others are the fallback;
#     4. own-org repositories (the root, and submodules whose URL matches --own-org / $UPDATE_OWN_ORGS) are
#        REBASED onto the upstream branch: `git rebase --autostash --rebase-merges <remote>/<branch>`.
#        Local commits go back on top; uncommitted tracked changes are stashed and re-applied (never
#        discarded). A detached HEAD follows upstream `main` (or `master`). Third-party submodules are only
#        moved to the commit the parent records (pinned ref), never to upstream;
#     5. on a rebase conflict the rebase is ABORTED and the pre-update state restored; the repository is
#        reported as CONFLICT with the exact files and the commands to resolve it, and the run continues
#        with the other repositories;
#     6. prints one progress line per repository and a final table (UPDATED / UP-TO-DATE / REBASED /
#        CONFLICT / SKIPPED / FAILED), the parent gitlinks that moved, and the elapsed time;
#     7. runs scripts/post_update_hook.sh of the constitution checkout when its HEAD changed (a failing hook
#        never fails the update).
#   It NEVER pushes, never forces, never resets, never deletes a branch, and takes no network action other
#   than `git fetch` (and `git submodule update --init` for a submodule that is not checked out yet).
#   After a clean run nothing needs to be committed or pushed, except: a parent whose submodule pointer moved
#   shows the gitlink as modified: commit it only when you want to record the new pointer.
#
# ── Flags ─────────────────────────────────────────────────────────────────
#   --root DIR       repository to update (default: the checkout holding this script)
#   --dry-run        print the plan from the refs already present; no fetch, no lock, no snapshot, no change
#   --no-fetch       do not contact any remote; use the remote-tracking refs already present
#   --only PATH      update only PATH (relative to --root) and the repositories below it
#   --timeout SEC    per-network-call timeout (default 60, env UPDATE_TIMEOUT)
#   --own-org PAT    URL substring that marks a submodule as own-org (repeatable; env UPDATE_OWN_ORGS holds the
#                    default space-separated list: "vasic-digital helixdevelopment helixconstitution")
#   --no-init        do not initialise submodules that are not checked out (reported as SKIPPED)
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
#   130 interrupted (INT/TERM/HUP): the git step in flight finishes, nothing new starts, the summary is printed
#
# Classification: universal (§11.4.17). Honours §11.4.113 (no force, no push), §9.2 (no commit or change lost),
# §11.4.287 (no recursive delete), §11.4.288 (own-org on main). Documentation: docs/guides/update_script.md.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first
set -uo pipefail

UPD_SOURCED=0; (return 0 2>/dev/null) && UPD_SOURCED=1
UPD_SELF="${BASH_SOURCE[0]}"

# ── defaults ──────────────────────────────────────────────────────────────
ROOT=""; DRY=0; NOFETCH=0; ONLY=""; TIMEOUT="${UPDATE_TIMEOUT:-60}"; INIT=1; MAXDEPTH=8; HOOK=1
COLOR=auto; QUIET=0; VERBOSE=0; RESTORE=""
OWN_ORGS="${UPDATE_OWN_ORGS:-vasic-digital helixdevelopment helixconstitution}"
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
    -e 's#((token|password|passwd|secret|apikey|api_key|access_token|auth)=)[^&[:space:]]*#\1REDACTED#Ig' \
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
is_own_url() { # url → 0 when it matches an own-org pattern
  local u="${1,,}" p
  for p in $OWN_ORGS ${EXTRA_OWN[@]+"${EXTRA_OWN[@]}"}; do
    [ -n "$p" ] || continue
    case "$u" in *"${p,,}"*) return 0 ;; esac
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
HAVE_TIMEOUT=0; command -v timeout >/dev/null 2>&1 && HAVE_TIMEOUT=1
GITENV=(env GIT_TERMINAL_PROMPT=0 GIT_EDITOR=true GIT_MERGE_AUTOEDIT=no LC_ALL=C LANG=C GIT_OPTIONAL_LOCKS=0)
# g DIR args… : local git, no timeout.
g() { local d="$1"; shift; vsay "git -C ${d##*/} $*"; "${GITENV[@]}" git -c advice.detachedHead=false -c core.fsmonitor=false -C "$d" "$@"; }
# gn DIR args… : network git under a timeout.
gn() {
  local d="$1"; shift
  local ssh="${GIT_SSH_COMMAND:-ssh -o BatchMode=yes -o ConnectTimeout=10}"
  vsay "git -C ${d##*/} $* (timeout ${TIMEOUT}s)"
  if [ "$HAVE_TIMEOUT" = 1 ]; then
    "${GITENV[@]}" GIT_SSH_COMMAND="$ssh" timeout -k 3 "$TIMEOUT" git -c advice.detachedHead=false -c core.fsmonitor=false -C "$d" "$@"
  else
    "${GITENV[@]}" GIT_SSH_COMMAND="$ssh" git -c advice.detachedHead=false -c core.fsmonitor=false -C "$d" "$@"
  fi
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
  local op; op=$(cat "$LOCK_DIR/pid" 2>/dev/null)
  if [ -n "$op" ] && ! kill -0 "$op" 2>/dev/null; then
    rm -f -- "$LOCK_DIR/pid"; rmdir -- "$LOCK_DIR" 2>/dev/null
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
ONLY_ABS=""
PLAIN_HEAD_BEFORE=""   # root-level hook trigger bookkeeping
CONST_DIR_FOUND=""; CONST_HEAD_BEFORE=""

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
TARGET=""; TARGET_REMOTE=""; TARGET_BRANCH=""; FETCH_NOTE=""; FETCH_FAILS=""
fetch_target() {
  local d="$1" cands="$2" ubr="$3" r b out rc first=1 fails=""
  TARGET=""; TARGET_REMOTE=""; TARGET_BRANCH=""; FETCH_NOTE=""; FETCH_FAILS=""
  local remotes; remotes=$(order_remotes "$d" "$ubr")
  [ -n "$remotes" ] || { FETCH_FAILS="no remote configured"; return 3; }
  for r in $remotes; do
    if [ "$NOFETCH" = 0 ] && [ "$DRY" = 0 ]; then
      out=$(gn "$d" fetch --no-recurse-submodules "$r" 2>&1); rc=$?
      if [ "$rc" -ne 0 ]; then
        if [ "$rc" = 124 ] || [ "$rc" = 137 ]; then fails="${fails:+$fails; }$r: timed out after ${TIMEOUT}s"
        else fails="${fails:+$fails; }$r: $(san "$(err_line "$out")")"; fi
        first=0; continue
      fi
    fi
    for b in $cands; do
      if ! has_ref "$d" "$r/$b" && [ "$NOFETCH" = 0 ] && [ "$DRY" = 0 ]; then
        gn "$d" fetch --no-recurse-submodules "$r" "+refs/heads/$b:refs/remotes/$r/$b" >/dev/null 2>&1 || true
      fi
      if has_ref "$d" "$r/$b"; then
        TARGET="refs/remotes/$r/$b"; TARGET_REMOTE="$r"; TARGET_BRANCH="$b"
        [ "$first" = 0 ] && FETCH_NOTE="via $r after: $fails"
        FETCH_FAILS="$fails"
        return 0
      fi
    done
    fails="${fails:+$fails; }$r: branch ${cands%% *} not found"
    first=0
  done
  FETCH_FAILS="$fails"
  return 1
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

# process_repo REL ABS KIND(own|third) PINNED
process_repo() {
  local rel="$1" d="$2" kind="$3" pinned="$4"
  TOTAL_SEEN=$((TOTAL_SEEN+1))
  local op
  if op=$(op_in_progress "$d"); then rec "$rel" SKIPPED "a $op is in progress here; finish or abort it, then re-run"; return; fi
  if index_locked "$d"; then rec "$rel" SKIPPED "index.lock is held (another git process, or a stale lock); state unchanged"; return; fi
  if [ -n "$(g "$d" diff --name-only --diff-filter=U 2>/dev/null)" ]; then rec "$rel" SKIPPED "unmerged files present; resolve them first"; return; fi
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
  out=$(g "$d" rebase --autostash --rebase-merges "$TARGET" 2>&1); rc=$?
  if [ "$rc" -eq 0 ]; then
    local post sc_post unmerged
    post=$(g "$d" rev-parse -q --verify HEAD 2>/dev/null)
    sc_post=$(stash_count "$d")
    unmerged=$(g "$d" diff --name-only --diff-filter=U 2>/dev/null)
    if [ "$sc_post" -gt "$sc_pre" ] || [ -n "$unmerged" ]; then
      local files="${unmerged//$'\n'/, }"
      rec "$rel" CONFLICT "rebased, but re-applying your uncommitted changes conflicted: ${files:-see git status}"
      CONFLICT_BLOCKS+=("$rel|stash|${files}|$d|$pre")
      return
    fi
    if [ "$cls" = UPDATE ]; then rec "$rel" UPDATED "$(plural "$behind") from $on, ${pre:0:7}..${post:0:7}${dirty:+; local changes kept}$note"
    else rec "$rel" REBASED "$(plural "$ahead") local on top of $(plural "$behind") from $on, ${pre:0:7}..${post:0:7}${dirty:+; local changes kept}$note"; fi
    return
  fi
  # failure: a rebase in progress = conflict → abort and restore
  if op=$(op_in_progress "$d") && [ "$op" = rebase ]; then
    local files
    files=$(g "$d" diff --name-only --diff-filter=U 2>/dev/null)
    local abort_out; abort_out=$(g "$d" rebase --abort 2>&1); local arc=$?
    local post sc_post; post=$(g "$d" rev-parse -q --verify HEAD 2>/dev/null); sc_post=$(stash_count "$d")
    local restored=1
    [ "$arc" -eq 0 ] && [ "$post" = "$pre" ] && [ "$sc_post" = "$sc_pre" ] && ! op_in_progress "$d" >/dev/null || restored=0
    local fl="${files//$'\n'/, }"
    if [ "$restored" = 1 ]; then
      rec "$rel" CONFLICT "rebase onto $on conflicts in: ${fl:-unknown files}; aborted, state restored"
      CONFLICT_BLOCKS+=("$rel|rebase|${fl}|$d|$pre|$on")
    else
      rec "$rel" CONFLICT "rebase onto $on conflicts in: ${fl:-unknown files}; ABORT DID NOT FULLY RESTORE (HEAD ${post:0:7}, expected ${pre:0:7}, stash $sc_post/$sc_pre): $(san "$(err_line "$abort_out")")"
      CONFLICT_BLOCKS+=("$rel|unrestored|${fl}|$d|$pre|$on")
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
VISITED=" "
walk_repo() { # rel abs kind pinned depth
  local rel="$1" d="$2" kind="$3" pinned="$4" depth="$5"
  [ "$INTERRUPTED" = 1 ] && return
  local real; real=$(cd "$d" 2>/dev/null && pwd -P) || return
  case "$VISITED" in *" $real "*) return ;; esac
  VISITED="$VISITED$real "
  if matches_only "$rel"; then process_repo "$rel" "$d" "$kind" "$pinned"; fi
  [ "$INTERRUPTED" = 1 ] && return
  [ "$depth" -ge "$MAXDEPTH" ] && { [ -f "$d/.gitmodules" ] && say "  (max depth $MAXDEPTH reached below $rel)"; return; }
  [ -f "$d/.gitmodules" ] || return
  local line key sp name url subs=()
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
    local sabs="$d/$sp" spin skind
    spin=$(g "$d" ls-tree HEAD -- "$sp" 2>/dev/null | awk '$1=="160000"{print $3}')
    if [ -z "$spin" ]; then continue; fi    # declared in .gitmodules but not recorded by HEAD: nothing to follow
    if [ ! -e "$sabs/.git" ]; then
      if [ "$INIT" = 0 ] || [ "$DRY" = 1 ]; then
        matches_only "$srel" && rec "$srel" SKIPPED "submodule not checked out$([ "$DRY" = 1 ] && echo ' (dry-run: would initialise at recorded commit)')"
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
      skind=third
      local u all="" r
      u=$(g "$d" config -f .gitmodules --get "submodule.$name.url" 2>/dev/null); all="$u"
      for r in $(g "$sabs" remote 2>/dev/null); do all="$all $(g "$sabs" remote get-url "$r" 2>/dev/null)"; done
      is_own_url "$all" && skind=own
    fi
    walk_repo "$srel" "$sabs" "$skind" "$spin" $((depth+1))
  done
}

# parent pointers that differ from what the parent records (after the run)
pointer_report() { # rel abs
  local rel="$1" d="$2" l
  [ -f "$d/.gitmodules" ] || return 0
  while IFS= read -r l; do
    case "$l" in :160000\ 160000*) ;; *) continue ;; esac
    local meta="${l%%$'\t'*}" p="${l#*$'\t'}" oldn newn
    set -- $meta; oldn="${3:0:7}"; newn="${4:0:7}"
    case "$newn" in 0000000) newn=$(g "$d/$p" rev-parse -q --short=7 HEAD 2>/dev/null); newn="${newn:-unknown}" ;; esac
    POINTERS+=("$([ "$rel" = . ] && echo "$p" || echo "$rel/$p"): recorded $oldn, checked out $newn  [in $rel]")
  done < <(g "$d" diff-index HEAD 2>/dev/null)
  local sp
  while IFS= read -r l; do
    sp="${l#* }"
    [ -e "$d/$sp/.git" ] && pointer_report "$([ "$rel" = . ] && echo "$sp" || echo "$rel/$sp")" "$d/$sp"
  done < <(g "$d" config -f .gitmodules --get-regexp '^submodule\..*\.path$' 2>/dev/null)
}
POINTERS=()

find_constitution() { # → dir holding scripts/post_update_hook.sh
  local c
  for c in "$ROOT_ABS" "$ROOT_ABS/submodules/constitution" "$ROOT_ABS/constitution"; do
    [ -f "$c/scripts/post_update_hook.sh" ] && { printf '%s' "$c"; return 0; }
  done
  return 1
}

print_summary() {
  local i n=${#R_PATH[@]} c_up=0 c_ut=0 c_rb=0 c_cf=0 c_sk=0 c_fl=0 c_w=0
  for ((i=0;i<n;i++)); do
    case "${R_STATUS[$i]}" in
      UPDATED) c_up=$((c_up+1)) ;; UP-TO-DATE) c_ut=$((c_ut+1)) ;; REBASED) c_rb=$((c_rb+1)) ;;
      CONFLICT) c_cf=$((c_cf+1)) ;; SKIPPED) c_sk=$((c_sk+1)) ;; FAILED) c_fl=$((c_fl+1)) ;;
      WOULD-*) c_w=$((c_w+1)) ;;
    esac
  done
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
    echo "Submodule pointers that now differ from what their parent records (expected after an update;"
    echo "commit the parent only if you want to record the new pointer; this script never commits):"
    local p; for p in "${POINTERS[@]}"; do echo "  - $p"; done
  fi
  if [ "${#CONFLICT_BLOCKS[@]}" -gt 0 ]; then
    echo
    echo "${C_RED}${C_BOLD}CONFLICTS need your attention${C_RESET}"
    local b rel kind files dir pre on
    for b in "${CONFLICT_BLOCKS[@]}"; do
      IFS='|' read -r rel kind files dir pre on <<<"$b"
      echo "  $rel"
      case "$kind" in
        rebase)
          echo "    files: $files"
          echo "    your repository is back in its pre-update state (HEAD ${pre:0:7}). To resolve by hand:"
          echo "      git -C '$dir' fetch && git -C '$dir' rebase --autostash $on"
          echo "      # fix the files above, then: git add <files> && git rebase --continue"
          echo "      # to give up on that rebase: git rebase --abort" ;;
        stash)
          echo "    files: $files"
          echo "    the rebase succeeded; your uncommitted changes are SAFE in 'git stash list' (stash@{0})."
          echo "    resolve the conflict markers in the files above, then: git -C '$dir' add <files> && git -C '$dir' reset -q && git -C '$dir' stash drop"
          echo "    or discard the merge attempt and retry: git -C '$dir' checkout -- <files> && git -C '$dir' stash pop" ;;
        *)
          echo "    files: $files"
          echo "    the automatic abort did not restore everything; nothing was discarded. Inspect: git -C '$dir' status; git -C '$dir' stash list"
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
  UPD_C_CF=$c_cf; UPD_C_FL=$c_fl
}
UPD_C_CF=0; UPD_C_FL=0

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
  if [ "$HAVE_TIMEOUT" = 0 ]; then warn "update.sh: 'timeout' not found: network calls are not time-bounded"; fi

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

  if [ "$HOOK" = 1 ] && [ "$DRY" = 0 ] && [ "$INTERRUPTED" = 0 ] && [ -n "$cdir" ]; then
    local after; after=$(g "$cdir" rev-parse -q --verify HEAD 2>/dev/null)
    if [ -n "$CONST_HEAD_BEFORE" ] && [ "$after" != "$CONST_HEAD_BEFORE" ] && [ "$UPD_C_CF" -eq 0 ]; then
      say "  running scripts/post_update_hook.sh (the constitution moved ${CONST_HEAD_BEFORE:0:7}..${after:0:7})"
      local hrc
      ( cd "$ROOT_ABS" && CONST_DIR="$cdir" CONSTITUTION_JEV_HOOK="${CONSTITUTION_JEV_HOOK:-off}" bash "$cdir/scripts/post_update_hook.sh" ) >&2
      hrc=$?
      [ "$hrc" -eq 0 ] || warn "update.sh: post_update_hook.sh exited $hrc; the update itself is kept"
    fi
  fi

  print_summary
  [ "$INTERRUPTED" = 1 ] && return 130
  [ "$UPD_C_CF" -gt 0 ] && return 3
  [ "$UPD_C_FL" -gt 0 ] && return 1
  return 0
}

if [ "$UPD_SOURCED" = 0 ]; then main "$@"; exit $?; fi
