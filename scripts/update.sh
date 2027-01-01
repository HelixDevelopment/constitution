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
#        unmerged files, a held index.lock, or (when it needs an update) an uncommitted edit to a file marked
#        `assume-unchanged` (SKIPPED, state unchanged, exit 0 — see "Exit codes"; such an edit is invisible to git
#        status/diff/stash, so no stash entry could hold it, and it is found by comparing the file with the index);
#        when git cannot say whether an operation is in progress or the lock is held, that is FAILED;
#     2. fetches every remote (the branch's configured remote first, then origin, then the rest), each under
#        a timeout (`timeout`/`gtimeout`, else a built-in watchdog that cannot reap helper processes git
#        started); the FRESHEST remote that has the branch wins (a descendant of the others), a diverging one
#        is reported;
#     3. records its HEAD in a safety snapshot (after the fetch, BEFORE the first change; JSON Lines, mode
#        0600, see --restore);
#     4. own-org repositories (the root, and submodules whose declared URL names an own org, after a relative URL
#        is resolved against the parent's remote; a bare --own-org / $UPDATE_OWN_ORGS name must equal an ORG
#        (namespace) segment, "org/repo" a run of whole segments; and not marked `third_party: true` in
#        helix-deps.yaml) are brought onto the upstream branch by VERIFY-BEFORE-REWRITE:
#          a. the rebase (`git rebase --rebase-merges <remote>/<branch>`, rebase.updateRefs off, merge backend) runs
#             in a TEMPORARY detached linked worktree (`git worktree add --no-checkout --detach`, under ${TMPDIR:-/tmp});
#             your branch, index, work tree and stash are not touched while it runs;
#          b. the result is verified there: no conflict, no stop (a refusing hook, a failed signature), and, when the
#             local range holds MERGE commits, the rebased tree equals a plain merge (`git merge-tree --write-tree`),
#             so a rebase that would drop manual changes made inside a local merge commit is never published (without
#             merge-tree, git < 2.38, such a repository is SKIPPED); your uncommitted tracked changes are re-applied
#             there too (autostash semantics) and must apply cleanly; untracked files the update would overwrite
#             stop it;
#          c. only then, in ONE publish step that runs in its own process group (signals to this script never reach it,
#             it is never stopped half-way): your uncommitted changes are saved in a stash entry (after a check that they
#             still equal what was verified), the branch is moved with a compare-and-swap (`git update-ref HEAD <result>
#             <old>`) BEFORE the work tree is touched (a refused swap leaves your index and work tree as they are), HEAD is
#             checked to still be <result> (a commit another git command made in that window would record your pre-update
#             files on top of the update: reported, CONFLICT, the work tree left as it is), your changes are checked once
#             more, index and tracked files are reset to <old> and switched with `git read-tree -m -u <old> <result>`, and
#             the changes are re-applied from the stash entry, dropped only after it applied; HEAD is checked again after the
#             switch and after the re-apply. Not closed: a file saved between that last check and the reset is overwritten;
#             a switch that fails half-way (e.g. a read-only directory) has already written some files. If the switch fails
#             the branch is moved back (again a compare-and-swap) and your changes are restored and checked (with no changes
#             of yours, the work tree is checked against <old> and every file the switch already wrote is named); anything
#             that cannot be put back is reported with where it is.
#        Any failure in a or b leaves the repository exactly as it was (CONFLICT or FAILED, "nothing changed").
#        A detached HEAD follows upstream `main` (or `master`); only commits on NO remote ref count as local, and a
#        HEAD sitting on another remote branch is only fast-forwarded (SKIPPED when it would need a rebase: no copies
#        of pushed commits are made). Third-party submodules are only moved to the commit the parent records (pinned
#        ref), never to upstream;
#     5. the repository is reported as CONFLICT with the exact files and the command to resolve it, and the run
#        continues with the other repositories;
#     6. prints one progress line per repository and a final table (UPDATED / UP-TO-DATE / REBASED /
#        CONFLICT / SKIPPED / FAILED / INTERRUPTED), the parent gitlinks that moved, and the elapsed time;
#     7. runs scripts/post_update_hook.sh of the constitution checkout when its HEAD changed (a failing hook
#        never fails the update);
#     8. re-asserts the cross-agent extension wiring (§11.4.228(D)) through
#        scripts/agent_extensions/install_agent_extensions.sh, UNCONDITIONALLY — step 7 only runs when the
#        constitution HEAD moved and never under --no-hook, so an agent platform installed since the last
#        pull would otherwise never be wired. The installer is idempotent (an already-correct link reports
#        already-present and nothing is written) and never touches the network. Under --dry-run it is asked
#        to PLAN only (--dry-run), so this step writes nothing. A wiring failure is a WARNING, never a failed
#        update: an agent that could not be wired must not block a repository update. Set
#        AGENT_EXTENSIONS_STRICT=1 to make it fatal, or AGENT_EXTENSIONS=off to skip it.
#        That call ALSO re-asserts the DECLARED Pi package set (§11.4.304) by delegating to
#        install_pi_required_packages.sh, because an UPDATE is exactly where a package is
#        dropped or superseded and a missing one degrades SILENTLY (the working spinner costs
#        ~40% of a core and the session looks STUCK). Repaired drift is reported on the
#        PI-PKG lines; neither a repair nor an unsatisfied set fails the update.
#   It NEVER pushes, never forces, never deletes a branch, and takes no network action other than
#   `git fetch` (and `git submodule update --init` for a submodule that is not checked out yet). It never undoes
#   history: nothing is written to a branch before the result is verified. Nested submodules are initialised only
#   where helix-deps.yaml allows it (`recursive_init: false` / `third_party: true` are honoured, canon §11.4.28(C)),
#   and never inside a third-party submodule; --init-third-party overrides both.
#   After a clean run there is nothing to push unless you had local work, and a parent whose submodule
#   pointer moved shows the gitlink as modified: commit it only when the pointer is a PUSHED commit that is
#   not older than the one recorded (the report says when it is not).
#
# ── Flags ─────────────────────────────────────────────────────────────────
#   --root DIR       repository to update (default: the checkout holding this script)
#   --dry-run        no fetch, no lock, no snapshot, no change to any branch, index, work tree or stash: the same
#                    verification runs in a temporary worktree whose new objects go to a temporary object directory
#                    (GIT_OBJECT_DIRECTORY, real objects as alternates), git hooks and rerere disabled; WOULD-REBASE /
#                    WOULD-UPDATE is printed only when that verification passed
#   --no-fetch       do not contact any remote; use the remote-tracking refs already present
#   --only PATH      update only PATH (relative to --root) and the repositories below it
#   --timeout SEC    per-network-call timeout (default 60, env UPDATE_TIMEOUT)
#   --own-org PAT    marks submodules as own-org (repeatable): a bare name must equal an ORG (namespace) segment of the
#                    declared URL (never the repository name), "org/repo" a run of whole segments; env UPDATE_OWN_ORGS
#                    holds the default list:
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
#        UPDATE_TIMEOUT, UPDATE_OWN_ORGS, NO_COLOR,
#        AGENT_EXTENSIONS (apply|dry-run|off, default apply — step 8),
#        AGENT_EXTENSIONS_STRICT (1 = a wiring failure fails the update instead of warning).
#
# ── Exit codes ────────────────────────────────────────────────────────────
#   0 every repository updated or already current. A SKIPPED does not fail the run: an operation in progress, unmerged
#     files, a held index.lock, a detached HEAD that would need a rebase, a third-party pin left where it is, a
#     submodule left uninitialised, or an uncommitted edit to a file marked assume-unchanged (step 1 above). In every
#     one of those cases the run itself completed and that repository was NOT touched, and the run claims nothing was
#     kept that was not kept — which is the whole point of the status. This is deliberate (review round 2, residual 2:
#     a hidden edit does NOT change it): exit 1 stays reserved for FAILED, a step this script could not decide or
#     complete. A caller that must know whether a SPECIFIC repository is current reads its progress line or the RESULT
#     counts (`skipped=`), never the exit code — the exit code answers "did the run complete", not "is everything
#     current".
#   1 at least one FAILED (e.g. every remote unreachable, rebase could not start, a git read that decides the step
#     failed, a .gitmodules that exists but cannot be read, or a submodule directory that cannot be searched: such a
#     read is never taken as "no"/0/absent/"no submodules"/"not checked out", see tests/update/READS.md) and no CONFLICT
#   2 usage error
#   3 at least one CONFLICT (rebase conflict, or re-applying your uncommitted changes conflicted)
#   4 another update run holds the lock
#   130 interrupted (INT/TERM/HUP): every git step runs in its own process group, so a Ctrl-C reaches only this
#       script. A step that verifies or fetches is stopped (its process group gets SIGTERM) and its temporary worktree
#       is removed: the repository it was working on is left as it was. The publish step (stash store, update-ref,
#       read-tree, stash apply, stash drop) runs as ONE background child in its own process group that ignores the
#       signals: it is never stopped half-way and its outcome is reported as it is ("an interrupt arrived during the
#       publish step, which was completed first"). The same holds for a submodule init and a third-party pin move. Nothing
#       new starts, the summary is printed (INTERRUPTED). Not covered: a signal sent to the publish step's OWN process
#       group, and a kill -9 of this script. What a kill -9 leaves behind, by where it lands:
#         - of this script while the publish step runs: only the script dies; the step (a child that keeps the run lock
#           descriptor open) completes, and a second run is refused (exit 4) until it has ended. Without `flock` (the
#           mkdir lock) a dead pid frees the lock at once: no protection there. The temporary worktree and the private
#           directory `${TMPDIR:-/tmp}/update-sh-run.<pid>.*` of the dead run stay; the next run that holds the lock removes
#           the run directories of dead pids (`git worktree prune` removes the record of a left worktree);
#         - of the publish child itself (the update is then reported CONFLICT "ended without reporting"; nothing is deleted):
#           (a) before the branch moved: nothing changed, at most a stash entry exists that is a copy of your changes;
#           (b) after the move, before your changes were cleared: HEAD is the result, index and work tree still hold the
#           OLD files (`git status` shows the update reverted as staged changes), your changes are in the tree and in the
#           stash entry; (c) after your changes were cleared (during the switch, or between the switch and the re-apply): HEAD
#           is the result, the work tree holds the NEW files wholly or partly, your uncommitted changes are NOT in the work
#           tree and live ONLY in `git stash list` (stash@{0}, "update.sh: autostash before updating to ..."): run
#           `git stash pop` after checking `git status`; (d) after the re-apply, before the stash drop: your changes are in
#           the tree and a copy stays in the stash. Without uncommitted changes (a) and (c) mean the same as above without a
#           stash. To go back to the old commit: update.sh --restore <snapshot> prints the command (its `reset --hard`
#           discards uncommitted work), then `git stash pop`. It never leaves your branch half-rebased.
#
# Classification: universal (§11.4.17). Honours §11.4.113 (no force, no push), §9.2 (no commit or change lost),
# §11.4.287 (no recursive delete), §11.4.288 (own-org on main). Documentation: docs/guides/update_script.md.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _gx_v in GIT_CONFIG GIT_CONFIG_PARAMETERS GIT_CONFIG_COUNT; do unset "$_gx_v"; done; unset _gx_v  # extra variables this file clears beyond the canonical list (CON-653)
for _ge_v in ${!GIT_CONFIG_KEY_*} ${!GIT_CONFIG_VALUE_*}; do unset "$_ge_v"; done; unset _ge_v
set -uo pipefail

UPD_SOURCED=0; (return 0 2>/dev/null) && UPD_SOURCED=1
UPD_SELF="${BASH_SOURCE[0]}"

# ── defaults ──────────────────────────────────────────────────────────────
ROOT=""; DRY=0; NOFETCH=0; ONLY=""; TIMEOUT="${UPDATE_TIMEOUT:-60}"; INIT=1; INITTP=0; MAXDEPTH=8; HOOK=1
COLOR=auto; QUIET=0; VERBOSE=0; RESTORE=""
OWN_ORGS="${UPDATE_OWN_ORGS:-vasic-digital helixdevelopment helix helixconstitution}"
EXTRA_OWN=()
BRANCH_DEFAULT="${UPDATE_BRANCH:-main}"

# ── shared output convention (CON-651) ───────────────────────────────────────
# update.sh always runs from an installed checkout, so unlike setup.sh (which may
# be piped from curl) it can SOURCE the one convention instead of embedding a copy.
# A missing library is not fatal: the updater degrades to its own say/warn and
# simply prints no banner, because failing an update over a banner would be absurd.
WU_LIB="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd -P)/lib/wizard_ui.sh"
if [ -r "$WU_LIB" ]; then . "$WU_LIB"; fi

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
    SKIPPED) echo "↷" ;; FAILED) echo "✖" ;; INTERRUPTED) echo "■" ;; WOULD-UPDATE|WOULD-REBASE) echo "→" ;; *) echo "?" ;;
  esac
}
color_for() {
  case "$1" in
    UPDATED|REBASED) printf '%s' "$C_GREEN" ;; UP-TO-DATE) printf '%s' "$C_DIM" ;;
    CONFLICT|FAILED|INTERRUPTED) printf '%s' "$C_RED" ;; SKIPPED) printf '%s' "$C_YELLOW" ;;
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
# jesc_v VAR TEXT → VAR = TEXT escaped for a JSON string (no subshell); json_esc prints it
jesc_v() {
  local s="$2"
  s=${s//\\/\\\\}; s=${s//\"/\\\"}; s=${s//$'\t'/\\t}; s=${s//$'\n'/\\n}; s=${s//$'\r'/\\r}
  printf -v "$1" '%s' "$s"
}
json_esc() { local o; jesc_v o "$1"; printf '%s' "$o"; }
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
# is_own_url URL → 0 when the DECLARED url names an own org/repo: a pattern without "/" must equal an ORG (namespace)
# segment, i.e. any segment but the last (the repository name): "helix" matches helix/x but not helix-editor/helix or
# someone/helix. A pattern with "/" must equal a run of whole segments ("notvasic-digital" and "helixdevelopment-notes"
# do not match "vasic-digital" / "helixdevelopment").
is_own_url() {
  local up pn p ns; up=$(url_path "$1"); [ -n "$up" ] || return 1
  for p in $OWN_ORGS ${EXTRA_OWN[@]+"${EXTRA_OWN[@]}"}; do
    [ -n "$p" ] || continue
    pn=$(url_path "$p"); [ -n "$pn" ] || continue
    case "$pn" in
      */*) case "/$up/" in *"/$pn/"*) return 0 ;; esac ;;
      *) [ "${up%/*}" = "$up" ] && continue    # no namespace segment at all
         ns="/${up%/*}/"; case "$ns" in *"/$pn/"*) return 0 ;; esac ;;
    esac
  done
  return 1
}
# resolve_url BASE URL → URL with a relative submodule url ("./x", "../x") resolved against BASE, the parent's remote
# url (as git does: every "../" removes one path component of BASE). Anything else, or an empty BASE, is returned as is.
resolve_url() {
  local base="$1" u="$2" hp
  case "$u" in ./*|../*) ;; *) printf '%s' "$u"; return 0 ;; esac
  [ -n "$base" ] || { printf '%s' "$u"; return 0; }
  while [ "${base%/}" != "$base" ]; do base="${base%/}"; done
  while :; do
    case "$u" in
      ./*) u="${u#./}" ;;
      ../*) u="${u#../}"
            case "$base" in
              *://*) hp="${base#*://}"; [ "${hp%/*}" != "$hp" ] && base="${base%/*}" ;;   # never above scheme://host
              */*) base="${base%/*}" ;;
              *:*) base="${base%%:*}:" ;;
              *) base="" ;;
            esac ;;
      *) break ;;
    esac
  done
  case "$base" in '') printf '%s' "$u" ;; *:) printf '%s%s' "$base" "$u" ;; *) printf '%s/%s' "$base" "$u" ;; esac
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
      --no-banner) WU_BANNER=never; shift ;;
      --banner) [ $# -ge 2 ] || { warn "update.sh: --banner needs a value (auto|always|never)"; return 2; }; WU_BANNER="$2"; shift 2 ;;
      --banner=*) WU_BANNER="${1#--banner=}"; shift ;;
      --json) WU_JSON=1; shift ;;
      --log-file) [ $# -ge 2 ] || { warn "update.sh: --log-file needs a value"; return 2; }; WU_LOG="$2"; shift 2 ;;
      --log-file=*) WU_LOG="${1#--log-file=}"; shift ;;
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
  case "${WU_BANNER:-auto}" in auto|always|never) ;; *) warn "update.sh: --banner must be auto, always or never"; return 2 ;; esac
  # The shared convention reads its own WU_* state; carry this script's flags over so
  # one decision drives both vocabularies (§ CON-651).
  WU_QUIET=$QUIET
  [ "$VERBOSE" = 1 ] && WU_VERBOSE=1
  WU_PROJECT="Helix Constitution"
  if declare -F ui_init >/dev/null 2>&1; then
    if [ "$COLOR" = never ]; then WU_COLOR=never; elif [ "$COLOR" = always ]; then WU_COLOR=always; fi
    ui_init
    if [ -n "${WU_LOG:-}" ]; then : >"$WU_LOG" 2>/dev/null || { warn "update.sh: cannot write --log-file $(san "$WU_LOG")"; return 2; }; fi
    ui_banner "constitution update"
  fi
  return 0
}

# ── git plumbing ──────────────────────────────────────────────────────────
# A bound for network calls: `timeout`, else `gtimeout` (coreutils on macOS), else the built-in watchdog below.
TIMEOUT_CMD=""
if command -v timeout >/dev/null 2>&1; then TIMEOUT_CMD=timeout; elif command -v gtimeout >/dev/null 2>&1; then TIMEOUT_CMD=gtimeout; fi
GITENV=(env GIT_TERMINAL_PROMPT=0 GIT_EDITOR=true GIT_MERGE_AUTOEDIT=no LC_ALL=C LANG=C GIT_OPTIONAL_LOCKS=0)
GBASE=(git -c advice.detachedHead=false -c core.fsmonitor=false)
OBJENV=()    # dry-run only: GIT_OBJECT_DIRECTORY=<temp> GIT_ALTERNATE_OBJECT_DIRECTORIES=<real>, so no object is written
# Signals (N5/N6). git installs its own SIGINT/SIGTERM handlers (lockfile cleanup) that override an inherited "ignore",
# so ignoring SIGINT in a subshell does NOT protect a running git from a Ctrl-C sent to the whole process group. Every
# git child therefore runs in its OWN process group (`set -m` for the background start): a terminal Ctrl-C reaches this
# script only, its trap records INTERRUPTED, and the script decides what stops:
#   g      short local READ steps: git itself is never stopped half-way (the subshell ignores INT/TERM/HUP and waits for
#          git). BUT a `$(g …)` capture is a further subshell in which the main shell's caught signals are reset to their
#          default action: a TERM/HUP to this script's group kills that capture and the caller sees 143/129 although git
#          finished. So g/$(g …) is used only where a wrong status changes nothing (reads before the publish step); every
#          step that WRITES the user's repository runs through xrun with CANCEL=0 (the publish step, the init, the
#          third-party pin move), whose whole child, captures included, is in its own process group;
#   xrun   long steps (fetch, the verification worktree and rebase): run in the main shell, so the trap can fire during
#          `wait`; with CANCEL=1 an interrupt sends SIGTERM to that step's process group (pid > 1, pgid == pid checked);
#          with CANCEL=0 the step always completes.
# Both close the lock fd (9), so a process git leaves behind can never keep the update lock.
# g DIR args… : local git, no timeout, not interruptible.
g() {
  local d="$1"; shift; vsay "git -C ${d##*/} $*"
  ( trap '' INT TERM HUP; exec 9>&-; set -m
    "${GITENV[@]}" ${OBJENV[@]+"${OBJENV[@]}"} "${GBASE[@]}" -C "$d" "$@" </dev/null & _gp=$!
    set +m; wait "$_gp" )
}
# ── captures without a $(…) subshell (round 6) ───────────────────────────
# A `$(…)` runs in a SUBSHELL in which the signals this script catches (INT TERM HUP) are back at their default action: a
# TERM/HUP to this script's process group kills the capture, which then returns what it had (often nothing) and a status
# of 143/129. A decision (or a snapshot field) taken from such a capture is wrong without any git call having failed. On
# every path that decides or performs a WRITE the captures below are used instead: the command runs through `g`/`cap` (a
# subshell that IGNORES the signals, so it finishes and its status is its own) with its output in a file in a private
# per-run directory; the value is read back with `read`, a builtin that forks nothing. The signal is then recorded by
# the trap once the command returns (INTERRUPTED), exactly as for any other step, and the check right before the write
# (marked `@final-check` / `@write`) refuses to start it.
RUNTMP=""; RT_SEQ=0; RT_FILE=""
# rt_file → RT_FILE: a fresh file name in the private per-run directory (created on first use, mode 0700); 1 when impossible
rt_file() {
  if [ -z "$RUNTMP" ] || [ ! -d "$RUNTMP" ]; then
    RUNTMP=$(mktemp -d "${TMPDIR:-/tmp}/update-sh-run.$$.XXXXXX") || { RUNTMP=""; RT_FILE=""; return 1; }
  fi
  RT_SEQ=$((RT_SEQ+1)); RT_FILE="$RUNTMP/f$RT_SEQ.${BASHPID:-$$}"; return 0
}
# rt_cleanup: the private directory and what is in it (idempotent)
rt_cleanup() {
  [ -n "$RUNTMP" ] || return 0
  local t="$RUNTMP"; RUNTMP=""
  case "$t" in "${TMPDIR:-/tmp}"/update-sh-run.*) rm -rf -- "${t:?}" ;; esac
  return 0
}
# rt_reap_stale: per-run directories (update-sh-run.<pid>.*) that a `kill -9` of an earlier run left behind: removed when
# they are ours and that pid is gone. Called only after the run lock is held, so no live publish step still uses one.
rt_reap_stale() {
  local t="${TMPDIR:-/tmp}" d p
  for d in "$t"/update-sh-run.*; do
    [ -d "$d" ] && [ ! -L "$d" ] && [ -O "$d" ] || continue
    p="${d##*/update-sh-run.}"; p="${p%%.*}"
    case "$p" in ''|*[!0-9]*) continue ;; esac
    [ "$p" = "$$" ] && continue
    kill -0 "$p" 2>/dev/null && continue
    case "$d" in "$t"/update-sh-run.*) rm -rf -- "${d:?}" ;; esac
  done
  return 0
}
# rt_read VAR FILE → VAR = the file's content without trailing newlines (no subshell)
rt_read() {
  local __o=""
  IFS= read -r -d '' __o <"$2" 2>/dev/null
  __o=${__o%"${__o##*[!$'\n']}"}
  printf -v "$1" '%s' "$__o"
}
# gv VAR DIR args… → VAR = stdout of `g DIR args…` (stderr dropped); returns git's own status. gv2: stdout+stderr.
gv() {
  local __v="$1" __d="$2" __f __rc; shift 2
  rt_file || { printf -v "$__v" '%s' ""; return 1; }
  __f="$RT_FILE"; g "$__d" "$@" >"$__f" 2>/dev/null; __rc=$?
  rt_read "$__v" "$__f"; rm -f -- "${__f:?}"; return "$__rc"
}
gv2() {
  local __v="$1" __d="$2" __f __rc; shift 2
  rt_file || { printf -v "$__v" '%s' ""; return 1; }
  __f="$RT_FILE"; g "$__d" "$@" >"$__f" 2>&1; __rc=$?
  rt_read "$__v" "$__f"; rm -f -- "${__f:?}"; return "$__rc"
}
# cap VAR cmd args… → VAR = stdout of a shell function or command run in a signal-ignoring subshell; its own status
cap() {
  local __v="$1" __f __rc; shift
  rt_file || { printf -v "$__v" '%s' ""; return 1; }
  __f="$RT_FILE"
  ( trap '' INT TERM HUP; exec 9>&-; "$@" ) >"$__f" 2>/dev/null </dev/null; __rc=$?
  rt_read "$__v" "$__f"; rm -f -- "${__f:?}"; return "$__rc"
}
phys_dir() { cd -- "$1" 2>/dev/null && pwd -P; }
# kill_group PID → SIGTERM to the process group PID leads (only when PID > 1 and really is that group's leader, §11.4.263)
kill_group() {
  local pid="$1" pg=""
  case "$pid" in ''|*[!0-9]*) return 1 ;; esac
  [ "$pid" -gt 1 ] || return 1
  pg=$(ps -o pgid= -p "$pid" 2>/dev/null | tr -d ' ')
  [ -z "$pg" ] && [ -r "/proc/$pid/stat" ] && pg=$(awk '{print $5}' "/proc/$pid/stat" 2>/dev/null)
  if [ "$pg" = "$pid" ]; then kill -TERM -- "-$pid" 2>/dev/null; else kill -TERM "$pid" 2>/dev/null; fi
}
# xrun CANCEL cmd… → XRC (exit status), XOUT (stdout+stderr). Runs in the MAIN shell (never inside $(…)): the command
# gets its own process group; CANCEL=1 stops it when an INT/TERM/HUP arrives (or has arrived) while it runs.
XRC=0; XOUT=""
xrun() {
  local cancel="$1"; shift
  local f pid rc r2 killed=0
  rt_file || { XRC=1; XOUT="update.sh: cannot create a temporary file"; return 1; }
  f="$RT_FILE"
  # XGUARD=1 (the write steps only): the last check before the step starts, after every capture of its caller (round 7, D):
  # a signal that arrived since the caller's own check means the write is not started (XRC 125, XOUT empty)
  if [ "${XGUARD:-0}" = 1 ] && [ "$INTERRUPTED" = 1 ]; then rm -f -- "${f:?}"; XRC=125; XOUT=""; return 125; fi
  set -m
  # XKEEP9=1 (the publish step only, a shell function whose own git calls close the fd): the child keeps the lock fd, so
  # the run lock stays held until the step ends even when this script is killed with SIGKILL (round 6, F6)
  if declare -F "$1" >/dev/null; then ( [ "${XKEEP9:-0}" = 1 ] || exec 9>&-; trap - INT TERM HUP; "$@" ) >"$f" 2>&1 </dev/null &
  else ( exec 9>&-; trap - INT TERM HUP; exec "$@" ) >"$f" 2>&1 </dev/null & fi
  pid=$!
  set +m
  while :; do
    wait "$pid"; rc=$?
    if [ "$rc" -gt 128 ] && kill -0 "$pid" 2>/dev/null; then    # our wait was interrupted by a trapped signal
      if [ "$cancel" = 1 ] && [ "$INTERRUPTED" = 1 ] && [ "$killed" = 0 ]; then killed=1; kill_group "$pid"; fi
      continue
    fi
    break
  done
  if [ "$rc" -gt 128 ]; then wait "$pid" 2>/dev/null; r2=$?; [ "$r2" -ne 127 ] && rc=$r2; fi   # status of an interrupted wait
  rt_read XOUT "$f"; rm -f -- "${f:?}"; XRC=$rc
  return "$rc"
}
# xg CANCEL DIR args… : local git through xrun (XRC/XOUT).
xg() { local c="$1" d="$2"; shift 2; vsay "git -C ${d##*/} $*"; xrun "$c" "${GITENV[@]}" ${OBJENV[@]+"${OBJENV[@]}"} "${GBASE[@]}" -C "$d" "$@"; }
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
  local sc="" src; gv sc "$1" config --get core.sshCommand; src=$?
  [ "$src" -le 1 ] || return 1    # the config could not be read: assume a command is configured, never override it
  [ -n "$sc" ] && return 1
  return 0
}
# gnx CANCEL DIR args… : network git under the timeout, through xrun (XRC/XOUT; 124 = timed out).
gnx() {
  local c="$1" d="$2"; shift 2
  local -a se=(); if ssh_default "$d"; then se=(GIT_SSH_COMMAND='ssh -o BatchMode=yes -o ConnectTimeout=10'); fi
  vsay "git -C ${d##*/} $* (timeout ${TIMEOUT}s)"
  local -a cmd=("${GITENV[@]}" ${se[@]+"${se[@]}"} "${GBASE[@]}" -C "$d" "$@")
  if [ -n "$TIMEOUT_CMD" ]; then xrun "$c" "$TIMEOUT_CMD" -k 3 "$TIMEOUT" "${cmd[@]}"
  else xrun "$c" bounded_fallback "$TIMEOUT" "${cmd[@]}"; fi
}
first_line() { local s="$1"; s="${s%%$'\n'*}"; printf '%s' "${s:0:300}"; }
# git's meaningful error text: every "fatal:"/"error:" line joined with "; " (the first names the cause, e.g. "gpg failed
# to sign", the last the consequence), else the last line saying "could not"/"refused" (hints excluded), else the first line
err_line() {
  local s="$1" l r="" r2=""
  while IFS= read -r l; do
    l="${l##*$'\r'}"    # progress output ends in CR: keep what was printed last on the line
    case "$l" in
      fatal:*|error:*) r="${r:+$r; }$l" ;;
      hint:*) ;;
      *"Could not"*|*"could not"*|*refused*) r2="$l" ;;
    esac
  done <<<"$s"
  [ -n "$r" ] || r="$r2"
  [ -n "$r" ] || r="$(first_line "$s")"
  printf '%s' "${r:0:300}"
}
# stash_count_v VAR DIR → VAR = number of stash entries (0 when there is no stash ref); no subshell
# 1 (VAR empty) when git could not say: no stash ref is 0, a failed read is never read as 0
stash_count_v() {
  local n="" sr="" rc
  gv sr "$2" rev-parse -q --verify refs/stash; rc=$?
  if [ "$rc" -eq 1 ]; then printf -v "$1" '%s' 0; return 0; fi
  if [ "$rc" -eq 0 ] && gv n "$2" rev-list --walk-reflogs --count refs/stash; then
    case "$n" in ''|*[!0-9]*) ;; *) printf -v "$1" '%s' "$n"; return 0 ;; esac
  fi
  printf -v "$1" '%s' ""; return 1
}
# has_commit DIR SHA → 0 the commit is present, 1 it is not, 2 git could not say (never read as "not present")
has_commit() {
  g "$1" rev-parse -q --verify "$2^{commit}" >/dev/null 2>&1; local rc=$?
  [ "$rc" -le 1 ] && return "$rc"
  return 2
}
# is_anc DIR A B → 0 A is an ancestor of B, 1 it is not, 2 git could not say (a failed read is never "not an ancestor")
is_anc() { g "$1" merge-base --is-ancestor "$2" "$3" >/dev/null 2>&1; local rc=$?; [ "$rc" -le 1 ] && return "$rc"; return 2; }
# in_tree DIR TREEISH PATH → 0 PATH exists in TREEISH, 1 it does not, 2 git could not say
in_tree() { local o="" rc; gv o "$1" --literal-pathspecs ls-tree --name-only -z "$2" -- "$3"; rc=$?; [ "$rc" -eq 0 ] || return 2; [ -n "$o" ]; }
# path_state PATH → 0 PATH exists (a dangling symlink counts), 1 it is provably absent ("No such file or directory" / "Not a
# directory"), 2 it cannot be told (a parent cannot be searched, stat fails for another reason). Round 3 (R2-2, R2-3): a test
# that fails because of EACCES is never read as "absent": `[ -e ]` alone cannot tell the two apart.
path_state() {
  local p="$1" out
  [ -e "$p" ] || [ -L "$p" ] && return 0
  out=$(LC_ALL=C stat -- "$p" 2>&1) && return 0
  case "$out" in *"No such file or directory"*|*"Not a directory"*) return 1 ;; esac
  return 2
}
# op_in_progress DIR → prints the operation name and returns 0 when one is in progress, 1 when none is, 2 when it cannot be
# told (git could not say where its files are, or a file could not be examined): never "none" and never "in progress" (R2-3)
op_in_progress() {
  local d="$1" p fp st
  for p in rebase-merge rebase-apply MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD BISECT_LOG; do
    gitpath_v fp "$d" "$p" || return 2
    path_state "$fp"; st=$?
    case "$st" in
      0) case "$p" in rebase-*) echo rebase ;; MERGE_HEAD) echo merge ;; CHERRY_PICK_HEAD) echo cherry-pick ;; REVERT_HEAD) echo revert ;; *) echo bisect ;; esac
         return 0 ;;
      2) return 2 ;;
    esac
  done
  return 1
}
# index_locked DIR → 0 index.lock exists, 1 it does not, 2 it cannot be told
index_locked() {
  local fp st
  gitpath_v fp "$1" index.lock || return 2
  path_state "$fp"; st=$?
  [ "$st" -le 1 ] && return "$st"
  return 2
}

# ── results ───────────────────────────────────────────────────────────────
R_PATH=(); R_STATUS=(); R_DETAIL=(); R_ORDER=0
CONFLICT_BLOCKS=()
# Step 8's closing notices (extension wiring verdict, RESTART-REQUIRED, the exact
# repair command). Replayed unconditionally by print_summary: a wiring failure that
# only appeared mid-scroll was the defect this exists to remove (§11.4.201).
EXT_SUMMARY=()
INTERRUPTED=0
TOTAL_SEEN=0
rec() { # rel STATUS detail
  local rel det st="$2"
  rel=$(printf '%s' "$1" | LC_ALL=C tr -d '\000-\037\177'); det=$(printf '%s' "${3:-}" | LC_ALL=C tr -d '\000-\037\177')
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
# snapshot_init: the state directory (lock + snapshots). A directory the user named in UPDATE_STATE_DIR is used as it is
# (its mode is never changed); the default one is created 0700. The snapshot FILE is created on the first entry, so a
# run that changes nothing (or is refused by the lock) leaves no empty snapshot behind.
snapshot_init() {
  local base user=0
  if [ -n "${UPDATE_STATE_DIR:-}" ]; then base="$UPDATE_STATE_DIR"; user=1
  else base="${XDG_STATE_HOME:-${HOME:-}/.local/state}/constitution-update"; fi
  [ -n "$base" ] && [ "$base" != "/.local/state/constitution-update" ] || { warn "update.sh: cannot determine a state directory (HOME unset); set UPDATE_STATE_DIR"; return 1; }
  ( umask 077; mkdir -p -- "$base" ) 2>/dev/null || { warn "update.sh: cannot create state dir $(san "$base")"; return 1; }
  [ "$user" = 1 ] || chmod 700 -- "$base" 2>/dev/null
  [ -d "$base" ] && [ -w "$base" ] || { warn "update.sh: state dir not writable: $(san "$base")"; return 1; }
  STATE_DIR="$base"
  SNAP="$STATE_DIR/$(date -u +%Y%m%dT%H%M%SZ)-$$.jsonl"
  return 0
}
# snapshot_line REL ABS HEAD BRANCH STASHN → SNAP_LINE (the JSON line); returns 1 and prepares NOTHING when a field is not
# usable (round 6, F1): rel and path non-empty, HEAD a full lower-case hex object name, the stash count a number. The
# branch may be empty only for a detached HEAD, which the caller states by passing "" (it reads it without a capture).
# No subshell: nothing here can be cut by a signal, and an invalid field is refused instead of recorded empty.
SNAP_LINE=""; UMASK0=""
snapshot_line() {
  local r p h b n="${5:-0}"; SNAP_LINE=""
  [ -n "$1" ] && [ -n "$2" ] || return 1
  case "$3" in ''|*[!0-9a-f]*) return 1 ;; esac
  [ "${#3}" -ge 40 ] || return 1
  case "$n" in ''|*[!0-9]*) return 1 ;; esac
  jesc_v r "$1"; jesc_v p "$2"; jesc_v h "$3"; jesc_v b "$4"
  printf -v SNAP_LINE '{"repo":"%s","path":"%s","head":"%s","branch":"%s","stash_count":%s}' "$r" "$p" "$h" "$b" "$n"
}
# snapshot_append → writes SNAP_LINE (prepared by snapshot_line) to the snapshot file; 1 when it could not (the caller then
# changes nothing). The file is created on the first entry, mode 0600 (umask set in this shell, no subshell).
snapshot_append() {
  [ -n "$SNAP" ] || return 0
  [ -n "$SNAP_LINE" ] || return 1
  if [ ! -e "$SNAP" ]; then
    umask 077; : >"$SNAP" 2>/dev/null; local c=$?; umask "${UMASK0:-0022}"
    [ "$c" -eq 0 ] && chmod 600 -- "$SNAP" 2>/dev/null || { warn "update.sh: cannot write snapshot $(san "$SNAP")"; return 1; }
  fi
  printf '%s\n' "$SNAP_LINE" >>"$SNAP" 2>/dev/null || { SNAP_LINE=""; return 1; }
  SNAP_LINE=""; return 0
}
# snapshot_add REL ABS HEAD BRANCH STASHN → both steps (kept for the unit tests and callers that have no window to guard)
snapshot_add() { snapshot_line "$@" && snapshot_append; }
do_restore() {
  [ -f "$RESTORE" ] || { warn "update.sh: snapshot not found: $(san "$RESTORE")"; return 2; }
  command -v python3 >/dev/null 2>&1 || { warn "update.sh: --restore needs python3 to read the snapshot"; return 2; }
  echo "# Snapshot: $(san "$RESTORE")"
  echo "# NOTHING below was run. Review each line; 'reset --hard' discards uncommitted work in that repository."
  echo "# Your uncommitted changes of the run are in 'git stash list' only when a stash conflict was reported."
  python3 -I - "$RESTORE" <<'PY'
import json, re, shlex, sys
for n, line in enumerate(open(sys.argv[1], encoding="utf-8"), 1):
    line = line.strip()
    if not line:
        continue
    try:
        d = json.loads(line)
    except ValueError:
        print("# line %d unreadable, skipped" % n)
        continue
    # every field is checked before it is printed as a command (R2-7): a foreign or edited snapshot must not inject text
    if not isinstance(d, dict) or not isinstance(d.get("path"), str) or not d["path"] or not isinstance(d.get("head"), str) \
       or not re.fullmatch(r"[0-9a-f]{40,64}", d["head"]) or not isinstance(d.get("branch", ""), str) or d.get("branch", "").startswith("-"):
        print("# line %d is not a valid snapshot entry (path and a full hex head are required), skipped" % n)
        continue
    p = shlex.quote(d["path"])
    d["repo"] = str(d.get("repo", "")).replace("\r", "\\r").replace("\n", "\\n")   # a comment must stay on one line
    if d.get("branch"):
        print("git -C %s checkout %s && git -C %s reset --hard %s   # %s" % (p, shlex.quote(d["branch"]), p, d["head"], d["repo"]))
    else:
        print("git -C %s checkout --detach %s   # %s (was detached)" % (p, d["head"], d["repo"]))
PY
  return 0
}

# ── lock ──────────────────────────────────────────────────────────────────
LOCK_DIR=""; LOCK_OWNED=0
acquire_lock() { # abs-root
  local key; key=$(printf '%s' "$1" | cksum | tr -d ' \t' | cut -c1-16)
  if command -v flock >/dev/null 2>&1; then
    exec 9>"$STATE_DIR/lock-$key" || return 1
    flock -n 9 || return 4
    LOCK_OWNED=1; return 0
  fi
  LOCK_DIR="$STATE_DIR/lock-$key.d"
  if mkdir "$LOCK_DIR" 2>/dev/null; then printf '%s\n' "$$" >"$LOCK_DIR/pid"; LOCK_OWNED=1; return 0; fi
  local op stale=0; op=$(cat "$LOCK_DIR/pid" 2>/dev/null)
  if [ -n "$op" ]; then
    kill -0 "$op" 2>/dev/null || stale=1
  elif [ -n "$(find "$LOCK_DIR" -maxdepth 0 -mmin +1 2>/dev/null)" ]; then
    stale=1    # no pid file and older than the grace minute: the run that created it died before writing its pid
  fi
  if [ "$stale" = 1 ]; then
    rm -f -- "${LOCK_DIR:?}/pid"; rmdir -- "$LOCK_DIR" 2>/dev/null
    if mkdir "$LOCK_DIR" 2>/dev/null; then printf '%s\n' "$$" >"$LOCK_DIR/pid"; LOCK_OWNED=1; return 0; fi
  fi
  return 4
}
release_lock() { # only a lock this run took (a refused run must never remove the holder's lock)
  if [ "$LOCK_OWNED" = 1 ] && [ -n "$LOCK_DIR" ]; then rm -f -- "${LOCK_DIR:?}/pid"; rmdir -- "${LOCK_DIR:?}" 2>/dev/null; fi
}

on_signal() { INTERRUPTED=1; }
on_exit() { vbr_cleanup; rt_cleanup; release_lock; }

# ── per-repository logic ──────────────────────────────────────────────────
ROOT_ABS=""
CONST_HEAD_BEFORE=""   # root-level hook trigger bookkeeping

order_remotes() { # dir branch → remote names, preferred first
  local d="$1" br="$2" all pref first="" r seen=" "
  all=$(g "$d" remote 2>/dev/null) || return 2     # the remote list could not be read: never "no remotes"
  pref=""
  if [ -n "$br" ]; then pref=$(g "$d" config --get "branch.$br.remote" 2>/dev/null); [ $? -le 1 ] || return 2; fi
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
# has_ref DIR NAME → 0 the remote-tracking ref exists, 1 it does not, 2 git could not say (never read as "does not exist")
has_ref() { g "$1" rev-parse -q --verify "refs/remotes/$2^{commit}" >/dev/null 2>&1; local rc=$?; [ "$rc" -le 1 ] && return "$rc"; return 2; }

# fetch_target DIR BRANCHES(space list) PREFERRED_BR → sets TARGET (ref), TARGET_REMOTE, TARGET_BRANCH, FETCH_NOTE
# Every remote is fetched (each bounded); the candidates are compared and the FRESHEST one wins: a remote whose branch
# is a descendant of the others. Diverging remotes are reported and the preferred one (the branch's own remote, then
# origin, then alphabetical) is used. A remote that fails is only a fallback problem unless none answers.
TARGET=""; TARGET_REMOTE=""; TARGET_BRANCH=""; FETCH_NOTE=""; FETCH_FAILS=""
fetch_target() {
  local d="$1" cands="$2" ubr="$3" r b out rc fails="" found i j first=""
  TARGET=""; TARGET_REMOTE=""; TARGET_BRANCH=""; FETCH_NOTE=""; FETCH_FAILS=""
  local remotes orc; remotes=$(order_remotes "$d" "$ubr"); orc=$?
  [ "$orc" = 0 ] || { FETCH_FAILS="the list of remotes could not be read"; return 3; }
  [ -n "$remotes" ] || { FETCH_FAILS="no remote configured"; return 3; }
  local -a refs=() rems=() brs=()
  for r in $remotes; do
    [ "$INTERRUPTED" = 1 ] && return 9
    [ -n "$first" ] || first="$r"
    if [ "$NOFETCH" = 0 ] && [ "$DRY" = 0 ]; then
      gnx 1 "$d" fetch --no-recurse-submodules "$r"; out=$XOUT; rc=$XRC
      [ "$INTERRUPTED" = 1 ] && return 9
      if [ "$rc" -ne 0 ]; then
        if [ "$rc" = 124 ] || [ "$rc" = 137 ]; then fails="${fails:+$fails; }$r: timed out after ${TIMEOUT}s"
        else fails="${fails:+$fails; }$r: $(san "$(err_line "$out")")"; fi
        continue
      fi
    fi
    found=0; local hrc
    for b in $cands; do
      has_ref "$d" "$r/$b"; hrc=$?
      if [ "$hrc" -eq 2 ]; then fails="${fails:+$fails; }$r: cannot read refs/remotes/$r/$b (git failed)"; found=2; break; fi
      if [ "$hrc" -eq 1 ] && [ "$NOFETCH" = 0 ] && [ "$DRY" = 0 ]; then
        gnx 1 "$d" fetch --no-recurse-submodules "$r" "+refs/heads/$b:refs/remotes/$r/$b"
        [ "$INTERRUPTED" = 1 ] && return 9
        has_ref "$d" "$r/$b"; hrc=$?
        if [ "$hrc" -eq 2 ]; then fails="${fails:+$fails; }$r: cannot read refs/remotes/$r/$b (git failed)"; found=2; break; fi
      fi
      if [ "$hrc" -eq 0 ]; then refs+=("refs/remotes/$r/$b"); rems+=("$r"); brs+=("$b"); found=1; break; fi
    done
    [ "$found" -ne 0 ] || fails="${fails:+$fails; }$r: branch ${cands%% *} not found"
  done
  FETCH_FAILS="$fails"
  [ "${#refs[@]}" -gt 0 ] || return 1
  local best=0 bs cs arc brc
  # every comparison here chooses WHICH remote tip the update goes to: a read that fails is never read as "same commit" or
  # "not an ancestor" (round 7): no target is chosen and the caller reports FAILED
  for ((i=1;i<${#refs[@]};i++)); do
    gv cs "$d" rev-parse --verify "${refs[$i]}" && [ -n "$cs" ] && gv bs "$d" rev-parse --verify "${refs[$best]}" && [ -n "$bs" ] \
      || { FETCH_FAILS="cannot read the remote-tracking refs (git failed)"; return 1; }
    [ "$cs" = "$bs" ] && continue
    is_anc "$d" "${refs[$best]}" "${refs[$i]}"; arc=$?
    [ "$arc" -le 1 ] || { FETCH_FAILS="cannot compare the remote-tracking refs (git failed)"; return 1; }
    if [ "$arc" -eq 0 ]; then
      FETCH_NOTE="${FETCH_NOTE:+$FETCH_NOTE; }${rems[$i]} is ahead of ${rems[$best]}, using ${rems[$i]}"; best=$i
    fi
  done
  gv bs "$d" rev-parse --verify "${refs[$best]}" && [ -n "$bs" ] || { FETCH_FAILS="cannot read the remote-tracking refs (git failed)"; return 1; }
  for ((j=0;j<${#refs[@]};j++)); do
    [ "$j" = "$best" ] && continue
    gv cs "$d" rev-parse --verify "${refs[$j]}" && [ -n "$cs" ] || { FETCH_FAILS="cannot read the remote-tracking refs (git failed)"; return 1; }
    [ "$cs" = "$bs" ] && continue
    is_anc "$d" "${refs[$j]}" "${refs[$best]}"; arc=$?; is_anc "$d" "${refs[$best]}" "${refs[$j]}"; brc=$?
    { [ "$arc" -le 1 ] && [ "$brc" -le 1 ]; } || { FETCH_FAILS="cannot compare the remote-tracking refs (git failed)"; return 1; }
    if [ "$arc" -eq 1 ] && [ "$brc" -eq 1 ]; then
      FETCH_NOTE="${FETCH_NOTE:+$FETCH_NOTE; }${rems[$j]} diverges from ${rems[$best]} (using ${rems[$best]})"
    fi
  done
  TARGET="${refs[$best]}"; TARGET_REMOTE="${rems[$best]}"
  # shellcheck disable=SC2034
  TARGET_BRANCH="${brs[$best]}"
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
# merge_tree_ok DIR → 0 when this git has `merge-tree --write-tree` (git >= 2.38, decided from `git --version`), 1 when it has not (or
# the version text cannot be parsed: the safe answer, the repository is then SKIPPED), 2 when the version could not be read or the
# probe failed on a git that has the option (never read as "unsupported"). HEAD HEAD merges a commit with itself: the result is HEAD's
# own tree, so no object is written (also in dry-run, where the real object store must stay untouched).
# UPDATE_ASSUME_NO_MERGE_TREE=1 simulates a git without it.
merge_tree_ok() {
  [ -z "${UPDATE_ASSUME_NO_MERGE_TREE:-}" ] || return 1
  local gvs="" maj min
  gv gvs "$1" --version || return 2
  gvs="${gvs#git version }"; maj="${gvs%%.*}"; min="${gvs#*.}"; min="${min%%.*}"
  case "$maj$min" in ''|*[!0-9]*) return 1 ;; esac
  if [ "$maj" -lt 2 ] || { [ "$maj" -eq 2 ] && [ "$min" -lt 38 ]; }; then return 1; fi
  g "$1" merge-tree --write-tree HEAD HEAD >/dev/null 2>&1 && return 0
  return 2
}

# process_repo REL ABS KIND(own|third) PINNED
process_repo() {
  local rel="$1" d="$2" kind="$3" pinned="$4"
  TOTAL_SEEN=$((TOTAL_SEEN+1))
  local op oprc ilrc
  cap op op_in_progress "$d"; oprc=$?    # 0 in progress, 1 none, 2 cannot be told (a failed read is FAILED, never a false "in progress")
  case "$oprc" in
    0) rec "$rel" SKIPPED "a $op is in progress here; finish or abort it, then re-run"; return ;;
    1) ;;
    *) rec "$rel" FAILED "cannot tell whether a rebase, merge, cherry-pick, revert or bisect is in progress (git could not say where its files are, or a file could not be examined), state unchanged"; return ;;
  esac
  index_locked "$d"; ilrc=$?
  case "$ilrc" in
    0) rec "$rel" SKIPPED "index.lock is held (another git process, or a stale lock); state unchanged"; return ;;
    1) ;;
    *) rec "$rel" FAILED "cannot tell whether index.lock is held (git could not say where it is, or the file could not be examined), state unchanged"; return ;;
  esac
  local umv=""; gv umv "$d" -c core.quotepath=off diff --name-only --diff-filter=U || { rec "$rel" FAILED "cannot read the unmerged files, state unchanged"; return; }
  if [ -n "$umv" ]; then rec "$rel" SKIPPED "unmerged files present; resolve them first"; return; fi
  # captures through gv (no $(…) subshell a signal could cut, round 6): every value below decides a later write
  local pre brn dirty="" shallow="" prc stv="" shv=""
  local hrc0; gv pre "$d" rev-parse -q --verify HEAD; hrc0=$?    # 1 = unborn HEAD; another status is a failed read
  [ "$hrc0" -le 1 ] || { rec "$rel" FAILED "cannot read HEAD, state unchanged"; return; }
  [ "$hrc0" -eq 0 ] && [ -n "$pre" ] || { rec "$rel" SKIPPED "no commits yet (unborn HEAD)"; return; }
  gv brn "$d" symbolic-ref -q --short HEAD; prc=$?    # 1 = detached HEAD; anything else is an error and is not read as "detached"
  [ "$prc" -le 1 ] || { rec "$rel" FAILED "cannot read HEAD, state unchanged"; return; }
  gv shv "$d" rev-parse --is-shallow-repository || { rec "$rel" FAILED "cannot tell whether the repository is shallow, state unchanged"; return; }
  [ "$shv" = true ] && shallow=" (shallow)"
  gv stv "$d" status --porcelain --ignore-submodules=all --untracked-files=no || { rec "$rel" FAILED "cannot read the work tree status, state unchanged"; return; }
  [ -n "$stv" ] && dirty=1

  if [ "$kind" = third ]; then process_third "$rel" "$d" "$pre" "$pinned" "$dirty" "$shallow"; return; fi

  # candidate branches and the branch's own upstream name
  local ubr="" cands="" mref
  if [ -n "$brn" ]; then
    local mrc; gv mref "$d" config --get "branch.$brn.merge"; mrc=$?    # 1 = no upstream configured
    [ "$mrc" -le 1 ] || { rec "$rel" FAILED "cannot read the upstream of branch $(san "$brn"), state unchanged"; return; }
    ubr="$brn"
    cands="${mref#refs/heads/}"; [ -n "$cands" ] || cands="$brn"
  else
    cands="$BRANCH_DEFAULT"; [ "$BRANCH_DEFAULT" = main ] && cands="main master"
  fi
  fetch_target "$d" "$cands" "$ubr"; local frc=$?
  [ "$frc" = 9 ] && { rec "$rel" INTERRUPTED "stopped while fetching; nothing changed"; return; }
  if [ "$frc" -ne 0 ]; then
    local remv=""; gv remv "$d" remote || { rec "$rel" FAILED "cannot list the remotes, local state unchanged"; return; }
    if [ -z "$remv" ]; then rec "$rel" SKIPPED "no remote configured"; return; fi
    if [ "$NOFETCH" = 1 ] || [ "$DRY" = 1 ]; then rec "$rel" SKIPPED "no cached remote-tracking ref for ${cands%% *}; run without --no-fetch/--dry-run"; return; fi
    case "$FETCH_FAILS" in
      *"not found"*) if ! printf '%s' "$FETCH_FAILS" | grep -qE 'timed out|fatal|error|unable|Could not|resolve|refused|denied'; then
                       rec "$rel" SKIPPED "no upstream branch ${cands%% *} on any remote"; return; fi ;;
    esac
    rec "$rel" FAILED "could not update, local state unchanged: $FETCH_FAILS"; return
  fi
  local ahead="" behind="" mbo="" mbc
  gv mbo "$d" merge-base HEAD "$TARGET"; mbc=$?    # 1 = no common history; another status is a failed read
  if [ "$mbc" -gt 1 ]; then rec "$rel" FAILED "cannot read the history of ${TARGET#refs/remotes/}, state unchanged"; return; fi
  if [ "$mbc" -eq 1 ]; then
    if [ -n "$shallow" ] && [ "$NOFETCH" = 0 ] && [ "$DRY" = 0 ]; then
      gnx 1 "$d" fetch --no-recurse-submodules --unshallow "$TARGET_REMOTE" || { [ "$INTERRUPTED" = 1 ] || gnx 1 "$d" fetch --no-recurse-submodules --deepen=100000 "$TARGET_REMOTE"; }
      [ "$INTERRUPTED" = 1 ] && { rec "$rel" INTERRUPTED "stopped while fetching; nothing changed"; return; }
    fi
    gv mbo "$d" merge-base HEAD "$TARGET" || { rec "$rel" FAILED "no common history with ${TARGET#refs/remotes/}${shallow}; state unchanged"; return; }
  fi
  # the counts decide update / rebase / up-to-date: a failed read is never read as 0 (that dropped local commits, round 7)
  gv ahead "$d" rev-list --count "$TARGET..HEAD" && gv behind "$d" rev-list --count "HEAD..$TARGET" \
    || { rec "$rel" FAILED "cannot count the commits against ${TARGET#refs/remotes/}, state unchanged"; return; }
  case "$ahead" in ''|*[!0-9]*) rec "$rel" FAILED "cannot count the commits against ${TARGET#refs/remotes/}, state unchanged"; return ;; esac
  case "$behind" in ''|*[!0-9]*) rec "$rel" FAILED "cannot count the commits against ${TARGET#refs/remotes/}, state unchanged"; return ;; esac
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
    local unp=""; gv unp "$d" rev-list --count HEAD --not --remotes || { rec "$rel" FAILED "cannot count the unpushed commits, state unchanged"; return; }
    case "$unp" in ''|*[!0-9]*) rec "$rel" FAILED "cannot count the unpushed commits, state unchanged"; return ;; esac
    if [ "$unp" -ne "$ahead" ]; then
      rec "$rel" SKIPPED "detached HEAD ${pre:0:7} is on another remote branch but not on $on ($(plural $((ahead-unp))) of it already pushed elsewhere); only a fast-forward is done. Check out a branch to rebase"; return
    fi
  fi
  # Local MERGE commits: `rebase --rebase-merges` re-creates a merge commit by re-merging, which silently DROPS any manual
  # change made inside it. The result is verified against a plain merge below; without `merge-tree --write-tree` it is not attempted.
  local nmerges=0 mtrc
  if [ "$cls" = REBASE ]; then
    gv nmerges "$d" rev-list --merges --count "$TARGET..HEAD" || { rec "$rel" FAILED "cannot count the local merge commits, state unchanged"; return; }
    case "$nmerges" in ''|*[!0-9]*) rec "$rel" FAILED "cannot count the local merge commits, state unchanged"; return ;; esac
  fi
  if [ "$nmerges" -gt 0 ]; then
    merge_tree_ok "$d"; mtrc=$?
    if [ "$mtrc" -eq 2 ]; then rec "$rel" FAILED "cannot tell whether this git can verify a rebase of merge commits (merge-tree failed), state unchanged"; return; fi
    if [ "$mtrc" -ne 0 ]; then
      rec "$rel" SKIPPED "$(plural "$nmerges" | sed 's/commit/merge commit/') among the local commits; this git has no 'merge-tree --write-tree' (git < 2.38) to verify a rebase of merges, so none is attempted. Merge instead: git -C $(printf '%q' "$d") merge --no-ff $on"
      return
    fi
  fi
  [ "$INTERRUPTED" = 1 ] && return
  vbr_update "$rel" "$d" "$cls" "$pre" "$brn" "$dirty" "$ahead" "$behind" "$on" "$nmerges" "$note"
}

# ── verify-before-rewrite ─────────────────────────────────────────────────
# The rebase (or fast-forward) is computed and checked in a temporary detached linked worktree; the user's branch,
# index, work tree and stash list are written only after everything that can fail has been verified (N1/N2).
VTMP=""; VWT=""; VREPO=""
vbr_cleanup() { # remove the temporary worktree (and, in dry-run, its temporary object directory); idempotent
  [ -n "$VTMP" ] || return 0
  local t="$VTMP" w="$VWT" r="$VREPO"
  VTMP=""; VWT=""; VREPO=""; OBJENV=()
  if [ -n "$r" ] && [ -e "$w" ]; then
    g "$w" rebase --abort >/dev/null 2>&1
    g "$r" worktree remove --force --force "$w" >/dev/null 2>&1
  fi
  [ -n "$r" ] && g "$r" worktree prune >/dev/null 2>&1
  case "$t" in "${TMPDIR:-/tmp}"/update-sh-wt.*) rm -rf -- "${t:?}" ;; esac
  return 0
}
# untracked_collisions DIR PRE RESULT → the untracked paths (or untracked files standing where a directory must go, or
# untracked files inside a directory the update replaces by a file) that moving the work tree from PRE to RESULT would
# overwrite; one per line. Ignored files count (read-tree refuses them).
untracked_collisions() {
  local d="$1" pre="$2" res="$3" p q df lf rc crc
  rt_file || return 1; df="$RT_FILE"
  # every git read here decides whether the update may overwrite a file: a failed read fails the whole answer (return 1),
  # it is never read as "no collision" (round 7)
  g "$d" -c core.quotepath=off diff -z --name-only --no-renames --diff-filter=AT "$pre" "$res" >"$df" 2>/dev/null || { rm -f -- "${df:?}"; return 1; }
  while IFS= read -r -d '' p; do
    in_tree "$d" "$pre" "$p"; crc=$?
    [ "$crc" -le 1 ] || { rm -f -- "${df:?}"; return 1; }
    if [ -d "$d/$p" ] && [ ! -L "$d/$p" ] && [ "$crc" -eq 0 ]; then
      # a tracked directory that becomes a file: every untracked or ignored file inside it is in the way
      rt_file || { rm -f -- "${df:?}"; return 1; }; lf="$RT_FILE"
      g "$d" -c core.quotepath=off ls-files -z --others -- "$p" >"$lf" 2>/dev/null; rc=$?
      if [ "$rc" -ne 0 ]; then rm -f -- "${df:?}" "${lf:?}"; return 1; fi
      tr '\0' '\n' <"$lf"; rm -f -- "${lf:?}"
      continue
    fi
    q="$p"
    while :; do
      if [ -L "$d/$q" ] || { [ -e "$d/$q" ] && { [ "$q" = "$p" ] || [ ! -d "$d/$q" ]; }; }; then
        in_tree "$d" "$pre" "$q"; crc=$?
        [ "$crc" -le 1 ] || { rm -f -- "${df:?}"; return 1; }
        [ "$crc" -eq 0 ] || printf '%s\n' "$q"
        break
      fi
      [ "${q%/*}" = "$q" ] && break
      q="${q%/*}"
    done
  done <"$df"
  rm -f -- "${df:?}"
  return 0
}
# hidden_edits DIR → HIDDEN_LIST (one path per line, with why): tracked files that carry the assume-unchanged bit and whose
# work-tree file differs from the index. Round 3 (R2-1): `git status`, `git diff` and `git stash create` all HONOUR that bit, so
# such an edit is in no stash entry and every check this script makes says "no change"; clearing or switching the work tree
# then overwrites it while the run reports "local changes kept". The real condition is "the file differs from the index
# blob", so it is compared directly (`git hash-object`, which applies the file's clean filters like `git add`; a symlink by
# its target text). Returns 0 none, 1 found, 2 the comparison could not be made (a failed read is never "none").
# Not covered: a changed mode bit alone; skip-worktree files (git leaves those alone, measured by the reviewer); the
# fsmonitor-valid bit (this script runs git with core.fsmonitor=false, which clears it).
HIDDEN_LIST=""
hidden_edits() {
  local d="$1" lf sf tf bf ent tag p rec meta mode blob cur st found="" why rc
  HIDDEN_LIST=""
  rt_file || return 2; lf="$RT_FILE"
  g "$d" ls-files -v -z >"$lf" 2>/dev/null || { rm -f -- "${lf:?}"; return 2; }
  while IFS= read -r -d '' ent; do
    tag="${ent:0:1}"; p="${ent:2}"
    case "$tag" in [a-z]) ;; *) continue ;; esac    # a lower-case tag is the assume-unchanged bit
    rt_file || { rm -f -- "${lf:?}"; return 2; }; sf="$RT_FILE"
    g "$d" --literal-pathspecs ls-files -s -z -- "$p" >"$sf" 2>/dev/null || { rm -f -- "${lf:?}" "${sf:?}"; return 2; }
    rec=""; IFS= read -r -d '' rec <"$sf"; rm -f -- "${sf:?}"
    [ -n "$rec" ] || { rm -f -- "${lf:?}"; return 2; }
    meta="${rec%%$'\t'*}"; set -- $meta; mode="${1:-}"; blob="${2:-}"
    case "$mode" in 160000) continue ;; 100644|100755|120000) ;; *) rm -f -- "${lf:?}"; return 2 ;; esac
    [ -n "$blob" ] || { rm -f -- "${lf:?}"; return 2; }
    why=""
    path_state "$d/$p"; st=$?
    if [ "$st" -eq 2 ]; then rm -f -- "${lf:?}"; return 2
    elif [ "$st" -eq 1 ]; then why="deleted"
    elif [ -L "$d/$p" ]; then
      if [ "$mode" != 120000 ]; then why="now a symbolic link"
      else
        local tt=""
        rt_file || { rm -f -- "${lf:?}"; return 2; }; tf="$RT_FILE"
        rt_file || { rm -f -- "${lf:?}" "${tf:?}"; return 2; }; bf="$RT_FILE"
        tt=$(readlink -- "$d/$p") || { rm -f -- "${lf:?}" "${tf:?}" "${bf:?}"; return 2; }
        printf '%s' "$tt" >"$tf"
        g "$d" cat-file blob "$blob" >"$bf" 2>/dev/null; rc=$?
        if [ "$rc" -ne 0 ]; then rm -f -- "${lf:?}" "${tf:?}" "${bf:?}"; return 2; fi
        cmp -s -- "$tf" "$bf" || why="symbolic link target changed"
        rm -f -- "${tf:?}" "${bf:?}"
      fi
    elif [ -d "$d/$p" ]; then why="now a directory"
    elif [ "$mode" = 120000 ]; then why="no longer a symbolic link"
    else
      cur=""; gv cur "$d" hash-object -- "$p" || { rm -f -- "${lf:?}"; return 2; }
      [ -n "$cur" ] || { rm -f -- "${lf:?}"; return 2; }
      [ "$cur" = "$blob" ] || why="edited"
    fi
    [ -z "$why" ] || found="${found:+$found$'\n'}$p ($why)"
  done <"$lf"
  rm -f -- "${lf:?}"
  HIDDEN_LIST="$found"
  [ -z "$found" ]
}
# hidden_refusal LIST → the SKIPPED text for a repository that holds such edits
hidden_refusal() {
  local l="${1//$'\n'/, }"
  printf '%s' "an uncommitted change to a file marked assume-unchanged is invisible to git (no stash entry can hold it) and would be overwritten: ${l:0:600}; undo the marker (git update-index --no-assume-unchanged <file>), then commit or stash the change and re-run; state unchanged"
}
# vbr_update REL DIR CLS PRE BRANCH DIRTY AHEAD BEHIND ON NMERGES NOTE
vbr_update() {
  local rel="$1" d="$2" cls="$3" pre="$4" brn="$5" dirty="$6" ahead="$7" behind="$8" on="$9" nmerges="${10}" note="${11}" expect=""
  local -a rcfg=(-c rebase.updateRefs=false -c rebase.backend=merge -c rebase.autoSquash=false -c rebase.autoStash=false
                 -c gc.auto=0 -c maintenance.auto=false -c submodule.recurse=false)
  local stash="" result="" files fl coll herc
  # 0. edits git cannot see (assume-unchanged): refused before anything is written (R2-1); the dry-run says the same
  hidden_edits "$d"; herc=$?
  if [ "$herc" -eq 2 ]; then rec "$rel" FAILED "cannot compare the files marked assume-unchanged with the index, so an edit hidden from git could not be ruled out; state unchanged"; return; fi
  if [ "$herc" -eq 1 ]; then rec "$rel" SKIPPED "$(hidden_refusal "$HIDDEN_LIST")"; return; fi
  # 1. the temporary worktree (always for a rebase or uncommitted changes; a clean fast-forward needs none)
  if [ "$cls" = REBASE ] || [ -n "$dirty" ]; then
    VTMP=$(mktemp -d "${TMPDIR:-/tmp}/update-sh-wt.XXXXXX") || { rec "$rel" FAILED "cannot create a temporary directory; nothing changed"; return; }
    VWT="$VTMP/wt"; VREPO="$d"
    if [ "$DRY" = 1 ]; then
      local robj; gitpath_v robj "$d" objects || { vbr_cleanup; rec "$rel" FAILED "cannot determine where git keeps its objects; nothing changed"; return; }
      mkdir -p "$VTMP/objects" "$VTMP/nohooks"
      OBJENV=(GIT_OBJECT_DIRECTORY="$VTMP/objects" GIT_ALTERNATE_OBJECT_DIRECTORIES="$robj")
      rcfg+=(-c core.hooksPath="$VTMP/nohooks" -c rerere.enabled=false)
    fi
    # the plain merge the rebased tree must equal (R2-4: computed HERE, after the dry-run's temporary object directory is in force,
    # so `merge-tree --write-tree` never writes into the real object store of a dry run)
    if [ "$nmerges" -gt 0 ]; then
      expect=$(g "$d" merge-tree --write-tree "$TARGET" "$pre" 2>/dev/null) && expect="${expect%%$'\n'*}" || expect=""
    fi
    # uncommitted tracked changes as a stash commit: objects only, nothing in the tree or the stash list changes
    if [ -n "$dirty" ]; then
      stash=$(g "$d" stash create "update.sh: autostash" 2>/dev/null)
      [ -n "$stash" ] || { vbr_cleanup; rec "$rel" FAILED "could not record your uncommitted changes; nothing changed"; return; }
    fi
    xg 1 "$d" worktree add --no-checkout --detach "$VWT" "$pre"
    if [ "$INTERRUPTED" = 1 ]; then vbr_cleanup; rec "$rel" INTERRUPTED "stopped before the check; nothing changed"; return; fi
    [ "$XRC" -eq 0 ] || { files=$XOUT; vbr_cleanup; rec "$rel" FAILED "could not create the temporary worktree, nothing changed: $(san "$(err_line "$files")")"; return; }
    local base="$pre"; [ "$cls" = UPDATE ] && base="$TARGET"
    GIT_LFS_SKIP_SMUDGE=1 xg 1 "$VWT" "${rcfg[@]}" reset -q --hard "$base"
    if [ "$INTERRUPTED" = 1 ]; then vbr_cleanup; rec "$rel" INTERRUPTED "stopped before the check; nothing changed"; return; fi
    [ "$XRC" -eq 0 ] || { files=$XOUT; vbr_cleanup; rec "$rel" FAILED "could not check out the temporary worktree, nothing changed: $(san "$(err_line "$files")")"; return; }
    # 2. the rebase, in the temporary worktree
    if [ "$cls" = REBASE ]; then
      GIT_LFS_SKIP_SMUDGE=1 xg 1 "$VWT" "${rcfg[@]}" rebase --no-autostash --rebase-merges "$TARGET"
      local rbout="$XOUT" rbrc="$XRC"
      if [ "$INTERRUPTED" = 1 ]; then vbr_cleanup; rec "$rel" INTERRUPTED "stopped during the rebase check; nothing changed"; return; fi
      if [ "$rbrc" -ne 0 ]; then
        if [ "$(op_in_progress "$VWT")" = rebase ]; then
          files=$(unmerged_files "$VWT")
          if [ -n "$files" ]; then
            fl="${files//$'\n'/, }"
            rec "$rel" CONFLICT "rebase onto $on conflicts in: $fl; nothing changed"
            blk "$rel" rebase "$(join_files "$files")" "$d" "$pre" "$on"
          else
            rec "$rel" FAILED "rebase onto $on stopped (no conflicting file), nothing changed: $(san "$(err_line "$rbout")")"
          fi
        else
          rec "$rel" FAILED "rebase onto $on did not start, nothing changed: $(san "$(err_line "$rbout")")"
        fi
        vbr_cleanup; return
      fi
      result=$(g "$VWT" rev-parse -q --verify HEAD 2>/dev/null)
      if [ "$nmerges" -gt 0 ]; then
        local ptree; ptree=$(g "$VWT" rev-parse -q --verify 'HEAD^{tree}' 2>/dev/null)
        if [ -z "$expect" ] || [ "$ptree" != "$expect" ]; then
          rec "$rel" CONFLICT "rebasing onto $on would drop manual changes made inside a local merge commit (the result differs from a plain merge of both sides); nothing changed"
          blk "$rel" evilmerge "" "$d" "$pre" "$on"
          vbr_cleanup; return
        fi
      fi
    else
      result=$(g "$d" rev-parse -q --verify "$TARGET" 2>/dev/null)
    fi
    # 3. the uncommitted changes must re-apply cleanly on the result
    if [ -n "$stash" ]; then
      xg 1 "$VWT" "${rcfg[@]}" stash apply "$stash"
      local sarc="$XRC" saout="$XOUT"
      if [ "$INTERRUPTED" = 1 ]; then vbr_cleanup; rec "$rel" INTERRUPTED "stopped during the check; nothing changed"; return; fi
      files=$(unmerged_files "$VWT")
      if [ "$sarc" -ne 0 ] || [ -n "$files" ]; then
        fl="${files//$'\n'/, }"
        rec "$rel" CONFLICT "your uncommitted changes conflict with the update in: ${fl:-$(san "$(err_line "$saout")")}; nothing changed"
        blk "$rel" dirty "$(join_files "$files")" "$d" "$pre" "$on"
        vbr_cleanup; return
      fi
    fi
    # the temporary worktree (and, in dry-run, its object directory holding the result commit) stays until the collision
    # check below has read the result: a read of an object that was already removed is an error, never "no collision"
  else
    result=$(g "$d" rev-parse -q --verify "$TARGET" 2>/dev/null)
  fi
  [ -n "$result" ] || { vbr_cleanup; rec "$rel" FAILED "could not read the verified result; nothing changed"; return; }
  # 4. untracked files in the way
  local ccrc; cap coll untracked_collisions "$d" "$pre" "$result"; ccrc=$?
  vbr_cleanup
  [ "$ccrc" = 0 ] || { rec "$rel" FAILED "cannot tell whether untracked files are in the way, nothing changed"; return; }
  if [ -n "$coll" ]; then
    rec "$rel" CONFLICT "untracked files would be overwritten by the update: ${coll//$'\n'/, }; nothing changed"
    blk "$rel" blocked "$(join_files "$coll")" "$d" "$pre" "$on"
    return
  fi
  local d2=""; [ -n "$dirty" ] && d2="; local changes would be re-applied"
  if [ "$DRY" = 1 ]; then
    if [ "$cls" = UPDATE ]; then rec "$rel" WOULD-UPDATE "fast-forward $(plural "$behind") to $on$d2 (verified)"
    else rec "$rel" WOULD-REBASE "$(plural "$ahead") local on top of $(plural "$behind") from $on$d2 (verified)"; fi
    return
  fi
  [ "$INTERRUPTED" = 1 ] && { rec "$rel" INTERRUPTED "stopped after the check; nothing changed"; return; }
  # 5. publish: safety snapshot (nothing changed yet), then the publish step, which runs in its own process group and is
  # never stopped half-way (apply_result); an interrupt that arrives during it is recorded and reported once it is complete
  # Everything that decides the write is read and the snapshot line is composed BEFORE the final check; between the check and
  # the write there is nothing but the check (round 6, F1/F3: no capture may run after the last INTERRUPTED check).
  # publish-time ancestry invariant (round 7): the verified result must descend from what the update starts from (a fast-forward
  # has HEAD as ancestor, a rebase has the upstream target as ancestor); anything else, or a read that fails, is refused
  local anc
  if [ "$cls" = UPDATE ]; then is_anc "$d" "$pre" "$result"; anc=$?; else is_anc "$d" "$TARGET" "$result"; anc=$?; fi
  if [ "$anc" -ne 0 ]; then rec "$rel" FAILED "the verified result is not a descendant of $([ "$cls" = UPDATE ] && echo 'HEAD' || echo "$on")$([ "$anc" -eq 2 ] && echo ' (git could not say)'); nothing changed"; return; fi
  local sc_pre; stash_count_v sc_pre "$d" || { rec "$rel" FAILED "cannot read the stash list, nothing changed"; return; }
  snapshot_line "$rel" "$d" "$pre" "$brn" "$sc_pre" || { rec "$rel" FAILED "cannot prepare the safety snapshot (a field is empty or not valid); nothing changed"; return; }
  # @final-check publish
  [ "$INTERRUPTED" = 1 ] && { rec "$rel" INTERRUPTED "stopped after the check; nothing changed"; return; }
  # @write publish
  snapshot_append || { rec "$rel" FAILED "cannot write the safety snapshot; nothing changed"; return; }
  XGUARD=1 XKEEP9=1 apply_result "$d" "$pre" "$result" "$brn" "$stash" "$on"; local arc=$? inote=""
  [ "$INTERRUPTED" = 1 ] && inote="; an interrupt arrived during the publish step, which was completed first"
  case "$arc" in
    0) # the range is the RECORDED result (the publish step checked that HEAD is it), never a re-read of the live HEAD
       # (AP_MSG is empty here unless the run's own stash entry could not be dropped: "; a copy … stays in 'git stash list'")
       if [ "$cls" = UPDATE ]; then rec "$rel" UPDATED "$(plural "$behind") from $on, ${pre:0:7}..${result:0:7}${dirty:+; local changes kept}$note$AP_MSG$inote"
       else rec "$rel" REBASED "$(plural "$ahead") local on top of $(plural "$behind") from $on, ${pre:0:7}..${result:0:7}${dirty:+; local changes kept}$note$AP_MSG$inote"; fi ;;
    2) rec "$rel" FAILED "$AP_MSG; nothing changed$inote" ;;
    125) rec "$rel" INTERRUPTED "stopped after the check; nothing changed" ;;
    4) rec "$rel" CONFLICT "updated, but re-applying your uncommitted changes conflicted: ${AP_FILES//$'\n'/, }$inote"
       blk "$rel" stash "$(join_files "$AP_FILES")" "$d" "$pre" "$on" ;;
    *) rec "$rel" CONFLICT "$AP_MSG$inote"; blk "$rel" unrestored "" "$d" "$pre" "$on" ;;
  esac
}
# apply_result DIR PRE RESULT BRANCH STASH ON → 0 published; 2 nothing changed (AP_MSG); 3 state needs a look (AP_MSG);
# 4 published, uncommitted changes did not re-apply (AP_FILES, they stay in the stash list).
# Signals (round 5, A): the whole publish step (ap_publish: stash store, compare-and-swap, reset, switch, stash apply, drops)
# runs in ONE background child in its OWN process group, through xrun with CANCEL=0, and the child ignores INT/TERM/HUP. A
# signal sent to this script's process group (a terminal Ctrl-C, `kill -TERM -<pgid>`, a hang-up) therefore never reaches it
# or any of its git calls or `$(…)` subshells (a `$(…)` subshell resets a caught signal to its default action, which is how
# a TERM used to kill the capture around a git call that had in fact succeeded); the main shell records the signal
# (INTERRUPTED) and waits until the step is complete. Its results (AP_MSG, AP_FILES) come back through a file. A kill -9 of
# the script, or a signal sent to the child's own process group, is not covered (see the header: "Exit codes").
# Order (F1): every check, then the stash entry, then the compare-and-swap of the branch, and only THEN the index and work
# tree are touched. A refused move therefore leaves index and work tree exactly as they are (the user's, plus whatever the
# other writer did); every later failure moves the branch back with a second compare-and-swap and restores the changes.
AP_MSG=""; AP_FILES=""
apply_result() {
  local f rc last=""
  rt_file || { AP_MSG="update.sh: cannot create a temporary file; nothing changed"; AP_FILES=""; return 2; }
  f="$RT_FILE"
  xrun 0 ap_publish_child "$f" "$@"; rc=$XRC
  AP_MSG=""; AP_FILES=""
  # the step was not started: an interrupt arrived after the caller's last check (xrun's XGUARD check); nothing was written
  if [ "$rc" -eq 125 ] && [ "$INTERRUPTED" = 1 ] && [ "${XGUARD:-0}" = 1 ]; then rm -f -- "${f:?}" "${f:?}.tmp"; return 125; fi
  # The result file is written under another name and renamed when complete (round 6, F10), and its last line is the end
  # marker: a missing, truncated or marker-less file is "the step ended without reporting", never a success.
  [ -s "$f" ] && cap last tail -n 1 -- "$f"
  if [ "$last" = "AP_END=1" ]; then
    . "$f"     # three plain assignments written with printf %q by ap_publish_child (globals: no `local` here)
  else
    AP_MSG="the publish step ended without reporting (exit $rc); nothing was discarded: inspect the repository"; AP_FILES=""; rc=3
  fi
  rm -f -- "${f:?}" "${f:?}.tmp"
  [ "$VERBOSE" = 1 ] && [ -n "$XOUT" ] && printf '%s\n' "$XOUT"
  return "$rc"
}
# ap_publish_child FILE ARGS… → runs in the background child (own process group): signals ignored, then ap_publish; writes
# AP_MSG / AP_FILES to FILE and exits with ap_publish's status
ap_publish_child() {
  local f="$1" rc; shift
  trap '' INT TERM HUP
  ap_publish "$@"; rc=$?
  printf 'AP_MSG=%q\nAP_FILES=%q\nAP_END=1\n' "$AP_MSG" "$AP_FILES" >"$f.tmp" && mv -f -- "$f.tmp" "$f" || return 3
  return "$rc"
}
# ap_same_changes DIR STASH → 0 when the index and the tracked files still hold exactly the changes recorded in STASH. Compared
# with the stash's own trees (index = STASH^2, work tree = STASH), so the answer does not depend on where HEAD points.
ap_same_changes() { g "$1" diff --cached --quiet --ignore-submodules=all "$2^2" -- 2>/dev/null && g "$1" diff --quiet --ignore-submodules=all "$2" -- 2>/dev/null; }
# ap_clean DIR COMMIT → 0 when index and tracked files equal COMMIT (no uncommitted tracked change), wherever HEAD points
ap_clean() { g "$1" diff --cached --quiet --ignore-submodules=all "$2" -- 2>/dev/null && g "$1" diff --quiet --ignore-submodules=all "$2" -- 2>/dev/null; }
# ap_move DIR BRANCH NEW OLD MSG → compare-and-swap of HEAD (the branch it names, or a detached HEAD); output in AP_OUT
AP_OUT=""
ap_move() {
  if [ -n "$2" ]; then AP_OUT=$(g "$1" update-ref -m "$5" HEAD "$3" "$4" 2>&1)
  else AP_OUT=$(g "$1" update-ref --no-deref -m "$5" HEAD "$3" "$4" 2>&1); fi
}
# ap_drop DIR STASH → removes the stash entry this run stored (only when it is still stash@{0}); 1 when it could not.
# Limit (G2, not closed): the check and the drop are two git calls, not one atomic compare-and-delete (git has none for a
# single reflog entry: `update-ref -d refs/stash <old>` would delete the whole stash list). A `git stash` run by another
# process in the few milliseconds between them would push its entry on top and `stash drop` would then remove THAT entry
# (that entry then is an unreachable commit that `git fsck --unreachable` still finds until `git gc` prunes it). The same holds for the final drop in ap_publish.
ap_drop() {
  [ -n "$2" ] || return 0
  if [ "$(g "$1" rev-parse -q --verify refs/stash 2>/dev/null)" = "$2" ] && g "$1" stash drop -q >/dev/null 2>&1; then return 0; fi
  AP_MSG="$AP_MSG; a copy of your uncommitted changes stays in 'git stash list' ($(san "${2:0:7}"))"; return 1
}
# ap_back DIR BRANCH PRE RES → moves the branch back from RES to PRE (compare-and-swap); 1 (AP_MSG says where HEAD is) when refused
ap_back() {
  ap_move "$1" "$2" "$3" "$4" "update.sh: back to ${3:0:7}" && return 0
  AP_MSG="$AP_MSG; and HEAD could not be moved back to ${3:0:7} (it is now $(g "$1" rev-parse -q --short HEAD 2>/dev/null)): $(san "$(err_line "$AP_OUT")")"; return 1
}
# ap_restore DIR STASH → after the branch is back at PRE: the user's changes in index + work tree again, the entry dropped
ap_restore() {
  local d="$1" st="$2"
  [ -n "$st" ] || return 0
  if ! ap_same_changes "$d" "$st"; then
    if ap_clean "$d" HEAD; then
      g "$d" stash apply --index "$st" >/dev/null 2>&1 || g "$d" stash apply "$st" >/dev/null 2>&1
    fi
    ap_same_changes "$d" "$st" || { AP_MSG="$AP_MSG; your uncommitted changes are SAFE in 'git stash list' ($(san "${st:0:7}")) but could not be put back as they were"; return 1; }
  fi
  ap_drop "$d" "$st"
}
# ap_publish DIR PRE RESULT BRANCH STASH ON → the publish step itself; only ever run through apply_result (never signalled).
ap_publish() {
  local d="$1" pre="$2" res="$3" brn="$4" st="$5" on="$6" out rc cur fl qd
  AP_MSG=""; AP_FILES=""; qd=$(printf '%q' "$d")
  # the state verified is still the state on disk
  cur=$(g "$d" rev-parse -q --verify HEAD 2>/dev/null)
  [ "$cur" = "$pre" ] || { AP_MSG="HEAD moved during the update (now ${cur:0:7}); your branch, index and work tree were not touched"; return 2; }
  # an edit to an assume-unchanged file made since the first check: no stash entry could hold it, the reset below would destroy it (R2-1)
  hidden_edits "$d"; rc=$?
  if [ "$rc" -ne 0 ]; then
    if [ "$rc" -eq 1 ]; then AP_MSG="an edit to a file marked assume-unchanged appeared during the update (${HIDDEN_LIST//$'\n'/, }); your branch, index and work tree were not touched"
    else AP_MSG="cannot compare the files marked assume-unchanged with the index; your branch, index and work tree were not touched"; fi
    return 2
  fi
  if [ -n "$st" ]; then
    ap_same_changes "$d" "$st" || { AP_MSG="your uncommitted changes changed during the update"; return 2; }
    out=$(g "$d" stash store -q -m "update.sh: autostash before updating to $on" "$st" 2>&1) || { AP_MSG="could not save your uncommitted changes: $(san "$(err_line "$out")")"; return 2; }
  elif ! ap_clean "$d" "$pre"; then
    AP_MSG="uncommitted changes appeared during the update"; return 2
  fi
  # compare-and-swap of the branch (or detached HEAD) BEFORE the index or the work tree is touched
  if ! ap_move "$d" "$brn" "$res" "$pre" "update.sh: onto $on"; then
    cur=$(g "$d" rev-parse -q --verify HEAD 2>/dev/null)
    if [ "$cur" != "$pre" ]; then AP_MSG="HEAD moved during the update (now ${cur:0:7}), so the branch was not moved; your index and work tree were not touched"
    else AP_MSG="could not move HEAD: $(san "$(err_line "$AP_OUT")"); your index and work tree were not touched"; fi
    ap_drop "$d" "$st" || return 3
    return 2
  fi
  # B: between the move and the switch HEAD names the result while index and work tree still hold the pre-update files. A
  # commit made by another git command in that window records the PRE-UPDATE files on top of the result (it would undo the
  # update). It is detected here, before anything else is written, and the work tree is then left as it is.
  cur=$(g "$d" rev-parse -q --verify HEAD 2>/dev/null)
  if [ "$cur" != "$res" ]; then
    AP_MSG="another git command moved the branch right after the update moved it to ${res:0:7} (it is now ${cur:0:7}); a commit made there records the pre-update files, which would undo the update. Index and work tree were not touched (they hold the pre-update files of ${pre:0:7} and your uncommitted changes). Check it with: git -C $qd log --stat -2 (before the update: ${pre:0:7}, the update: ${res:0:7})"
    ap_drop "$d" "$st"; return 3
  fi
  # anything written between the last check and the move is never overwritten: re-check, the branch goes back if it changed
  if { [ -n "$st" ] && ! ap_same_changes "$d" "$st"; } || { [ -z "$st" ] && ! ap_clean "$d" "$pre"; }; then
    AP_MSG="your files changed during the update"
    ap_back "$d" "$brn" "$pre" "$res" || { ap_drop "$d" "$st"; return 3; }
    ap_drop "$d" "$st" || return 3
    return 2
  fi
  if [ -n "$st" ]; then
    out=$(g "$d" -c submodule.recurse=false read-tree --reset -u "$pre" 2>&1)    # index + tracked files back to PRE (the changes are in the stash entry)
    if [ $? -ne 0 ]; then
      AP_MSG="could not clear the work tree: $(san "$(err_line "$out")")"
      ap_back "$d" "$brn" "$pre" "$res" || { AP_MSG="$AP_MSG; your uncommitted changes are SAFE in 'git stash list'"; return 3; }
      ap_restore "$d" "$st" || return 3
      return 2
    fi
  fi
  out=$(g "$d" -c submodule.recurse=false read-tree -m -u "$pre" "$res" 2>&1)
  if [ $? -ne 0 ]; then
    AP_MSG="the work tree could not be switched: $(san "$(err_line "$out")")"
    ap_back "$d" "$brn" "$pre" "$res" || { [ -n "$st" ] && AP_MSG="$AP_MSG; your uncommitted changes are SAFE in 'git stash list'"; return 3; }
    ap_restore "$d" "$st" || return 3
    # D: a switch that fails half-way has already written some files; with no stash entry nothing above checks that
    if [ -z "$st" ] && ! ap_clean "$d" "$pre"; then
      fl=$(g "$d" -c core.quotepath=off diff --name-only "$pre" -- 2>/dev/null); fl="${fl//$'\n'/, }"
      AP_MSG="$AP_MSG; HEAD is back at ${pre:0:7}, but the switch had already written the update's version of: ${fl:-(files not listed)} (you had no uncommitted changes there: put them back with git -C $qd checkout ${pre:0:7} -- <those files>; a file the update adds may be left as an untracked file)"
      return 3
    fi
    return 2
  fi
  # B: HEAD must still be the result once the work tree holds it
  cur=$(g "$d" rev-parse -q --verify HEAD 2>/dev/null)
  if [ "$cur" != "$res" ]; then
    AP_MSG="the work tree now holds the update ${res:0:7}, but another git command moved the branch while it was written (it is now ${cur:0:7})$([ -n "$st" ] && printf '%s' "; your uncommitted changes are SAFE in 'git stash list' ($(san "${st:0:7}")), not re-applied"). Check it with: git -C $qd log --stat -2"
    return 3
  fi
  g "$d" update-ref --no-deref ORIG_HEAD "$pre" >/dev/null 2>&1
  if [ -n "$st" ]; then
    out=$(g "$d" stash apply --index "$st" 2>&1) || out=$(g "$d" stash apply "$st" 2>&1); rc=$?
    AP_FILES=$(unmerged_files "$d")
    if [ "$rc" -ne 0 ] || [ -n "$AP_FILES" ]; then [ -n "$AP_FILES" ] || AP_FILES=$(san "$(err_line "$out")"); return 4; fi
    ap_drop "$d" "$st"    # only the entry this run stored; if another one is on top now, ours stays and AP_MSG says so
  fi
  g "$d" update-index -q --refresh >/dev/null 2>&1
  # B: and still the result after the uncommitted changes were re-applied
  cur=$(g "$d" rev-parse -q --verify HEAD 2>/dev/null)
  if [ "$cur" != "$res" ]; then
    AP_MSG="the update ${res:0:7} was written$([ -n "$st" ] && printf '%s' ' and your uncommitted changes re-applied'), but another git command moved the branch meanwhile (it is now ${cur:0:7}). Check it with: git -C $qd log --stat -2"
    return 3
  fi
  return 0
}

process_third() { # rel d pre pinned dirty shallow
  local rel="$1" d="$2" pre="$3" pinned="$4" dirty="$5" shallow="$6"
  if [ -z "$pinned" ]; then rec "$rel" SKIPPED "third-party: no pinned ref recorded by the parent"; return; fi
  if [ "$pre" = "$pinned" ]; then rec "$rel" UP-TO-DATE "third-party, at pinned ${pinned:0:7}${shallow}"; return; fi
  local hc; has_commit "$d" "$pinned"; hc=$?
  [ "$hc" -le 1 ] || { rec "$rel" FAILED "third-party: cannot tell whether the pinned ${pinned:0:7} is present (git failed), state unchanged"; return; }
  if [ "$hc" -eq 1 ]; then
    if [ "$NOFETCH" = 1 ] || [ "$DRY" = 1 ]; then rec "$rel" SKIPPED "third-party: pinned ${pinned:0:7} not present locally (no fetch)"; return; fi
    local r out rc ok=0 fails=""
    local rl rlrc; rl=$(order_remotes "$d" ""); rlrc=$?
    [ "$rlrc" = 0 ] || { rec "$rel" FAILED "third-party: the list of remotes could not be read; nothing changed"; return; }
    for r in $rl; do
      gnx 1 "$d" fetch --no-recurse-submodules "$r"; out=$XOUT; rc=$XRC
      [ "$INTERRUPTED" = 1 ] && { rec "$rel" INTERRUPTED "stopped while fetching; nothing changed"; return; }
      local why
      if [ "$rc" -ne 0 ]; then why=$(san "$(err_line "$out")")
      else
        has_commit "$d" "$pinned"; hc=$?
        [ "$hc" -eq 0 ] && { ok=1; break; }
        if [ "$hc" -eq 1 ]; then why="commit not found"; else why="cannot read the repository (git failed)"; fi
      fi
      fails="${fails:+$fails; }$r: $why"
    done
    if [ "$ok" = 0 ]; then rec "$rel" FAILED "could not fetch pinned ${pinned:0:7}, local state unchanged: ${fails:-no remote}"; return; fi
  fi
  if [ -n "$dirty" ]; then rec "$rel" SKIPPED "third-party: local changes present; not moved to pinned ${pinned:0:7}"; return; fi
  local a1 a2
  is_anc "$d" "$pinned" "$pre"; a1=$?
  [ "$a1" -le 1 ] || { rec "$rel" FAILED "third-party: cannot compare the checkout with the pinned ${pinned:0:7}, state unchanged"; return; }
  if [ "$a1" -eq 0 ]; then
    rec "$rel" SKIPPED "third-party: checkout is ahead of the pinned ${pinned:0:7} (left as is)"; return
  fi
  is_anc "$d" "$pre" "$pinned"; a2=$?
  [ "$a2" -le 1 ] || { rec "$rel" FAILED "third-party: cannot compare the checkout with the pinned ${pinned:0:7}, state unchanged"; return; }
  if [ "$a2" -eq 1 ]; then
    rec "$rel" SKIPPED "third-party: checkout diverged from pinned ${pinned:0:7} (left as is)"; return
  fi
  # an edit to an assume-unchanged file would be overwritten by the checkout without a trace (R2-1)
  local herc; hidden_edits "$d"; herc=$?
  if [ "$herc" -eq 2 ]; then rec "$rel" FAILED "third-party: cannot compare the files marked assume-unchanged with the index, so an edit hidden from git could not be ruled out; state unchanged"; return; fi
  if [ "$herc" -eq 1 ]; then rec "$rel" SKIPPED "third-party: $(hidden_refusal "$HIDDEN_LIST")"; return; fi
  if [ "$DRY" = 1 ]; then rec "$rel" WOULD-UPDATE "third-party: move ${pre:0:7} to pinned ${pinned:0:7}"; return; fi
  local tbr="" trc
  gv tbr "$d" symbolic-ref -q --short HEAD; trc=$?    # 1 = detached; another status is an error
  [ "$trc" -le 1 ] || { rec "$rel" FAILED "cannot read HEAD, state unchanged"; return; }
  snapshot_line "$rel" "$d" "$pre" "$tbr" 0 || { rec "$rel" FAILED "cannot prepare the safety snapshot (a field is empty or not valid); nothing changed"; return; }
  # @final-check third
  [ "$INTERRUPTED" = 1 ] && { rec "$rel" INTERRUPTED "stopped before the move; nothing changed"; return; }
  # @write third
  snapshot_append || { rec "$rel" FAILED "cannot write the safety snapshot; nothing changed"; return; }
  local out rc
  # not inside $(…): through xrun (own process group, CANCEL=0), so an interrupt can neither cut the checkout nor make a
  # finished one look failed (a $(…) subshell around it would die of the signal and report a wrong status)
  XGUARD=1 xg 0 "$d" checkout --detach "$pinned"; out=$XOUT; rc=$XRC
  if [ "$rc" -eq 125 ] && [ "$INTERRUPTED" = 1 ]; then rec "$rel" INTERRUPTED "stopped before the move; nothing changed"; return; fi
  if [ "$rc" -eq 0 ]; then rec "$rel" UPDATED "third-party: pinned ${pre:0:7}..${pinned:0:7}"
  else rec "$rel" FAILED "could not check out pinned ${pinned:0:7}, state unchanged: $(san "$(err_line "$out")")"; fi
}

# ── recursion ─────────────────────────────────────────────────────────────
# manifest_flags DIR SUBPATH → "<recursive_init> <third_party>" ("-" = not stated) from DIR/helix-deps.yaml for the dep
# whose `path` is SUBPATH (a dep without `path` is matched by `name`). Plain-text read of the §11.4.31 strings-only schema.
manifest_flags() {
  local f="$1/helix-deps.yaml" st
  # a manifest that exists but is not a readable regular file (dangling link, directory) is an error (status 1, the caller reports
  # FAILED), never "no manifest": that would read a third-party submodule as own (R2-2 class)
  if [ ! -f "$f" ]; then path_state "$f"; st=$?; [ "$st" -eq 1 ] && { printf '%s' '- -'; return 0; }; return 1; fi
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

# parent_remote_url DIR → url of the remote git resolves relative submodule urls against (branch remote, else origin)
parent_remote_url() {
  local d="$1" br r=""; br=$(g "$d" symbolic-ref -q --short HEAD 2>/dev/null)
  [ -n "$br" ] && r=$(g "$d" config --get "branch.$br.remote" 2>/dev/null)
  { [ -z "$r" ] || [ "$r" = . ]; } && r=origin
  g "$d" config --get "remote.$r.url" 2>/dev/null
}
# module_gitdir_check DIR NAME SUBABS PIN → before `submodule update --init` reuses a saved git directory (DIR's
# modules/NAME, left by a path move upstream or a `deinit -f`): MGD_RISK says why initialising over it would hide work
# (commits its HEAD carries that are on no remote ref and on no local branch, which the checkout of the recorded commit
# would leave reachable only from the reflog; or uncommitted changes in the old checkout); MGD_OLD names an old checkout
# of the same git directory at another path (left on disk as it is). Both empty: nothing to protect.
# The saved git directory is read with --git-dir/--work-tree (mg): its core.worktree may name a checkout that no longer
# exists, and git run INSIDE it then fails ("cannot chdir"). Fail closed (§11.4.201(4)): when the HEAD, the unpushed state
# or the old checkout's status cannot be read while the saved git directory exists, that is itself a reason not to init.
MGD_RISK=""; MGD_OLD=""; MGD_DIR=""
# path_maybe_present PATH → 0 when PATH exists, or when it cannot be told because a parent cannot be searched or stat fails for any
# reason but "no such file" (round 7: such a path used to read as absent); 1 only when it is provably absent
path_maybe_present() {
  local p="$1" out
  [ -e "$p" ] || [ -L "$p" ] && return 0
  out=$(LC_ALL=C stat -- "$p" 2>&1) && return 0
  case "$out" in *"No such file or directory"*|*"Not a directory"*) return 1 ;; esac
  return 0
}
mg() { local m="$1"; shift; g / --git-dir="$m" --work-tree=/ "$@"; }
mgv() { local v="$1" m="$2"; shift 2; gv "$v" / --git-dir="$m" --work-tree=/ "$@"; }
# gitpath_v VAR DIR NAME → VAR = the absolute path git uses for NAME inside DIR's git directory; 1 (VAR empty) when git could not say
gitpath_v() {
  local __fp=""
  gv __fp "$2" rev-parse --git-path "$3" && [ -n "$__fp" ] || { printf -v "$1" '%s' ""; return 1; }
  case "$__fp" in /*) ;; *) __fp="$2/$__fp" ;; esac
  printf -v "$1" '%s' "$__fp"
}
# Round 6 (F2, F4): every capture here goes through gv/cap (no $(…) a signal could cut: an empty answer used to read as "no
# saved git directory, nothing to protect") and every answer that cannot be had is a reason NOT to initialise.
module_gitdir_check() {
  local d="$1" name="$2" sabs="$3" pin="$4" mgd="" wt="" old="" oldp="" sreal="" hd="" unp="" st="" rc
  MGD_RISK=""; MGD_OLD=""; MGD_DIR=""
  if ! gitpath_v mgd "$d" "modules/$name"; then
    MGD_RISK="where git keeps the saved git directory of $name could not be determined, so whether it holds unpushed work is unknown"; return 0
  fi
  [ -d "$mgd" ] || return 0
  MGD_DIR="$mgd"
  mgv wt "$mgd" config --get core.worktree; rc=$?    # 1 = no such key
  if [ "$rc" -gt 1 ]; then MGD_RISK="its saved git directory $(san "$mgd") could not be read (config), so whether it holds unpushed work is unknown"; return 0; fi
  if [ -n "$wt" ]; then
    case "$wt" in /*) old="$wt" ;; *) old="$mgd/$wt" ;; esac
    cap oldp phys_dir "$old"
    if [ -n "$oldp" ]; then old="$oldp"
    elif path_maybe_present "$old"; then    # there, or not provably absent (a parent that cannot be searched): never read as "no old checkout"
      MGD_RISK="its old checkout $old exists or cannot be checked (it or a parent directory cannot be entered), so whether it holds uncommitted changes is unknown"; old=""
    else old=""; fi
    cap sreal phys_dir "$sabs"
    if [ -n "$old" ] && [ "$old" != "$sreal" ] && [ -e "$old/.git" ]; then MGD_OLD="$old"; fi
  fi
  if mgv hd "$mgd" rev-parse -q --verify 'HEAD^{commit}' && [ -n "$hd" ]; then
    local -a excl=(--not --remotes --branches); mg "$mgd" cat-file -e "$pin^{commit}" 2>/dev/null && excl+=("$pin")
    mgv unp "$mgd" rev-list -n1 "$hd" "${excl[@]}" || unp="?"
    [ -n "$unp" ] && MGD_RISK="${MGD_RISK:+$MGD_RISK; }its saved git directory holds commits on no remote and on no branch (HEAD ${hd:0:7}$([ "$unp" = "?" ] && printf '%s' ', history not fully readable'))"
  else
    MGD_RISK="${MGD_RISK:+$MGD_RISK; }its saved git directory $(san "$mgd") exists but its HEAD could not be read, so whether it holds unpushed work is unknown"
  fi
  if [ -n "$MGD_OLD" ]; then
    if ! gv st "$MGD_OLD" status --porcelain --ignore-submodules=all --untracked-files=no; then
      MGD_RISK="${MGD_RISK:+$MGD_RISK; }the status of the old checkout $MGD_OLD could not be read"
    elif [ -n "$st" ]; then
      MGD_RISK="${MGD_RISK:+$MGD_RISK; }the old checkout $MGD_OLD has uncommitted changes"
    fi
  fi
  return 0
}
# gitmodules_state DIR → 0 DIR/.gitmodules is a readable regular file, 1 it is provably absent, 2 it exists but cannot be read (or
# its presence cannot be told). Round 3 (R2-2): `[ -f ]` alone reads a file that cannot be examined as "no submodules".
gitmodules_state() {
  local f="$1/.gitmodules" st
  if [ -f "$f" ]; then [ -r "$f" ] && return 0; return 2; fi
  path_state "$f"; st=$?
  [ "$st" -eq 1 ] && return 1
  return 2
}
# gitcfg_v VAR DIR args… → VAR = stdout of `git config …` in DIR; 0 ok, 1 no such key, 2 git failed. Round 3 (R2-2): `git config -f
# .gitmodules` answers exit 1 (its "no such key" code, not 128) when the file cannot be READ, with a warning on stderr: an exit 1
# WITH any error text is a failure, never "no key".
gitcfg_v() {
  local __v="$1" __d="$2" __o __e __rc; shift 2
  rt_file || { printf -v "$__v" '%s' ""; return 2; }; __o="$RT_FILE"
  rt_file || { rm -f -- "${__o:?}"; printf -v "$__v" '%s' ""; return 2; }; __e="$RT_FILE"
  g "$__d" config "$@" >"$__o" 2>"$__e"; __rc=$?
  rt_read "$__v" "$__o"
  local __err=""; rt_read __err "$__e"; rm -f -- "${__o:?}" "${__e:?}"
  [ "$__rc" -eq 0 ] && return 0
  if [ "$__rc" -eq 1 ] && [ -z "$__err" ]; then return 1; fi
  printf -v "$__v" '%s' ""; return 2
}
VISITED=" "
walk_repo() { # rel abs kind pinned depth norec
  local rel="$1" d="$2" kind="$3" pinned="$4" depth="$5" norec="${6:-0}"
  [ "$INTERRUPTED" = 1 ] && return
  local real=""; cap real phys_dir "$d" || { rec "$rel" FAILED "cannot enter the directory, so it was not updated"; return; }
  case "$VISITED" in *" $real "*) return ;; esac
  VISITED="$VISITED$real "
  if matches_only "$rel"; then process_repo "$rel" "$d" "$kind" "$pinned"; fi
  [ "$INTERRUPTED" = 1 ] && return
  [ "$depth" -ge "$MAXDEPTH" ] && { [ -f "$d/.gitmodules" ] && say "  (max depth $MAXDEPTH reached below $rel)"; return; }
  local gst; gitmodules_state "$d"; gst=$?    # 1 = no .gitmodules (nothing to follow); an unreadable one is FAILED, never "no submodules"
  [ "$gst" -eq 1 ] && return
  if [ "$gst" -ne 0 ]; then rec "$rel" FAILED "cannot read .gitmodules (it exists but is not a readable file), so its submodules were not followed"; return; fi
  local line key sp name subs=() gml="" gmc
  gitcfg_v gml "$d" -f .gitmodules --get-regexp '^submodule\..*\.path$'; gmc=$?    # 1 = no such key (nothing to follow)
  if [ "$gmc" -gt 1 ]; then rec "$rel" FAILED "cannot read .gitmodules, so its submodules were not followed"; return; fi
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    key="${line%% *}"; sp="${line#* }"
    name="${key#submodule.}"; name="${name%.path}"
    subs+=("$name"$'\t'"$sp")
  done <<<"$gml"
  local ent
  for ent in ${subs[@]+"${subs[@]}"}; do
    [ "$INTERRUPTED" = 1 ] && return
    name="${ent%%$'\t'*}"; sp="${ent#*$'\t'}"
    local srel; if [ "$rel" = "." ]; then srel="$sp"; else srel="$rel/$sp"; fi
    if ! matches_only "$srel" && ! is_ancestor_of_only "$srel"; then continue; fi
    local sabs="$d/$sp" spin skind mf mrec mthird
    local lst="" lmode="" ltype=""; spin=""
    if ! gv lst "$d" --literal-pathspecs ls-tree HEAD -- "$sp"; then rec "$srel" FAILED "cannot read the recorded commit of the submodule, so it was not followed"; continue; fi
    read -r lmode ltype spin _ <<<"$lst"
    [ "$lmode" = 160000 ] || spin=""
    if [ -z "$spin" ]; then continue; fi    # declared in .gitmodules but not recorded by HEAD: nothing to follow
    # helix-deps.yaml of the parent (canon §11.4.28(C), §11.4.31): `third_party: true` = not ours to initialise,
    # `recursive_init: false` = initialise this repository but not the submodules nested below it.
    cap mf manifest_flags "$d" "$sp" || { rec "$srel" FAILED "cannot read helix-deps.yaml of $rel, so the class of the submodule is unknown; it was not followed"; continue; }
    mrec="${mf%% *}"; mthird="${mf##* }"
    local pst; path_state "$sabs/.git"; pst=$?    # 0 checked out, 1 provably not, 2 cannot be told (EACCES is not absence, R2-2)
    if [ "$pst" -eq 2 ]; then
      rec "$srel" FAILED "cannot tell whether the submodule is checked out ($sabs or a parent directory cannot be searched), so it and everything below it were not updated"
      continue
    fi
    if [ "$pst" -eq 1 ]; then
      if [ "$INIT" = 0 ]; then
        matches_only "$srel" && rec "$srel" SKIPPED "submodule not checked out"
        continue
      fi
      # G1: a dry run applies the same policy and the same saved-git-directory check, and says what the real run would do
      local dpre=""; [ "$DRY" = 1 ] && dpre="submodule not checked out (dry-run: would not initialise it): "
      if [ "$INITTP" = 0 ] && [ "$mthird" = true ]; then
        matches_only "$srel" && rec "$srel" SKIPPED "${dpre}third-party per helix-deps.yaml: not initialised (--init-third-party initialises it)"
        continue
      fi
      if [ "$INITTP" = 0 ] && [ "$kind" = third ]; then
        matches_only "$srel" && rec "$srel" SKIPPED "${dpre}not initialised: nested inside third-party $rel (--init-third-party initialises it)"
        continue
      fi
      if [ "$INITTP" = 0 ] && [ "$norec" = 1 ]; then
        matches_only "$srel" && rec "$srel" SKIPPED "${dpre}not initialised: $rel is recursive_init: false in helix-deps.yaml (--init-third-party overrides)"
        continue
      fi
      module_gitdir_check "$d" "$name" "$sabs" "$spin"
      if [ -n "$MGD_RISK" ]; then
        matches_only "$srel" && rec "$srel" SKIPPED "${dpre}not initialised: $MGD_RISK; initialising would hide that work. Keep it first (${MGD_DIR:+e.g. git --git-dir=$(printf '%q' "$MGD_DIR") branch keep-work HEAD, or push it}${MGD_DIR:-its saved git directory could not be located: find it with git -C $(printf '%q' "$d") rev-parse --git-path modules, then branch or push its commits}), then re-run${MGD_OLD:+; the old checkout $MGD_OLD was left as it is}"
        continue
      fi
      if [ "$DRY" = 1 ]; then
        matches_only "$srel" && rec "$srel" SKIPPED "submodule not checked out (dry-run: would initialise at recorded commit${MGD_DIR:+, reusing its saved git directory, which holds nothing unpushed}${MGD_OLD:+; the old checkout $MGD_OLD would no longer be used})"
        continue
      fi
      local iout irc
      # @final-check init
      [ "$INTERRUPTED" = 1 ] && { matches_only "$srel" && rec "$srel" INTERRUPTED "stopped before the initialisation; nothing changed"; return; }
      # @write init
      XGUARD=1 gnx 0 "$d" submodule update --init -- "$sp"; iout=$XOUT; irc=$XRC    # not stopped half-way: a partial clone helps nobody
      if [ "$irc" -eq 125 ] && [ "$INTERRUPTED" = 1 ]; then matches_only "$srel" && rec "$srel" INTERRUPTED "stopped before the initialisation; nothing changed"; return; fi
      if [ "$irc" -ne 0 ] || [ ! -e "$sabs/.git" ]; then
        matches_only "$srel" && rec "$srel" FAILED "could not initialise submodule, nothing changed: $(san "$(err_line "$iout")")"
        continue
      fi
      say "  initialised $srel at its recorded commit"
      [ -n "$MGD_OLD" ] && say "  note: the old checkout $MGD_OLD of $srel is no longer used by git (its files are left as they are); remove it after checking"
    fi
    if [ "$kind" = third ]; then skind=third
    else
      # own-org = the DECLARED url (.gitmodules) names an own org/repo and the manifest does not say third_party: true.
      # The remotes of the checkout are not consulted: a fork remote added to a third-party checkout does not change its class.
      skind=third
      local u="" pru="" urc; gitcfg_v u "$d" -f .gitmodules --get "submodule.$name.url"; urc=$?    # 1 = no url key
      if [ "$urc" -gt 1 ]; then rec "$srel" FAILED "cannot read the declared url of the submodule, so it was not followed"; continue; fi
      case "$u" in ./*|../*) cap pru parent_remote_url "$d"; cap u resolve_url "$pru" "$u" ;; esac
      if [ "$mthird" != true ] && is_own_url "$u"; then skind=own; fi
    fi
    local cnorec=0; [ "$mrec" = false ] && cnorec=1
    walk_repo "$srel" "$sabs" "$skind" "$spin" $((depth+1)) "$cnorec"
  done
}

# parent pointers that differ from what the parent records (after the run), with advice that never invites recording
# an older pin or a commit that exists only on this machine
# Every git read here is checked (round 7): a pointer that cannot be read is reported as FAILED, never silently left out.
pointer_report() { # rel abs
  local rel="$1" d="$2" l dil="" dic gml="" gmc anc
  local gst; gitmodules_state "$d"; gst=$?
  [ "$gst" -eq 1 ] && return 0
  if [ "$gst" -ne 0 ]; then rec "$rel (pointer report)" FAILED "cannot read .gitmodules (it exists but is not a readable file), so the submodule pointers below were not checked"; return 0; fi
  gv dil "$d" diff-index HEAD; dic=$?
  if [ "$dic" -ne 0 ]; then rec "$rel (pointer report)" FAILED "cannot compare the submodule pointers with HEAD, so none were checked"; dil=""; fi
  while IFS= read -r l; do
    case "$l" in :160000\ 160000*) ;; *) continue ;; esac
    local meta="${l%%$'\t'*}" p="${l#*$'\t'}" oldf newf adv="" cd
    cd="$d/$p"; set -- $meta; oldf="$3"; newf="$4"
    case "$newf" in 0000000*) if gv newf "$cd" rev-parse -q --verify HEAD && [ -n "$newf" ]; then :; else newf=unknown; fi ;; esac
    if [ "$newf" != unknown ] && [ -e "$cd/.git" ]; then
      local cr="" crc unp=""
      gv cr "$cd" rev-parse -q --verify "$oldf^{commit}"; crc=$?    # 1 = the recorded commit is not present here
      if [ "$crc" -gt 1 ]; then adv="  <-- could not read the recorded pin (git failed): do not record this without checking"
      elif [ "$crc" -eq 0 ]; then
        is_anc "$cd" "$newf" "$oldf"; anc=$?
        if [ "$anc" -eq 0 ]; then adv="  <-- OLDER than the recorded pin: do not record this"
        elif [ "$anc" -eq 2 ]; then adv="  <-- could not compare with the recorded pin (git failed): do not record this without checking"
        else
          is_anc "$cd" "$oldf" "$newf"; anc=$?
          if [ "$anc" -eq 1 ]; then adv="  <-- DIVERGED from the recorded pin: do not record this without checking"
          elif [ "$anc" -eq 2 ]; then adv="  <-- could not compare with the recorded pin (git failed): do not record this without checking"; fi
        fi
      fi
      if [ -z "$adv" ]; then
        if ! gv unp "$cd" rev-list -n1 "$newf" --not --remotes; then adv="  <-- could not tell whether it is on a remote (git failed): do not record this without checking"
        elif [ -n "$unp" ]; then adv="  <-- not on any remote yet: push it before anyone records it"; fi
      fi
    fi
    POINTERS+=("$([ "$rel" = . ] && echo "$p" || echo "$rel/$p"): recorded ${oldf:0:7}, checked out ${newf:0:7}  [in $rel]$adv")
  done <<<"$dil"
  local sp
  gitcfg_v gml "$d" -f .gitmodules --get-regexp '^submodule\..*\.path$'; gmc=$?
  if [ "$gmc" -gt 1 ]; then rec "$rel (pointer report)" FAILED "cannot read .gitmodules, so the submodules below were not checked"; gml=""; fi
  while IFS= read -r l; do
    [ -n "$l" ] || continue
    sp="${l#* }"
    local pst; path_state "$d/$sp/.git"; pst=$?
    if [ "$pst" -eq 0 ]; then pointer_report "$([ "$rel" = . ] && echo "$sp" || echo "$rel/$sp")" "$d/$sp"
    elif [ "$pst" -eq 2 ]; then rec "$([ "$rel" = . ] && echo "$sp" || echo "$rel/$sp") (pointer report)" FAILED "cannot tell whether the submodule is checked out ($d/$sp or a parent cannot be searched), so its pointers were not checked"; fi
  done <<<"$gml"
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
  # Step 8's notices are replayed HERE, unconditionally (never gated on --quiet):
  # a wiring failure or a RESTART-REQUIRED notice that only appeared mid-scroll was
  # the defect this block removes (§11.4.201 — a guard whose output nobody sees is
  # decoration). Extensions are how the constitution reaches the agent at all, so
  # their outcome belongs next to the run's verdict.
  if [ "${#EXT_SUMMARY[@]}" -gt 0 ]; then
    local _es
    {
      echo
      echo "${C_BOLD}Extensions (§11.4.228(D) / §11.4.304)${C_RESET}"
      for _es in "${EXT_SUMMARY[@]}"; do echo "  - $_es"; done
    } >&2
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
          echo "    nothing was changed: the rebase was tried in a temporary worktree (your HEAD is still ${pre:0:7}). To resolve by hand:"
          echo "      git -C $qd fetch && git -C $qd rebase --autostash --rebase-merges $on"
          echo "      # fix the files above, then: git add <files> && git rebase --continue"
          echo "      # to give up on that rebase: git rebase --abort" ;;
        dirty)
          echo "    files: $fl"
          echo "    your uncommitted changes conflict with the update; nothing was changed (your changes are where they were)."
          echo "    commit them (they are then rebased with the rest) and re-run, or set them aside:"
          echo "      git -C $qd stash   # re-run the update, then: git -C $qd stash pop   (and resolve the files above)" ;;
        blocked)
          echo "    files: $fl"
          echo "    these untracked files (or files where the update needs a directory) would be overwritten; nothing was changed."
          echo "    move them away (or delete them, or commit them), then re-run the update." ;;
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
          echo "    so nothing was changed (your HEAD is still ${pre:0:7}). To bring in upstream safely, merge:"
          echo "      git -C $qd merge --no-ff $on" ;;
        *)
          echo "    files: $fl"
          echo "    the update did not complete cleanly; nothing was discarded. Inspect: git -C $qd status; git -C $qd stash list"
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
  # M1: the temporary worktrees go under $TMPDIR. A relative TMPDIR would resolve inside the repository git runs in, and a
  # TMPDIR inside the repository would register a worktree there: made absolute here, refused when inside the root.
  if [ -n "${TMPDIR:-}" ]; then
    local tabs; tabs=$(cd -- "$TMPDIR" 2>/dev/null && pwd -P) || { warn "update.sh: TMPDIR is not a directory: $(san "$TMPDIR")"; return 2; }
    case "$tabs/" in "$ROOT_ABS"/*) warn "update.sh: TMPDIR ($(san "$tabs")) is inside the repository being updated; set TMPDIR to a directory outside it"; return 2 ;; esac
    export TMPDIR="$tabs"
  fi
  if [ -n "$ONLY" ]; then
    local o="${ONLY#./}"; o="${o%/}"
    case "$o" in /*|*..*) warn "update.sh: --only must be a relative path inside the root"; return 2 ;; esac
  fi
  say "${C_BOLD}Constitution update${C_RESET}: $(san "$ROOT_ABS")$([ "$DRY" = 1 ] && echo '  [dry-run]')$([ "$NOFETCH" = 1 ] && echo '  [no-fetch]')"
  say "  policy: own-org repositories are rebased onto upstream; third-party submodules stay at their pinned ref; nothing is pushed"
  if [ -z "$TIMEOUT_CMD" ]; then warn "update.sh: neither 'timeout' nor 'gtimeout' found: using the built-in watchdog (a hung fetch is killed after ${TIMEOUT}s; a helper process git started may outlive it)"; fi

  UMASK0=$(umask)
  rt_file || { warn "update.sh: cannot create a temporary directory under ${TMPDIR:-/tmp}"; return 1; }
  rm -f -- "${RT_FILE:?}"    # the private per-run directory now exists, before any signal is caught
  trap on_signal INT TERM HUP
  trap on_exit EXIT
  if [ "$DRY" = 0 ]; then
    snapshot_init || return 1
    acquire_lock "$ROOT_ABS"; local lrc=$?
    if [ "$lrc" -eq 4 ]; then warn "update.sh: another update run holds the lock for $(san "$ROOT_ABS"); nothing was done"; return 4; fi
    [ "$lrc" -eq 0 ] || { warn "update.sh: cannot take the lock"; return 1; }
    rt_reap_stale
  fi

  local cdir; cdir=$(find_constitution) || cdir=""
  local hbok=1
  if [ -n "$cdir" ]; then gv CONST_HEAD_BEFORE "$cdir" rev-parse -q --verify HEAD && [ -n "$CONST_HEAD_BEFORE" ] || { CONST_HEAD_BEFORE=""; hbok=0; }; fi
  walk_repo "." "$ROOT_ABS" own "" 0
  [ "$DRY" = 0 ] && pointer_report "." "$ROOT_ABS"

  tally    # the conflict state is known BEFORE the hook decision (it used to be computed after, so the guard never held)
  if [ "$HOOK" = 1 ] && [ "$DRY" = 0 ] && [ -n "$cdir" ]; then
    local after=""
    if [ "$hbok" = 0 ]; then
      say "  scripts/post_update_hook.sh NOT run: the constitution's HEAD could not be read before the update, so whether it moved is unknown"
    elif ! gv after "$cdir" rev-parse -q --verify HEAD || [ -z "$after" ]; then
      say "  scripts/post_update_hook.sh NOT run: the constitution's HEAD could not be read after the update, so whether it moved is unknown"
    elif [ -n "$CONST_HEAD_BEFORE" ] && [ "$after" != "$CONST_HEAD_BEFORE" ]; then
      if [ "$UPD_C_CF" -gt 0 ]; then
        say "  scripts/post_update_hook.sh NOT run: $UPD_C_CF conflict(s) reported; resolve them and run it again (the constitution moved ${CONST_HEAD_BEFORE:0:7}..${after:0:7})"
      else
        local hrc hhead; local -a hargs=()
        # CONST_DIR / PROJECT_ROOT come from the paths resolved here, never from the caller's environment (an exported
        # value would point the hook at another project). A hook that declares the `project-root` capability also gets
        # --project-root; a hook of a repository that IS the constitution gets no PROJECT_ROOT (it derives its owner itself).
        cap hhead head -n 80 -- "$cdir/scripts/post_update_hook.sh"
        if [ "$cdir" != "$ROOT_ABS" ] && hook_declares_project_root "$hhead"; then hargs=(--project-root "$ROOT_ABS"); fi
        # the last check before the hook starts (round 7, E): a signal that arrived while the update ran or while the lines
        # above were read means the hook is not started (the hook is a write: it may touch the project)
        if [ "$INTERRUPTED" = 1 ]; then
          say "  scripts/post_update_hook.sh NOT run: the run was interrupted"
        else
          say "  running scripts/post_update_hook.sh (the constitution moved ${CONST_HEAD_BEFORE:0:7}..${after:0:7})"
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
  fi

  # ─── consumer import form (context-efficiency WP12) ───────────────────────
  # Read-only: a consumer on the thin import without registered hooks loses rules once the constitution's carriers are flipped.
  # Runs after every update (also under --no-hook, and also when the constitution did not move: the answer depends on the consumer's
  # own files). Output names the fix command; an unsafe consumer is a warning, never a failed update. Nothing is written.
  if [ -n "$cdir" ] && [ "$cdir" != "$ROOT_ABS" ] && [ -f "$cdir/scripts/context/consumer_mode.sh" ] && [ "$DRY" = 0 ]; then
    local _cm_out _cm_rc=0
    # time-limited (HELIX_CTX_CHECK_TIMEOUT, default 60 s): a stalled read of a project file must not hold the update; cap ignores INT and
    # TERM, so timeout also gets a KILL after 5 s
    cap _cm_out bash -c 'if command -v timeout >/dev/null 2>&1; then timeout -k 5 "${HELIX_CTX_CHECK_TIMEOUT:-60}" bash "$1" check --root "$2" 2>&1; else bash "$1" check --root "$2" 2>&1; fi' _ "$cdir/scripts/context/consumer_mode.sh" "$ROOT_ABS" || _cm_rc=$?
    case "$_cm_rc" in
      0|3) say "  consumer import form: ${_cm_out%%$'\n'*}" ;;
      124|137) warn "update.sh: consumer import form: the check timed out and was skipped (HELIX_CTX_CHECK_TIMEOUT)" ;;
      *) warn "update.sh: consumer import form: ${_cm_out//$'\n'/ }" ;;
    esac
  fi

  # ─── cross-agent extension wiring (§11.4.228(D)) ──────────────────────────
  # post_update_hook.sh STEP 4g normally wires this, but that hook runs ONLY when
  # the constitution HEAD MOVED (the branch above) and never under --no-hook. So a
  # platform installed since the last pull — a new opencode, a new Pi — would never
  # be wired by an update that changed nothing upstream. That is exactly the
  # source-present / runtime-absent gap (§11.4.108) the installer exists to close,
  # so the wiring is re-asserted here unconditionally.
  #
  # Idempotent: an already-correct link is reported already-present and nothing is
  # written. Modes (env AGENT_EXTENSIONS): apply (default) | dry-run | off. Under
  # --dry-run the installer is asked to PLAN only, so this step writes nothing.
  # A failure is a WARNING (recorded and printed), never a failed update: an agent
  # platform that could not be wired must not block a repository update. Set
  # AGENT_EXTENSIONS_STRICT=1 to make it fatal instead.
  local _ae_rc=0
  if [ -n "$cdir" ]; then
    local _ae_mode
    _ae_mode=$(printf '%s' "${AGENT_EXTENSIONS:-apply}" | tr '[:upper:]' '[:lower:]')
    if [ "$_ae_mode" = off ]; then
      say "  AGENT_EXTENSIONS=off — cross-agent extension wiring skipped."
    elif [ ! -f "$cdir/scripts/agent_extensions/install_agent_extensions.sh" ]; then
      # TWO different meanings, decided by the ONE shared classifier (§11.4.227): a
      # checkout that never CARRIED the mechanism (vendored subset / fixture) cannot
      # wire anything for an EXTERNAL reason and must not be reported as a defect
      # (§11.4.201(1)); a checkout whose git HEAD tracks it while the disk copy is
      # gone is a broken checkout — a DEFECT.
      _ae_mech=UNKNOWN
      if [ -r "$cdir/scripts/lib/agent_wiring_verdict.sh" ]; then
        # shellcheck source=lib/agent_wiring_verdict.sh
        . "$cdir/scripts/lib/agent_wiring_verdict.sh"
        _ae_mech=$(CONST_DIR="$cdir" _agent_wiring_missing_mechanism "scripts/agent_extensions/install_agent_extensions.sh")
      fi
      case "$_ae_mech" in
        MISSING-DEFECT)
          warn "update.sh: agent-extension installer missing from a checkout that TRACKS it — broken checkout, extensions stay UNWIRED"
          EXT_SUMMARY+=("agent-extension installer missing from a checkout that TRACKS it — broken checkout; extensions stay UNWIRED.")
          _ae_rc=1 ;;
        *)
          say "  this constitution checkout does not carry the agent-extension wiring — nothing to wire here (§11.4.108)" ;;
      esac
    else
      local -a _ae_args=(--non-interactive --project-root "$ROOT_ABS")
      [ "$DRY" = 1 ] && _ae_mode=dry-run
      [ "$_ae_mode" = dry-run ] && _ae_args+=(--dry-run)
      say "  wiring constitution extensions into the detected agents (mode: $_ae_mode, scope: project)"
      local _ae_out=""
      # §11.4.304: AGENT_EXTENSIONS_STRICT must reach the DECLARED (required) Pi
      # package set too, or "strict wiring" would silently exempt the one set the
      # constitution marks required. Scoped to this call (env prefix), never exported
      # into the rest of the update.
      local -a _ae_env=()
      [ "${AGENT_EXTENSIONS_STRICT:-0}" = 1 ] && _ae_env+=(PI_REQUIRED_PACKAGES_STRICT=1)
      _ae_out=$(env ${_ae_env[@]+"${_ae_env[@]}"} bash "$cdir/scripts/agent_extensions/install_agent_extensions.sh" \
        "${_ae_args[@]}" 2>&1) || _ae_rc=$?
      # Per-platform lines are printed so the operator sees WHICH agent failed.
      while IFS= read -r _ae_l; do [ -n "$_ae_l" ] && say "    $_ae_l"; done <<<"$_ae_out"
      case "$_ae_rc" in
        0) say "    -> extensions wired/verified (§11.4.228(D))." ;;
        4) warn "update.sh: no agent platform detected — nothing wired (BLIND, not a pass)" ;;
        *) warn "update.sh: install_agent_extensions.sh exited $_ae_rc — see the lines above" ;;
      esac
      # §11.4.304: an UPDATE can DROP or supersede a Pi package, and a missing
      # package degrades silently (the working spinner returns and the session
      # looks STUCK). The installer re-asserts the declared set on every pass; the
      # re-assertion and any drift it found are reported here explicitly.
      if printf '%s\n' "$_ae_out" | grep -q 'PI-PKG.*RESULT.*[[:space:]]installed[[:space:]]'; then
        warn "update.sh: Pi extension DRIFT detected and REPAIRED after the update (§11.4.304) — see the PI-PKG lines above"
        EXT_SUMMARY+=("Pi extension drift REPAIRED (§11.4.304): a declared package was missing and 'pi install' added it.")
      fi
      if printf '%s\n' "$_ae_out" | grep -q 'PI-PKG.*VERDICT:SKIP'; then
        warn "update.sh: Pi extension set is NOT satisfied after the update — run: bash $cdir/scripts/agent_extensions/install_pi_required_packages.sh  (§11.4.304)"
        EXT_SUMMARY+=("Pi extension set NOT satisfied (§11.4.304) — repair: bash $cdir/scripts/agent_extensions/install_pi_required_packages.sh")
      fi
      # A FAILED / BLIND declared-set verdict is a failure of THIS step even when the
      # installer exits 0 (it records the delegate outcome as a RESULT line). BLIND is
      # an unreadable instrument, never a clean pass (§11.4.201). As with every other
      # wiring failure the EXIT CODE follows the documented contract below; the SUMMARY
      # line makes it impossible to miss.
      if printf '%s\n' "$_ae_out" | grep -q 'PI-PKG.*VERDICT:\(FAIL\|BLIND\)'; then
        _ae_pi_v=$(printf '%s\n' "$_ae_out" | sed -n 's/^PI-PKG[[:space:]]*VERDICT:\(FAIL\|BLIND\).*/\1/p' | head -n1)
        [ "$_ae_rc" -eq 0 ] && _ae_rc=1
        warn "update.sh: declared REQUIRED Pi extension set: VERDICT:${_ae_pi_v:-FAIL} — a required extension did not install (§11.4.304)"
        EXT_SUMMARY+=("declared REQUIRED Pi extension set: VERDICT:${_ae_pi_v:-FAIL} — a required extension did NOT install.")
      fi
      # ── RESTART-REQUIRED (§11.4.304(A), §11.4.228(D)) ─────────────────────
      # MEASURED TRAP, the reason this notice exists: agents read the extension /
      # command / picker surface ONCE, at startup. A mid-session install left
      # pi-multi-account INVISIBLE and the operator lost two Claude subscriptions
      # before discovering it. "installed" is not "visible" until the session is
      # restarted, so the count comes from the installer's own machine-readable
      # SUMMARY line (never from prose) and is replayed by print_summary.
      _ae_new=0; _ae_rel=0
      _ae_sum=$(printf '%s\n' "$_ae_out" | grep -m1 '^SUMMARY' || true)
      if [ -n "$_ae_sum" ]; then
        _ae_new=$(printf '%s' "$_ae_sum" | sed -n 's/.*[[:space:]]installed=\([0-9][0-9]*\).*/\1/p')
        _ae_rel=$(printf '%s' "$_ae_sum" | sed -n 's/.*[[:space:]]relinked=\([0-9][0-9]*\).*/\1/p')
        [ -n "$_ae_new" ] || _ae_new=0
        [ -n "$_ae_rel" ] || _ae_rel=0
      fi
      if [ "$_ae_new" -gt 0 ] || [ "$_ae_rel" -gt 0 ]; then
        if [ "$_ae_mode" = dry-run ]; then
          EXT_SUMMARY+=("RESTART WOULD BE REQUIRED — $_ae_new extension link(s) would be installed and $_ae_rel relinked (--dry-run wrote NOTHING).")
        else
          EXT_SUMMARY+=("RESTART REQUIRED — $_ae_new extension link(s) were NEWLY installed and $_ae_rel relinked.")
          EXT_SUMMARY+=("  Pi reads its extension/command/picker surface ONCE, at STARTUP: a session already running")
          EXT_SUMMARY+=("  when this update ran will NOT see them. MEASURED TRAP: a mid-session install left")
          EXT_SUMMARY+=("  pi-multi-account invisible and the operator lost two Claude subscriptions discovering it.")
          EXT_SUMMARY+=("  Restart pi (and any open agent session) before using the new commands or pickers.")
        fi
      fi
    fi
  fi
  if [ "$_ae_rc" -ne 0 ] && [ "${AGENT_EXTENSIONS_STRICT:-0}" = 1 ]; then
    warn "update.sh: cross-agent extension wiring FAILED (exit $_ae_rc) and AGENT_EXTENSIONS_STRICT=1"
    [ "$INTERRUPTED" = 1 ] && return 130
    [ "$UPD_C_CF" -gt 0 ] && return 3
    return 1
  fi

  # §11.4.304: Pi's render budget. The tuning existed but NOTHING invoked it, so
  # every host kept Pi's unbounded transcript render cost until a session died of
  # it (§11.4.205). MEASURED: pi CPU 95% -> 38% once applied. The POLICY (opt-out,
  # dry-run, refusal handling) lives in apply_pi_render_budget.sh so it cannot
  # drift between this script and setup.sh (§11.4.227).
  #
  # It writes Pi's OWN user settings file (~/.pi/agent/settings.json, or
  # PI_SETTINGS) — the only place Pi reads settings from, so a project-scoped copy
  # would tune nothing. Only the two keys the tuner owns are touched, every other
  # key is preserved, the run is idempotent, and nothing is created when no such
  # file exists. A failure is a WARNING and never a failed update: a settings write
  # must never break an update, and AGENT_EXTENSIONS_STRICT does not reach here
  # (this is not extension wiring). Opt out with PI_RENDER_BUDGET=off.
  local _rb_rc=0
  local _rb_mode
  _rb_mode=$(printf '%s' "${PI_RENDER_BUDGET:-apply}" | tr '[:upper:]' '[:lower:]')
  if [ "$_rb_mode" = off ] || [ "$_rb_mode" = false ] || [ "$_rb_mode" = 0 ]; then
    say "  PI_RENDER_BUDGET=off — Pi render-budget tuning skipped."
  elif [ -z "$cdir" ]; then
    say "  Pi render-budget tuning skipped: no constitution checkout to run it from"
  elif [ ! -f "$cdir/scripts/agent_extensions/apply_pi_render_budget.sh" ]; then
    warn "update.sh: render-budget policy script missing — Pi keeps its render cost (§11.4.304)"
  else
    local _rb_out=""
    say "  applying the Pi render-budget tuning (settings: ${PI_SETTINGS:-${HOME:-}/.pi/agent/settings.json})"
    if [ "$DRY" = 1 ]; then
      _rb_out=$(PI_RENDER_BUDGET=dry-run bash "$cdir/scripts/agent_extensions/apply_pi_render_budget.sh" 2>&1) || _rb_rc=$?
    else
      _rb_out=$(bash "$cdir/scripts/agent_extensions/apply_pi_render_budget.sh" 2>&1) || _rb_rc=$?
    fi
    while IFS= read -r _rb_l; do [ -n "$_rb_l" ] && say "    $_rb_l"; done <<<"$_rb_out"
    if [ "$_rb_rc" -ne 0 ]; then
      warn "update.sh: Pi render-budget tuning did NOT apply (exit $_rb_rc) — see the RENDER-BUDGET lines above; the update itself is kept (§11.4.304)"
    fi
  fi

  # §11.4.177: keep the release shim current in the project this update just touched. Non-fatal.
  local _shim_helper
  _shim_helper="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd)/release/ensure_release_shim.sh"
  if [ -x "$_shim_helper" ]; then
      bash "$_shim_helper" "${ROOT:-$PWD}" --quiet || printf 'WARNING: release shim not updated; re-run: bash %s %s\n' "$_shim_helper" "${ROOT:-$PWD}" >&2
  fi
  print_summary
  [ "$INTERRUPTED" = 1 ] && return 130
  [ "$UPD_C_CF" -gt 0 ] && return 3
  [ "$UPD_C_FL" -gt 0 ] && return 1
  return 0
}

if [ "$UPD_SOURCED" = 0 ]; then main "$@"; exit $?; fi
