#!/usr/bin/env bash
# setup.sh — one-time constitution submodule setup for the consuming project.
#
# Wires the post-update auto-propagation hook so that every `git pull` /
# `git submodule update` of this constitution submodule automatically:
#   1. Registers new/modified skills (§11.4.164)
#   2. Installs new/modified hooks
#   3. Merges MCP configs
#   4. Syntax-validates changed scripts
#   5. Installs git hooks into the consuming project
#
# Idempotent: safe to re-run after every clone or when hooks go stale.
#
# Usage (from the consuming project root; standard layout first, legacy second):
#   bash submodules/constitution/scripts/setup.sh
#   bash constitution/scripts/setup.sh                      # legacy layout
#   bash <constitution>/scripts/setup.sh --project-root /path/to/project
#   bash <constitution>/scripts/setup.sh --project-root=/path/to/project
#   bash <constitution>/scripts/setup.sh --check-only       # verify, report drift
#   bash <constitution>/scripts/setup.sh --auto-propagate=off   # record the opt-out
#   bash <constitution>/scripts/setup.sh --allow-global-hooks-path
#   bash <constitution>/scripts/setup.sh --sync-upstreams=ask   # also sync every upstream (asks first)
#
# Upstream sync (scripts/sync/sync_all_upstreams.sh, docs/guides/sync_upstreams_user_guide.md):
# --sync-upstreams=off|check|apply|ask (or env CONSTITUTION_SYNC_UPSTREAMS; default off, which only prints
# the command). check fetches every remote of the project and of every submodule recursively and reports;
# apply also fast-forwards (never push, commit, force, reset or rebase); ask runs the interactive wizard
# (questions on /dev/tty before fetching and before every change; skipped without a terminal). The step runs
# after the hooks are installed and is not run with --check-only. Only a FAILED apply makes setup exit 1;
# UPDATES-AVAILABLE, ATTENTION, INCONCLUSIVE, LOCKED and BLIND are reported and do not.
#
# Target selection (round 7): the ENVIRONMENT never chooses the repository
# this script writes to. The constitution dir is ALWAYS this script's own
# checkout ($SCRIPT_DIR/..); an exported $CONST_DIR naming any other directory
# is refused (exit 2, nothing written). Project root: --project-root (an
# explicit argument) wins; otherwise the checkout's OWNER — its git
# superproject when it is a submodule, or the work tree that holds it when it
# is a vendored plain copy — and an ambient $PROJECT_ROOT naming anything else
# is ignored with a warning; only a STANDALONE checkout (no owner) falls back
# to $PROJECT_ROOT, then the layout suffix resolved by
# scripts/lib/constitution_layout.sh. Never <project>/submodules.
# Propagation lock: step 2c takes the same lock as the installed hooks
# (<git-dir>/constitution-pending-update.lock, exclusive create; a lock whose
# recorded owner is provably dead -- no /proc/<pid>, or a different process
# start time -- is reclaimed with a warning, a live / unprovable / owner-less /
# symlink lock is never touched; the consumer hook additionally reclaims an
# owner-less lock older than 60 s, setup.sh and post-merge deliberately do not:
# they cannot tell a half-written lock of a live run from an abandoned one).
# When another propagation holds it, post_update_hook.sh is NOT run,
# the pending stamp is kept, and setup exits 1 ("setup is INCOMPLETE": re-run
# when the other run has finished, or remove a stale lock by hand).
# Git hooks go to the dir git really uses (`git rev-parse --git-path hooks`),
# only real git hook names are installed, and a different existing hook is
# backed up first to
#   $(git rev-parse --git-common-dir)/constitution-hook-backup/<UTC stamp>/<pass>/<name>
# (pass = constitution|project|submodule; never inside a core.hooksPath work
# tree). Regular files are copied with their mode; a SYMLINK hook is backed up
# AS A LINK (same target, never dereferenced, so a link to a file outside the
# repo is never copied); next to it <name>.link records TARGET= (as stored)
# and ABSOLUTE= (resolved against the hooks dir, so a RELATIVE target is still
# findable from the backup dir; restore the link itself with
# `cp -P <backup> <hooks>/<name>`); any other file type (FIFO, socket, directory, device)
# is refused and left in place, without ever being opened. A backup is NEVER
# overwritten: when that path is taken by a different hook the next free
# <name>.N is used. Backups made before 2026-10-29 live in the old location
# <hooks>/.constitution-hook-backup/ (kept, never deleted; there is no
# --restore mode — restore by copying a backup back by hand).
# Pending-update consumer (§11.4.164): when the constitution is a real
# submodule (gitlink) of the project, scripts/hooks/constitution-submodule-post-checkout
# is installed as the SUBMODULE's post-checkout (its own hooks dir, e.g.
# .git/modules/<name>/hooks), with the same backup rule (pass = submodule).
# git runs the parent's post-merge before it updates the submodule, so that
# hook runs the propagation once the checkout reaches the merged gitlink.
# Skipped with a warning when the submodule sets its own core.hooksPath.
# setup.sh itself consumes a matching pending stamp
# (<git-dir>/constitution-pending-update, PER WORKTREE: `git rev-parse
# --absolute-git-dir`, .git/worktrees/<name> in a linked worktree) only when
# its ROOT is this project (physical path), its REL is this submodule and its
# NEW equals the current checkout; it passes OLD/NEW to post_update_hook.sh
# and, when that hook succeeds, records <git-dir>/constitution-applied-ref.
# Step order: the post-update hook runs first; its failure (e.g. a fresh
# consumer without helix-deps.yaml fails CM-HELIX-DEPS-MANIFEST-PRESENT) is
# reported, the hooks are STILL installed (steps 3/3b), and setup exits 1 at
# the END (the stamp is kept and no applied ref is recorded, so a re-run
# retries).
# TRUST MODEL (printed by every run): after a pull the installed hooks run
# <constitution>/scripts/post_update_hook.sh of the NEWLY CHECKED-OUT gitlink
# commit (fetched code) automatically, but only when that commit is reachable
# from the submodule's upstream default branch (origin/HEAD|main|master, never
# fetched by the hooks) and is not a downgrade; otherwise they print the manual
# command. The installed hooks are self-contained copies: they source and run
# NOTHING from the checkout before those checks pass. setup.sh itself is
# different: it runs THIS checkout's post_update_hook.sh without those checks
# (you are running this checkout's code by hand). A branch switch, checkout or
# reset that moves the submodule through git's own recursion
# (submodule.recurse=true / --recurse-submodules) runs NO hook at all and prints
# nothing (measured: git 2.53.0, `checkout -B` with submodule.recurse=true);
# run setup.sh or post_update_hook.sh by hand after it. Disable with `git config constitution.autoPropagate false` (or
# --auto-propagate=off, which records exactly that in the project's local
# config; --auto-propagate=on records true) or env CONSTITUTION_AUTO_PROPAGATE=off.
# Without the flag the current setting is kept and printed (unset = on).
# Shared hooks dirs: setup refuses (exit 1, nothing written, nothing run) when
# core.hooksPath is set at a scope other than local/worktree (global/system/
# command line: a machine-wide hooks dir would be replaced), or when the hooks
# dir git uses resolves PHYSICALLY (every symlink followed, so a symlinked
# .git/hooks or a symlinked .git/modules/<name>/hooks counts too) to a
# directory outside the project's git dir, common dir and work tree — or, for
# the constitution submodule, outside the submodule's own git dir — unless
# --allow-global-hooks-path is given. Even with that flag the submodule
# consumer is NEVER installed into a hooks dir outside the submodule's own git
# dir (it is skipped with a warning); only the project hooks are written there.
# The checks and the install/backup code are the ONE implementation in
# scripts/lib/hook_install.sh, shared with post_update_hook.sh (STEP 4).
# --check-only: parse-checks post_update_hook.sh and compares the INSTALLED
# post-merge and submodule consumer with their sources (sha256); exit 1 on a
# parse error, a missing hook or drift (re-run setup.sh to refresh).
# Hook-name collision: when the project's scripts/git_hooks/ ships a hook with
# the SAME name as a constitution hook but different bytes, the constitution
# hook stays installed, the project hook is NOT installed, the collision is
# reported and the run exits 1 (refused, never a silent overwrite and never a
# flip-flop between re-runs). Merge the project logic into a hook with another
# name, or call it from your own wrapper, then re-run.
# A hooks dir that physically lies in a directory TRACKED by the project
# (core.hooksPath at a committed dir, or a .git/hooks symlinked into the work
# tree) is warned about (installing would modify tracked files).
# CONSTITUTION_SETUP_BACKUP_STAMP (optional, [A-Za-z0-9._-]) replaces the UTC
# stamp of the backup directory (deterministic tests); anything else -> exit 2.
# Exit: 0 ok · 1 failure (not a constitution, not a git work tree, a hook
# could not be installed or backed up, a hook-name collision: resolve it by
# renaming the project hook in scripts/git_hooks/ and re-run; the post-update
# hook failed; a refused core.hooksPath; --check-only found drift; the setup dependency
# pdftotext is missing in the default full mode, stopped before anything is written) · 2 usage ·
# 4 --check-only only: the hook files are in sync but the setup dependency pdftotext is missing.

#
# ── Two modes (added 2026-12-01) ─────────────────────────────────────────
# 1. HOOK MODE (everything documented above): this file run from inside an installed constitution checkout,
#    e.g. `bash submodules/constitution/scripts/setup.sh`. Behaviour unchanged.
# 2. BOOTSTRAP MODE (the curl-installable entry point): this file run anywhere else (piped from curl,
#    downloaded on its own) or with --bootstrap. From any directory inside a git project it installs the
#    constitution as submodules/constitution when missing (mirror fallback list), updates it fast-forward only
#    when behind, initialises the mandatory nested submodules, runs hook mode, creates helix-deps.yaml when
#    missing, creates or amends the agent instruction files (CLAUDE.md AGENTS.md QWEN.md GEMINI.md, or the list in the
#    constitution's agent_carriers.list) with the inheritance block (top of an existing file, after a leading BOM;
#    nothing overwritten), verifies, and only after a successful verdict runs CodeGraph init/sync THROUGH the
#    constitution's writer entry scripts/codegraph/codegraph_safe.sh (never stock `codegraph init .`) and `lumen index .`
#    when those tools exist. `git submodule add` is never run over an existing path (it would ADOPT it); the one exception is a
#    PROVABLY EMPTY directory (no entry at all, hidden ones included), which holds no data to protect: it is removed with rmdir and
#    used for the submodule. The writer entry's own usage is probed for --wait before it is run.
#      curl -fsSL https://raw.githubusercontent.com/HelixDevelopment/HelixConstitution/main/scripts/setup.sh | bash
#      curl -fsSL <URL> | bash -s -- --dry-run          (bootstrap flags: bash scripts/setup.sh --bootstrap --help)
#    Mode choice: --bootstrap forces bootstrap (scripts/install.sh does the same through the PRIVATE variable
#    HELIX_SETUP_INTERNAL_MODE, which this script also sets to `hooks` for its own calls of the hook installer); a public
#    HELIX_SETUP_MODE is NOT read (an ambient value must not hijack install_constitution.sh's hook-mode call);
#    otherwise a file living in a constitution checkout is hook mode, anything else bootstrap.
#    Guide: docs/guides/setup_script.md. scripts/install.sh only forwards here.

set -euo pipefail

# ── Wizard-state defaults, established at TOP LEVEL ────────────────────────────
# hs_main() initialises these at line ~1188, but NOT every code path passes through
# hs_main first: the legacy/bootstrap path reaches the agent-extension wiring with
# them unset. Under `set -u` that aborts the whole run. Live testing a real consumer
# hit exactly this with HS_DRY ("line 2155: HS_DRY: unbound variable"), the SAME
# class as the earlier WU_QUIET abort — a variable defaulted in one path and read in
# another. Establishing them here makes every path safe regardless of call order
# (§11.4.201: never depend on an ordering the caller does not promise).
HS_DRY=0
HS_DRY_NOINSTALL=0
HS_COLOR=1
HS_N=0
HS_TOTAL=8
HS_WARNINGS=0
HS_WARN_LIST=""
HS_CARRIERS=""
HS_CARRIER_SRC=""
HS_CARRIER_NOTE=""
HS_CARRIER_RESULT=""
HS_SUBREL=""
HS_SUB_ABS=""
HS_SUB_OWN=""
HS_SUBSTATE=""
HS_EMPTY_SUBPATH=""
HS_TMPFILE=""
HS_SENTINEL=""
HS_CHILD=""
HS_ORDERED=""
HS_VERSION="${HS_VERSION:-}"
HS_MARK_BEGIN=""
HS_MARK_END=""
HS_HTTPS_OPTS=""
HS_CG_BUSY_NOTE=""
HS_CG_EXIT_DOC=""
HS_CG_WAIT=0
HS_CG_WAIT_NOTE=""

# ══════════════════════════════════════════════════════════════════════════
# BOOTSTRAP MODE (curl-installable entry point; added 2026-12-01, see header)
# ══════════════════════════════════════════════════════════════════════════
# Everything below, up to the dispatch `if` before "legacy mode", is function
# definitions only. Nothing runs until the whole file has been parsed: a
# truncated download is a syntax error or ends before the dispatch line, and
# the entry point refuses to run without its sentinel argument.
HS_VERSION="1.0.0"
HS_SENTINEL="__HELIX_SETUP_RUN__"

# name|https clone URL|ssh clone URL — the SAME URLs as hi_upstream_table in
# scripts/install_constitution.sh (a test compares the two tables).
hs_upstream_table() {
  printf '%s\n' \
    'github|https://github.com/HelixDevelopment/HelixConstitution.git|git@github.com:HelixDevelopment/HelixConstitution.git' \
    'gitlab|https://gitlab.com/helixdevelopment1/helixconstitution.git|git@gitlab.com:helixdevelopment1/helixconstitution.git' \
    'gitlab-vasic|https://gitlab.com/vasic-digital/HelixConstitution.git|git@gitlab.com:vasic-digital/HelixConstitution.git' \
    'gitflic|https://gitflic.ru/project/helixdevelopment/helixconstitution.git|git@gitflic.ru:helixdevelopment/helixconstitution.git' \
    'gitverse|https://gitverse.ru/helixdevelopment/HelixConstitution.git|git@gitverse.ru:helixdevelopment/HelixConstitution.git' \
    'github-vasic|https://github.com/vasic-digital/HelixConstitution.git|git@github.com:vasic-digital/HelixConstitution.git'
}

hs_help() {
  printf '%s\n' 'setup.sh — install, update and fully wire the Helix Constitution in a project (bootstrap mode)

Usage:
  curl -fsSL https://raw.githubusercontent.com/HelixDevelopment/HelixConstitution/main/scripts/setup.sh | bash
  curl -fsSL <URL> | bash -s -- [flags]          bash scripts/setup.sh --bootstrap [flags]

Run it from anywhere inside the git project you want to bind to the Constitution. It
  1. installs the constitution as the git submodule submodules/constitution (or finds the one that is
     already there, at any path) and initialises every mandatory nested submodule (one level, no --recursive);
  2. updates it when it is behind the latest upstream main tip (or --ref): scripts/update.sh when the constitution has it
     (it REBASES local commits onto the upstream), else scripts/update_constitution.sh --ref <that tip> (fast-forward only),
     else git merge --ff-only; the result is checked (HEAD must contain the target) before it is called an update;
  3. wires the git hooks (the constitution'"'"'s own scripts/setup.sh) and creates helix-deps.yaml if missing;
  4. creates the agent files CLAUDE.md / AGENTS.md / QWEN.md / GEMINI.md (or the constitution'"'"'s agent_carriers.list) in the
     project root when missing, or adds the inheritance block at the TOP of an existing one that has none (after a
     leading BOM; nothing is overwritten or lost; a stale block whose pointer does not resolve is replaced; a symlinked file is never
     rewritten); only files setup wrote are staged (plus the constitution gitlink, and only when .gitmodules declares that path);
  5. validates everything and prints a verdict;
  6. only after a successful verdict: CodeGraph init/sync through <constitution>/scripts/codegraph/codegraph_safe.sh (when
     codegraph is installed: its own usage is probed first, and --wait is passed only when that usage lists it, so its exit code is the
     result of the run; a writer whose usage has no --wait is run without it and its detached run is never called finished; stock
     codegraph init/sync is never run) and `lumen index .`
     (when lumen is installed, and never while a detached codegraph indexer is still running). Indexing problems are warnings.
It never pushes, never commits and never forces anything. It deletes nothing that was already there and never adds a submodule over an existing path; the ONE exception is a
provably empty directory, which holds no data and is used for the submodule (anything inside it keeps the refusal); only when an install it just
started fails half-way does it remove exactly what that run created (the half-added submodule entry), so a retry starts clean.
Content it brings in is checked to be the Helix Constitution before any of its scripts runs; if it is not, the install that run made is undone.

Flags (also `--flag=value`):
  --dir DIR, --project-root DIR   project to bind (default: the current directory; its git root is used)
  --ref REF                       tag/branch/commit to install or update to (default: the upstream main tip)
  --repo-url URL                  clone URL to try (repeatable, tried in order; replaces the built-in mirror list); a URL with
                                  credentials (user information in http(s)/git://, user:password@ elsewhere, a query string) is refused
  --ssh                           use the SSH URLs of the built-in list instead of HTTPS
  --allow-insecure-url            accept http:// and git:// URLs given with --repo-url
  --init-git                      run `git init` when DIR is not inside a git repository (default: refuse, exit 3)
  --force-update                  run the update step even when the checkout is up to date (it never overrides the ahead / diverged
                                  guards: such a checkout is reported and left alone)
  --skip-hooks                    do not run the constitution hook installer (no hooks, no manifest step)
  --skip-nested                   do not initialise the mandatory nested submodules
  --with-third-party              also initialise third-party nested submodules (default: only own-org ones)
  --no-index                      never run codegraph / lumen
  --index-timeout SEC             time limit for each indexing command, the wait for a detached codegraph run included (default: none)
  --not-constitution-repo         the project has its own Constitution.md and is not the constitution repository
  --dry-run                       inspect and print the plan; change nothing
  --yes, --non-interactive        accepted for compatibility: setup never asks a question
  --no-color                      plain output (NO_COLOR is honoured too)
  --color auto|always|never       force the colour decision (default: auto = a TTY, no NO_COLOR, TERM != dumb)
  --no-banner                     print no banner at all
  --banner auto|always|never      banner policy (default: auto = the logo art with an animated reveal on a
                                  terminal, ONE title line in a pipe / CI / TERM=dumb, nothing under --quiet)
  --json                          machine-readable output: one JSON object per line on stdout (log events,
                                  then one summary object). Nothing but JSON is written to stdout in this mode.
  --log-file FILE                 also write every message to FILE (overwritten per run)
  --interactive                   ask the questions below before changing anything. Needs a terminal; without
                                  one it FAILS (exit 2) rather than hanging or silently assuming. Each question
                                  shows its default and takes it on Enter.
  --scope project|user            scope for the agent-extension wiring (default: project; user writes into $HOME)
  --agent-extensions MODE         wire the agent extensions: apply (default) | dry-run | off
  --token-efficiency / --no-token-efficiency
                                  wire the token-efficiency stack (interactive default: yes)
  --index                         run CodeGraph / Lumen indexing even in a context that would skip it
  --bootstrap                     force bootstrap mode when run from inside a constitution checkout
  --version | -h, --help

Exit codes: 0 ok (warnings allowed) · 1 failure (clone, install or step failed) · 2 usage ·
3 precondition blocked (no git, not a git repository, the constitution repo itself, update failed or blocked) ·
5 verification failed (no indexing was run; a failing hook installer is one of the verification checks) · 130/143 interrupted.
Network: tries every mirror in order; with no network and an installed constitution it only verifies.
Docs: docs/guides/setup_script.md'
}

# hs_color_init — one colour decision, delegated to the shared ui_init so setup.sh,
# update.sh and install.sh agree (§ see the prefix table). HS_COLOR=0 (--no-color)
# maps to WU_COLOR=never; the legacy C_* variables are kept as aliases because
# older lines in this file still interpolate them, but they now carry the SAME
# decision ui_init made, so they cannot disagree with it.
hs_color_init() {
  [ "${HS_COLOR:-1}" = 1 ] || WU_COLOR=never
  [ "${HS_COLOR:-1}" = 1 ] || [ -z "${WU_COLOR_EXPLICIT:-}" ] || WU_COLOR="$WU_COLOR_EXPLICIT"
  ui_init
  C_G=$WU_C_GREEN; C_Y=$WU_C_YELLOW; C_R=$WU_C_RED; C_B=$WU_C_BOLD; C_N=$WU_C_RESET
}
# The hs_* names are the script's long-standing internal API (249 call sites) and
# are KEPT: each one now forwards to the single ui_* convention below, so the whole
# script emits the documented prefix table without touching a single call site
# (CON-651). hs_step keeps the [n/total] numbering by feeding ui_step.
# hs_say — a plain informational line. In TEXT mode it stays exactly what it always
# was (raw, unprefixed) because the surrounding output and its tests depend on that
# byte-for-byte; in --json mode it becomes a normal info event so stdout stays a
# pure JSON Lines stream a test can parse without special-casing prose (§ CON-651).
hs_say()  { if [ "${WU_JSON:-0}" = 1 ]; then ui_info "$*"; else printf '%s\n' "$*"; fi; }
hs_step() { WU_STEP_TOTAL=$HS_TOTAL; ui_step "$*"; HS_N=$WU_STEP_N; }
hs_ok()   { ui_ok "$*"; }
hs_plan() { ui_info "(dry-run) $*"; }
hs_warn() { ui_warn "$*"; HS_WARNINGS=$((HS_WARNINGS + 1)); HS_WARN_LIST="${HS_WARN_LIST}${*}"$'\n'; }
hs_err()  { ui_err "$*"; }

# ── the one output convention (§ CON-651) ────────────────────────────────────
# >>> WIZARD_UI_SHARED (canonical; scripts/setup.sh carries an identical copy) >>>
# ui__now -> seconds (integer). Used for progress durations only and never emitted
# into JSON, so a test's assertion never depends on the clock.
ui__now() { printf '%s' "${SECONDS:-0}"; }

# ui__state — make every variable this convention reads exist, ONCE.
# This exists because a script running under `set -u` may emit a warning from an
# early flag-validation path BEFORE ui_init is reached (setup.sh does exactly
# that: an unknown argument is reported before the colour decision is made). Under
# `set -u` an unset WU_C_RED is a hard abort, so the safe default is established
# here instead of assuming a call order the caller does not guarantee (§11.4.201).
ui__state() {
  [ -n "${WU_STATE_READY:-}" ] && return 0
  : "${WU_COLOR:=auto}"; : "${WU_JSON:=0}"; : "${WU_QUIET:=0}"; : "${WU_VERBOSE:=0}"
  : "${WU_LOG:=}"; : "${WU_BANNER:=auto}"; : "${WU_BANNER_DELAY:=0.035}"
  : "${WU_PROJECT:=Helix Constitution}"
  : "${WU_C_RESET:=}"; : "${WU_C_RED:=}"; : "${WU_C_GREEN:=}"; : "${WU_C_YELLOW:=}"
  : "${WU_C_BLUE:=}"; : "${WU_C_BOLD:=}"; : "${WU_C_DIM:=}"
  WU_TTY=${WU_TTY:-0}; WU_COLOR_ON=${WU_COLOR_ON:-0}; WU_UNICODE=${WU_UNICODE:-0}
  WU_SEQ=${WU_SEQ:-0}; WU_STEP_N=${WU_STEP_N:-0}; WU_STEP_TOTAL=${WU_STEP_TOTAL:-0}
  WU_ART_CACHE=${WU_ART_CACHE:-}; WU_ART_ROWS=${WU_ART_ROWS:-0}
  WU_PROG_LABEL=${WU_PROG_LABEL:-}; WU_PROG_T0=${WU_PROG_T0:-0}
  # The five record arrays must exist too: `ui_summary` reads ${#WU_FAILED[@]},
  # and under `set -u` an UNSET array is a hard "unbound variable" abort. The
  # ${VAR+x} form tests existence without reading the value, so this is safe
  # under `set -u` and does not clobber an array a caller already filled.
  [ -n "${WU_CHANGED+x}" ] || WU_CHANGED=()
  [ -n "${WU_ALREADY+x}" ] || WU_ALREADY=()
  [ -n "${WU_SKIPPED+x}" ] || WU_SKIPPED=()
  [ -n "${WU_FAILED+x}" ]  || WU_FAILED=()
  [ -n "${WU_WARNED+x}" ]  || WU_WARNED=()
  WU_STATE_READY=1
  return 0
}

# ui_init — decide TTY / colour / unicode ONCE. Every later function reads this
# decision, so a mid-run environment change cannot produce half-coloured output.
# All defaults are resolved here (not at source time) so the marked block is pure
# function definitions and can be embedded in a script that must not execute
# anything while being parsed.
ui_init() {
  ui__state
  : "${WU_COLOR:=auto}"
  : "${WU_JSON:=0}"
  : "${WU_QUIET:=0}"
  : "${WU_VERBOSE:=0}"
  : "${WU_LOG:=}"
  : "${WU_BANNER:=auto}"
  : "${WU_BANNER_DELAY:=0.035}"
  : "${WU_PROJECT:=Helix Constitution}"
  WU_TTY=0; WU_COLOR_ON=0; WU_UNICODE=0
  WU_SEQ=0; WU_STEP_N=0; WU_STEP_TOTAL=${WU_STEP_TOTAL:-0}
  WU_PROG_LABEL=''; WU_PROG_T0=0
  WU_CHANGED=(); WU_ALREADY=(); WU_SKIPPED=(); WU_FAILED=(); WU_WARNED=()
  local on=0
  if [ -t 1 ]; then WU_TTY=1; fi
  case "$WU_COLOR" in
    always) on=1 ;;
    never)  on=0 ;;
    *)      # auto: a real terminal, no NO_COLOR, and not a dumb terminal.
            if [ "$WU_TTY" = 1 ] && [ -z "${NO_COLOR:-}" ] && [ "${TERM:-dumb}" != dumb ]; then on=1; fi ;;
  esac
  WU_COLOR_ON=$on
  case "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" in
    *[Uu][Tt][Ff]*) WU_UNICODE=1 ;;
    *)              WU_UNICODE=0 ;;
  esac
  if [ "$on" = 1 ]; then
    WU_C_RESET=$'\033[0m'; WU_C_RED=$'\033[31m'; WU_C_GREEN=$'\033[32m'
    WU_C_YELLOW=$'\033[33m'; WU_C_BLUE=$'\033[34m'; WU_C_BOLD=$'\033[1m'
    WU_C_DIM=$'\033[2m'
  else
    WU_C_RESET=''; WU_C_RED=''; WU_C_GREEN=''; WU_C_YELLOW=''
    WU_C_BLUE=''; WU_C_BOLD=''; WU_C_DIM=''
  fi
  return 0
}

# ui__jesc VAR TEXT — assign TEXT escaped for a JSON string to VAR (no subshell,
# so it is cheap enough for a loop).
ui__jesc() {
  local s=$2
  s=${s//\\/\\\\}; s=${s//\"/\\\"}
  s=${s//$'\t'/\\t}; s=${s//$'\n'/\\n}; s=${s//$'\r'/\\r}
  printf -v "$1" '%s' "$s"
}

# ui__emit LEVEL TEXT — the single sink. Every public function funnels here, so
# the prefix table, the JSON shape and the log file are defined in exactly one
# place and cannot drift apart.
ui__emit() {
  ui__state
  local level=$1 text=$2 prefix stream=1 esc='' line
  case "$level" in
    step)   prefix='==> '; esc=$WU_C_BOLD ;;
    info)   prefix='  -> '; esc=$WU_C_BLUE ;;
    ok)     prefix='  ok '; esc=$WU_C_GREEN ;;
    warn)   prefix='  !! '; esc=$WU_C_YELLOW; stream=2 ;;
    skip)   prefix='  ?? '; esc=$WU_C_DIM;    stream=2 ;;
    error)  prefix='  xx '; esc=$WU_C_RED;    stream=2 ;;
    *)      prefix='  .. '; esc=$WU_C_DIM ;;
  esac
  WU_SEQ=$((WU_SEQ + 1))
  if [ "$WU_JSON" = 1 ]; then
    local jt jl jp
    ui__jesc jt "$text"; ui__jesc jl "$level"; ui__jesc jp "${prefix% }"
    line=$(printf '{"event":"log","level":"%s","prefix":"%s","seq":%d,"text":"%s"}' \
      "$jl" "$jp" "$WU_SEQ" "$jt")
  else
    line=$(printf '%s%s%s%s' "$esc" "$prefix" "$text" "$WU_C_RESET")
  fi
  if [ "$stream" = 2 ]; then
    printf '%s\n' "$line" >&2
  else
    printf '%s\n' "$line"
  fi
  [ -n "${WU_LOG:-}" ] && printf '%s\n' "$line" >>"$WU_LOG" 2>/dev/null
  return 0
}

# ── levels ────────────────────────────────────────────────────────────────────
ui_step() {
  WU_STEP_N=$((WU_STEP_N + 1))
  if [ "$WU_JSON" = 0 ] && [ "${WU_STEP_TOTAL:-0}" -gt 0 ]; then
    ui__emit step "[$WU_STEP_N/$WU_STEP_TOTAL] $*"
  else
    ui__emit step "$*"
  fi
}
ui_info()   { [ "${WU_QUIET:-0}" = 1 ] && return 0; ui__emit info "$*"; }
ui_ok()     { [ "${WU_QUIET:-0}" = 1 ] && return 0; WU_CHANGED+=("$*"); ui__emit ok "$*"; }
ui_warn()   { WU_WARNED+=("$*"); ui__emit warn "$*"; }
ui_err()    { WU_FAILED+=("$*"); ui__emit error "$*"; }
ui_detail() { { [ "${WU_VERBOSE:-0}" = 1 ] || [ "${WU_QUIET:-0}" = 1 ]; } && return 0; ui__emit detail "$*"; }

# ui_skip WHAT [WHY] — a deliberate omission. The WHY matters: an omission without
# a reason is indistinguishable from a bug (§11.4.3 SKIP-with-reason).
ui_skip() {
  local what=$1 why=${2:-}
  if [ -z "$why" ]; then why='no reason given'; fi
  WU_SKIPPED+=("$what"$'\t'"$why")
  ui__emit skip "$what - $why"
}

# ui_present TEXT — record something ALREADY in place. Kept separate from ui_ok so
# the summary can tell "this run changed it" from "it was already correct".
ui_present() { [ "${WU_QUIET:-0}" = 1 ] && return 0; WU_ALREADY+=("$*"); ui__emit info "$* (already present)"; }

# ── progress ─────────────────────────────────────────────────────────────────
# ui_progress_start LABEL — announce a long step before it runs.
ui_progress_start() {
  WU_PROG_LABEL=$1
  WU_PROG_T0=$(ui__now)
  [ "${WU_QUIET:-0}" = 1 ] && return 0
  ui__emit detail "start: $1"
  return 0
}

# ui_progress_tick [TEXT] — a live line, only on an interactive terminal, only in
# text mode, only when verbose. A \r in a log file is garbage, so it is never
# written there; off a TTY this prints nothing at all.
ui_progress_tick() {
  { [ "$WU_TTY" = 1 ] && [ "$WU_JSON" = 0 ] && [ "$WU_QUIET" = 0 ] && [ "${WU_VERBOSE:-0}" = 1 ]; } || return 0
  printf '\r%s  .. %s%s' "$WU_C_DIM" "${1:-$WU_PROG_LABEL}" "$WU_C_RESET" >&2
  return 0
}

# ui_progress_done [ok|fail] — close the label with its duration.
ui_progress_done() {
  local st=${1:-ok} t0=${WU_PROG_T0:-0} dur=$(( $(ui__now) - t0 ))
  if { [ "$WU_TTY" = 1 ] && [ "$WU_JSON" = 0 ] && [ "${WU_VERBOSE:-0}" = 1 ] && [ "$WU_QUIET" = 0 ]; }; then
    printf '\r\033[K' >&2
  fi
  if [ "$st" = ok ]; then
    [ "${WU_QUIET:-0}" = 1 ] || ui__emit ok "$WU_PROG_LABEL (${dur}s)"
  else
    ui__emit error "$WU_PROG_LABEL (${dur}s)"
  fi
  return 0
}

# ── summary ──────────────────────────────────────────────────────────────────
# ui_summary TITLE — the per-run tally: what changed, what was already present,
# what was skipped and why, what failed. Returns 1 when anything failed (so the
# caller keeps ownership of its exit code); 0 otherwise, warnings included.
ui_summary() {
  ui__state
  local title=${1:-run}
  local n_changed=${#WU_CHANGED[@]} n_already=${#WU_ALREADY[@]}
  local n_skipped=${#WU_SKIPPED[@]} n_failed=${#WU_FAILED[@]} n_warned=${#WU_WARNED[@]}
  local result=ok
  [ "$n_failed" -gt 0 ] && result=failed
  if [ "$WU_JSON" = 1 ]; then
    local e k s title_e
    ui__jesc title_e "$title"
    printf '{"event":"summary","title":"%s","result":"%s",' "$title_e" "$result"
    printf '"counts":{"changed":%d,"already":%d,"skipped":%d,"warned":%d,"failed":%d},' \
      "$n_changed" "$n_already" "$n_skipped" "$n_warned" "$n_failed"
    printf '"changed":['
    k=0; for s in ${WU_CHANGED[@]+"${WU_CHANGED[@]}"}; do ui__jesc e "$s"
      [ "$k" -gt 0 ] && printf ','; printf '"%s"' "$e"; k=$((k + 1)); done
    printf '],"already":['
    k=0; for s in ${WU_ALREADY[@]+"${WU_ALREADY[@]}"}; do ui__jesc e "$s"
      [ "$k" -gt 0 ] && printf ','; printf '"%s"' "$e"; k=$((k + 1)); done
    printf '],"skipped":['
    k=0; for s in ${WU_SKIPPED[@]+"${WU_SKIPPED[@]}"}; do
      [ "$k" -gt 0 ] && printf ','
      ui__jesc e "${s%%$'\t'*}"; printf '{"what":"%s",' "$e"
      ui__jesc e "${s#*$'\t'}"; printf '"why":"%s"}' "$e"; k=$((k + 1)); done
    printf '],"failed":['
    k=0; for s in ${WU_FAILED[@]+"${WU_FAILED[@]}"}; do ui__jesc e "$s"
      [ "$k" -gt 0 ] && printf ','; printf '"%s"' "$e"; k=$((k + 1)); done
    printf ']}\n'
  else
    printf '\n'
    ui__emit step "$title - summary"
    [ "$n_changed" -gt 0 ] && printf '      changed:   %d\n' "$n_changed"
    [ "$n_already" -gt 0 ] && printf '      present:   %d\n' "$n_already"
    [ "$n_skipped" -gt 0 ] && printf '      skipped:   %d\n' "$n_skipped"
    [ "$n_warned"  -gt 0 ] && printf '      warnings:  %d\n' "$n_warned"
    printf '      failed:    %d\n' "$n_failed"
    local s
    for s in ${WU_SKIPPED[@]+"${WU_SKIPPED[@]}"}; do
      printf '      ? %s (%s)\n' "${s%%$'\t'*}" "${s#*$'\t'}"
    done
    if [ "$n_failed" -gt 0 ]; then
      printf '\n'
      for s in ${WU_FAILED[@]+"${WU_FAILED[@]}"}; do ui__emit error "$s"; done
      ui__emit error "RESULT: FAILED"
    else
      ui__emit ok "RESULT: OK"
    fi
  fi
  [ "$n_failed" -gt 0 ] && return 1
  return 0
}

# ── banner ───────────────────────────────────────────────────────────────────
# ui__banner_mode -> art | title | none (the matrix in this file's header).
ui__banner_mode() {
  case "${WU_BANNER:-auto}" in
    never)  printf 'none' ; return 0 ;;
    always) printf 'art'  ; return 0 ;;
  esac
  # --quiet is an explicit request for no decorative output at all: honour it here
  # rather than relying on the title branch's own quiet handling, so the matrix in
  # this file's header and the code agree exactly.
  [ "${WU_QUIET:-0}" = 1 ] && { printf 'none'; return 0; }
  if [ "$WU_TTY" = 1 ] && [ "${TERM:-dumb}" != dumb ] && [ -z "${CI:-}" ]; then
    printf 'art'
  else
    printf 'title'
  fi
}

# ui__art_load — fill WU_ART_CACHE from ui_art_rows (once, lazily). Returns 1 when
# the art is unavailable, which is a legitimate state (a piped run with no
# checkout): the banner then degrades to its title line (§11.4.201(4)).
ui__art_load() {
  WU_ART_CACHE=${WU_ART_CACHE:-}
  WU_ART_ROWS=${WU_ART_ROWS:-0}
  [ -n "$WU_ART_CACHE" ] && return 0
  local raw
  raw=$(ui_art_rows 2>/dev/null) || return 1
  [ -n "$raw" ] || return 1
  # Strip the data file's provenance header when present; a host that emits bare
  # rows (setup.sh's inline block) passes through unchanged.
  WU_ART_CACHE=$(printf '%s\n' "$raw" | sed -n '/^--- art ---$/,$p' | sed '1d')
  [ -n "$WU_ART_CACHE" ] || WU_ART_CACHE=$raw
  WU_ART_ROWS=$(printf '%s\n' "$WU_ART_CACHE" | grep -c '' 2>/dev/null || printf '0')
  return 0
}

# ui__art_rule — a rule exactly as wide as the art, so the banner reads as a block.
ui__art_rule() {
  local w=0 line rule
  while IFS= read -r line; do [ "${#line}" -gt "$w" ] && w=${#line}; done <<EOF
${WU_ART_CACHE:-}
EOF
  [ "$w" -lt 8 ] && w=8
  printf -v rule '%*s' "$w" ''
  printf '%s' "${rule// /-}"
}

# ui__reveal_art — the animation: a top-down reveal that APPENDS. Each frame
# prints only rows not yet printed, so the seal draws itself and the final screen
# is exactly the static art. Appending needs no cursor-control escape, so the
# animation can never leak terminal control sequences; and it runs only on an
# interactive terminal (the matrix above).
ui__reveal_art() {
  local total=${WU_ART_ROWS:-0} chunk printed=0 line
  if [ "$WU_TTY" != 1 ] || [ "$WU_JSON" = 1 ] || [ "${WU_QUIET:-0}" = 1 ] \
     || ! command -v sleep >/dev/null 2>&1; then
    printf '%s\n' "${WU_ART_CACHE:-}"
    return 0
  fi
  chunk=$(( total / 6 )); [ "$chunk" -lt 1 ] && chunk=1
  while IFS= read -r line; do
    printed=$((printed + 1))
    printf '%s%s%s\n' "$WU_C_DIM" "$line" "$WU_C_RESET"
    if [ $((printed % chunk)) -eq 0 ] && [ "$printed" -lt "$total" ]; then
      sleep "$WU_BANNER_DELAY" 2>/dev/null || true
    fi
  done <<EOF
${WU_ART_CACHE:-}
EOF
  return 0
}

# ui_banner [SUBTITLE] — print the banner per the matrix, then return. The ONLY
# escape sequences it can emit are colour ones, and only when ui_init enabled
# colour; the reveal itself is pure text (§ see ui__reveal_art).
ui_banner() {
  local subtitle=${1:-} mode
  mode=$(ui__banner_mode)
  [ "$mode" = none ] && return 0
  ui__art_load >/dev/null 2>&1 || true
  if [ "$mode" = title ]; then
    if [ "$WU_JSON" = 1 ]; then
      ui__emit step "$WU_PROJECT${subtitle:+ - $subtitle}"
    else
      printf '%s==> %s%s%s\n' "$WU_C_BOLD" "$WU_PROJECT" \
        "${subtitle:+ - $subtitle}" "$WU_C_RESET"
    fi
    return 0
  fi
  if [ "${WU_ART_ROWS:-0}" -le 0 ]; then
    # Art was requested but is unreadable. Say so (a silent blank would be the
    # "absence of error = pass" bluff) and fall back to the title (§11.4.201).
    if [ "$WU_JSON" = 0 ]; then
      printf '%s==> %s%s\n' "$WU_C_BOLD" "$WU_PROJECT" "$WU_C_RESET"
      WU_QUIET=0 ui__emit info "banner art unavailable - title only"
    fi
    return 0
  fi
  if [ "$WU_JSON" = 0 ]; then
    local rule; rule=$(ui__art_rule)
    ui__reveal_art
    printf '%s%s%s\n' "$WU_C_DIM" "$rule" "$WU_C_RESET"
    printf '  %s%s%s\n' "$WU_C_BOLD" "$WU_PROJECT" "$WU_C_RESET"
    [ -n "$subtitle" ] && printf '  %s%s%s\n' "$WU_C_DIM" "$subtitle" "$WU_C_RESET"
    printf '%s%s%s\n\n' "$WU_C_DIM" "$rule" "$WU_C_RESET"
  fi
  return 0
}
# <<< WIZARD_UI_SHARED <<<
# ui_art_rows for a script that may have NO checkout: setup.sh is piped straight
# from curl (`curl -fsSL .../setup.sh | bash`), so it cannot read
# scripts/lib/logo_ascii.txt and carries the generated art inline instead. The
# block below is generated by scripts/lib/gen_logo_ascii.py and verified against
# the data file by scripts/gates/cm_wizard_ui_block_consistent.sh.
# >>> LOGO_ASCII (generated by scripts/lib/gen_logo_ascii.py) >>>
# Helix logo ASCII art, derived from assets/helix-seal-512.png
# (sha256 f8be3c2a4047d6e6) by scripts/lib/gen_logo_ascii.py
# — width 42, rows 21, ramp ' .:-=+*#%@'.
# setup.sh is piped straight from curl, so it has no checkout to read
# scripts/lib/logo_ascii.txt from and must carry the art inline. This block
# is verified byte-for-byte against the data file by
# scripts/gates/cm_wizard_logo_art_consistent.sh (§11.4.227 extend-don't-fork).
hs_logo_art_rows() {
  printf '%s\n' \
    '               -+*++*##*=:.' \
    '         .-=+*%%#**######%%%#+-:.' \
    '       =%%%%%#*++*######***#%%%%%%+.' \
    '     .#%#*+++#%%@@@@@@@@@@@%#***#%%%:' \
    '     ##*++*%@@@@@@@%%%@@@@@@@@%#*+#%#' \
    '   .*%*+*%@@@@@@@%**##*#@@@@@@@@%**#%#:' \
    '   #%%*#@@@@@@@@@#+##%%*%@@@@@@@@%#*#%%*' \
    '  +%%#*@@@@@@@@@@@%#%%*#@@@@@@@@@@@#*#%%*' \
    '.###*+%@@@@@@@@@@@@@*+#@@@@@@@@@@@@@*##%#' \
    '*##++%@@@@@@@@@@@@@%++@@@@@@@@@@@@@@##%%#' \
    '+##++@@@@@@@%@@@@@@%++@@@@@@@%@@@@@@%#%%%=' \
    '.###*%@@@@@@+*%@@@@#++@@@@@#**@@@@@@%##%%#' \
    ' =###*@@@@@@*+#@@@@#+=%@@@@**#@@@@@%###%%+' \
    ' -###+%@@@@@@*+*#%%+==*%%#*+#@@@@@@%%%%%#' \
    ' .###**%@@@@@@#*=====+===+*%@@@@@@%%%%%+' \
    '  .*##**#%@@@@@@@%%%%##%%@@@@@@@%%%%%#-' \
    '    :*#***#%@@@@@@@@@@@@@@@@@@%%%%%###' \
    '      =##****##%%@@@@@@@@@@%%%%###*#*.' \
    '       :*###########%%%%%%%##*****+:' \
    '         :=*########**********=.' \
    '               :-=+++==++++=:'
}
hs_logo_art_meta() {
  printf '%s\n' \
    'source=assets/helix-seal-512.png' \
    'source_sha256=f8be3c2a4047d6e6de932b5855649e988c93036e5138f489ff3d49093cec48b8' \
    'width=42' \
    'rows=21' \
    'ramp= .:-=+*#%@'
}
# <<< LOGO_ASCII (generated) <<<
ui_art_rows() { hs_logo_art_rows; }

# ── interactive options (CON-651) ───────────────────────────────────────────
# hs_ask VAR QUESTION DEFAULT [OPTION...] — a numbered prompt with a stated
# default. It is reached ONLY when --interactive was given AND stdin/stdout are a
# terminal (validated in hs_main before anything is touched), so it can never hang
# an automated run: a non-TTY --interactive is a hard usage error, and --yes
# answers every question with its default without reading stdin at all.
# The chosen value is written to VAR. An empty answer takes the default.
hs_ask() {
  local __var=$1 __q=$2 __def=$3; shift 3
  local -a __opts=("$@")
  local __i=1 __a= __n=${#__opts[@]}
  printf '\n  ?? %s\n' "$__q"
  for __a in "${__opts[@]}"; do
    if [ "$__a" = "$__def" ]; then printf '     %d) %s (default)\n' "$__i" "$__a"
    else printf '     %d) %s\n' "$__i" "$__a"; fi
    __i=$((__i + 1))
  done
  printf '     choice [1-%d, Enter=%s]: ' "$__n" "$__def"
  local __ans=''
  IFS= read -r __ans || __ans=''          # EOF takes the default, never hangs
  case "$__ans" in
    '') printf -v "$__var" '%s' "$__def"; return 0 ;;
  esac
  case "$__ans" in
    *[!0-9]*)
      # accept the option NAME as well as its number
      for __a in "${__opts[@]}"; do
        if [ "$__a" = "$__ans" ]; then printf -v "$__var" '%s' "$__a"; return 0; fi
      done
      printf '  !! %s is not one of the choices (1-%d); using the default %s\n' "$__ans" "$__n" "$__def" >&2
      printf -v "$__var" '%s' "$__def"; return 0 ;;
  esac
  if [ "$__ans" -ge 1 ] && [ "$__ans" -le "$__n" ]; then
    printf -v "$__var" '%s' "${__opts[$((__ans - 1))]}"; return 0
  fi
  printf '  !! %s is out of range (1-%d); using the default %s\n' "$__ans" "$__n" "$__def" >&2
  printf -v "$__var" '%s' "$__def"
}


# A URL is printed without credentials; a URL carrying a password is never used.
hs_clean_url() { printf '%s' "$1" | sed -E 's#(://)[^/@]*@#\1#; s#\?.*$#?REDACTED#'; }
hs_url_has_password() { case "$1" in *://*:*@*) return 0 ;; esac; return 1; }
# S4 (section 11.4.10): an http(s) or git:// URL may carry NO userinfo at all (a bare token@host is a credential too), any
# other scheme only a user name (ssh://git@host is normal), never user:password@; and no query string on http(s) (tokens
# travel there). A refused URL is never written to .gitmodules and never printed.
hs_url_has_userinfo() {
  local rest auth
  case "$1" in
    [Hh][Tt][Tt][Pp]://*|[Hh][Tt][Tt][Pp][Ss]://*|git://*) rest="${1#*://}"; auth="${rest%%[/?#]*}"; case "$auth" in *@*) return 0 ;; esac ;;
  esac
  hs_url_has_password "$1"
}
hs_url_has_query() { case "$1" in [Hh][Tt][Tt][Pp]://*\?*|[Hh][Tt][Tt][Pp][Ss]://*\?*) return 0 ;; esac; return 1; }
hs_url_is_local() { case "$1" in file://*|/*|./*|../*) return 0 ;; esac; return 1; }

# git with a clean, non-interactive environment (set once in hs_main)
hs_git() { git "$@"; }
# hs_to SECONDS CMD... — the ONE runner of every child process: the child runs in the background and is waited for, so a
# TERM / INT that reaches this script can be forwarded to it (hs_on_signal); `timeout` (0 = no limit) also signals its whole group.
HS_CHILD=""
hs_to() {
  local s="$1" rc=0; shift
  if command -v timeout >/dev/null 2>&1; then timeout -k 5 "$s" "$@" & else "$@" & fi
  HS_CHILD=$!
  wait "$HS_CHILD" || rc=$?
  HS_CHILD=""
  return "$rc"
}
# hs_in DIR CMD... — run CMD with DIR as the working directory WITHOUT a subshell (the signal handler must see the child)
hs_in() {
  local d="$1" rc=0; shift
  if pushd "$d" >/dev/null 2>&1; then
    "$@" || rc=$?
    popd >/dev/null 2>&1 || true
  else rc=125; fi
  return "$rc"
}
# OWN-REPOSITORY GUARD (one mechanism, review round 3 F1): every git operation on the constitution checkout goes through
# hs_subgit, which refuses (125) unless the checkout is the top level of a repository of its own. A vendored copy (a plain
# directory inside the project) would otherwise resolve to the PROJECT's repository and an update would pull the project.
hs_sub_own() {
  local d top p
  d="$(cd "$1" 2>/dev/null && pwd -P)" || return 1
  top="$(git -C "$d" rev-parse --show-toplevel 2>/dev/null)" || return 1
  p="$(cd "$top" 2>/dev/null && pwd -P)" || return 1
  [ "$p" = "$d" ]
}
HS_SUB_OWN=0; HS_SUB_ABS=""
# hs_subgit SECONDS GIT-ARGS... — git -C <constitution checkout> ..., only when the checkout is its own repository
hs_subgit() { local s="$1"; shift; [ "${HS_SUB_OWN:-0}" = 1 ] || return 125; hs_to "$s" git -C "$HS_SUB_ABS" "$@"; }
hs_sub_head_short() { if [ "${HS_SUB_OWN:-0}" = 1 ]; then hs_subgit 30 rev-parse --short HEAD 2>/dev/null || echo '?'; else echo vendored; fi; }
# hs_resolve_ref REF — the commit REF names; the remote-tracking branch of origin wins over a same-named (stale) local branch
hs_resolve_ref() {
  local r="$1" c
  c="$(hs_subgit 30 rev-parse --verify -q "refs/remotes/origin/$r^{commit}" 2>/dev/null)" && [ -n "$c" ] && { printf '%s\n' "$c"; return 0; }
  c="$(hs_subgit 30 rev-parse --verify -q "$r^{commit}" 2>/dev/null)" && [ -n "$c" ] && { printf '%s\n' "$c"; return 0; }
  return 1
}
# hs_on_remote — 0 when the checkout's HEAD is contained in a REMOTE branch (a remote-tracking ref) or in a tag the remote REALLY
# serves with the same commit (n1: a LOCAL tag is not "on a remote"; never stage a gitlink to a commit that is on no remote)
hs_on_remote() {
  local t rs lc
  [ -n "$(hs_subgit 30 branch -r --contains HEAD 2>/dev/null)" ] && return 0
  while IFS= read -r t; do
    [ -n "$t" ] || continue
    lc="$(hs_subgit 30 rev-parse --verify -q "refs/tags/$t^{commit}" 2>/dev/null)" || continue
    # the remote's own answer: the peeled line (annotated tag) wins over the plain one
    rs="$(hs_subgit 60 ls-remote --exit-code -- origin "refs/tags/$t" "refs/tags/$t^{}" </dev/null 2>/dev/null | awk '$2 ~ /\^\{\}$/ {p=$1} $2 !~ /\^\{\}$/ {q=$1} END {print (p != "" ? p : q)}')" || rs=""
    [ -n "$rs" ] && [ "$rs" = "$lc" ] && return 0
  done < <(hs_subgit 30 tag --contains HEAD 2>/dev/null | head -n 50)
  return 1
}
# hs_registered ROOT REL — 0 when ROOT/.gitmodules declares REL as a submodule path (the only case in which a gitlink may be staged:
# a gitlink with no .gitmodules entry breaks every fresh clone with "No url found for submodule path"; review round 4 I3)
hs_registered() {
  local paths=""
  [ -f "$1/.gitmodules" ] && paths="$(git config -f "$1/.gitmodules" --get-regexp '^submodule\..*\.path$' 2>/dev/null | awk '{print $2}')"
  [ -n "$paths" ] && grep -qxF -- "$2" <<<"$paths"
}
# hs_identity_refuse ABS REL WHAT — the ONE identity gate (review round 4 I1). It runs after EVERY action that puts content at the
# constitution path (initialising a declared submodule, `git submodule add`, a checkout of a ref, an update) and BEFORE any script of
# that content runs. Returns 0 when the content is the Helix Constitution; otherwise prints why and returns 1.
hs_identity_refuse() {
  hs_is_helix_const "$1" && return 0
  hs_err "the content at $2 ($3) is not the Helix Constitution (neither CLAUDE.md nor Constitution.md carries the Helix header in its first lines): none of its scripts was run"
  return 1
}
# hs_refuse_dash OPTION VALUE — a value that starts with '-' is never a URL or a ref (option injection, e.g. --upload-pack=...)
hs_refuse_dash() { case "$2" in -*) printf 'setup.sh: %s value starts with "-": refusing it (git could take it for an option)\n' "$1" >&2; return 1 ;; esac; return 0; }

# layout: is DIR a constitution checkout? (file test only: used for the mode choice and the "this is the constitution
# repository itself" refusal)
hs_is_const_dir() { [ -f "$1/Constitution.md" ] && [ -f "$1/CLAUDE.md" ]; }
# hs_dir_is_empty DIR — 0 only when DIR is PROVABLY empty: a directory (not a link) whose listing SUCCEEDS and shows no entry at all
# (hidden entries included). A listing that fails (no read permission, vanished, not a directory) proves nothing and is NOT empty. Used
# for the one case where an existing path carries no data to protect (review of scripts/setup.sh, residual 1, section 11.4.201: refusing
# an EMPTY directory was a false refusal, not a safety measure).
hs_dir_is_empty() {
  local d="$1" out="" rc=0
  [ -d "$d" ] && [ ! -L "$d" ] || return 1
  out="$(ls -A -- "$d" 2>/dev/null)" || rc=$?
  [ "$rc" -eq 0 ] || return 1
  [ -z "$out" ]
}
# IDENTITY (S3): the two files alone are not enough (a project's own Constitution.md + CLAUDE.md pass that test); the
# Helix header in the first lines of CLAUDE.md or Constitution.md is the marker. Used for every "is this OUR constitution" decision.
hs_is_helix_const() {
  hs_is_const_dir "$1" || return 1
  # each file is read SEPARATELY and only its CONTENT counts (a combined `head a b` prints `==> /path <==` headers, so a directory
  # NAMED like the constitution matched by its path); no `head | grep -q` (SIGPIPE under pipefail)
  local f hd
  for f in CLAUDE.md Constitution.md; do
    hd="$(head -n 8 -- "$1/$f" 2>/dev/null || true)"
    grep -qiE 'helix[[:space:]A-Za-z]*constitution' <<<"$hd" && return 0
  done
  return 1
}
# hs_name_is_const NAME — a path or URL LAST SEGMENT that is exactly the constitution repository name
hs_name_is_const() {
  local n="${1%/}"; n="${n%.git}"; n="${n##*[/:]}"; n="${n,,}"
  [ "$n" = constitution ] || [ "$n" = helixconstitution ]
}

# hs_find_const ROOT — sets HS_SUBREL and HS_SUBSTATE (ok | uninit | none).
# A submodule is taken for the constitution only by its PATH name or by the LAST SEGMENT of its declared URL being
# exactly the constitution repository name (never by a substring of the URL: vendor/notes from
# us-constitution-notes.git is not it), and, when it is checked out, only when it carries the identity marker.
hs_find_const() {
  local root="$1" p name url cand line
  HS_SUBREL=""; HS_SUBSTATE="none"
  for cand in submodules/constitution constitution; do
    if hs_is_helix_const "$root/$cand"; then HS_SUBREL="$cand"; HS_SUBSTATE=ok; return 0; fi
  done
  if [ -f "$root/.gitmodules" ]; then
    while IFS= read -r line; do
      name="${line%% *}"; p="${line#* }"
      [ -n "$p" ] || continue
      url="$(git config -f "$root/.gitmodules" --get "${name%.path}.url" 2>/dev/null || true)"
      hs_name_is_const "${p##*/}" || hs_name_is_const "$url" || continue
      if hs_is_helix_const "$root/$p"; then HS_SUBREL="$p"; HS_SUBSTATE=ok; return 0; fi
      # checked out but not ours (a different repository that happens to be named like it): leave it alone
      if [ -d "$root/$p" ] && [ -n "$(ls -A "$root/$p" 2>/dev/null)" ]; then continue; fi
      HS_SUBREL="$p"; HS_SUBSTATE=uninit
    done < <(git config -f "$root/.gitmodules" --get-regexp '^submodule\..*\.path$' 2>/dev/null)
    [ "$HS_SUBSTATE" = uninit ] && return 0
  fi
  return 0
}

# hs_update_sh_capable SCRIPT — 0 when SCRIPT's own --help lists every flag setup passes (S2: no guessing a flag the script rejects)
hs_update_sh_capable() {
  local out; out="$(hs_to 30 bash "$1" --help </dev/null 2>&1 || true)"
  case "$out" in *--root*) ;; *) return 1 ;; esac
  case "$out" in *--no-init*) ;; *) return 1 ;; esac
  case "$out" in *--no-hook*) ;; *) return 1 ;; esac
  return 0
}

# hs_probe URL — 0 when the URL answers `git ls-remote` within 30 s
# hs_probe URL — 0 when the URL answers `git ls-remote` within 30 s.
# Uses the SAME protocol.file.allow override the real `git submodule add` passes (see hs_sub_update),
# so a local file:// URL is not reported unreachable at the probe while the add would have allowed it
# (review finding F2, 2026-12-04).
hs_probe() { hs_to 30 git -c protocol.file.allow=always ls-remote --exit-code -- "$1" HEAD >/dev/null 2>&1 </dev/null; }

# ssh -> https retry options for nested submodules (users without ssh keys)
hs_https_opts() {
  HS_HTTPS_OPTS=(-c "url.https://github.com/.insteadOf=git@github.com:" -c "url.https://gitlab.com/.insteadOf=git@gitlab.com:")
}

# hs_sub_update ROOT PATH [PARENT_DIR] — init one submodule, ssh first, https as a fallback
hs_sub_update() {
  local parent="$1" path="$2" url fo=()
  url="$(git -C "$parent" config -f .gitmodules --get "submodule.$path.url" 2>/dev/null || true)"
  if hs_url_is_local "$url"; then fo=(-c protocol.file.allow=always); fi
  if hs_to 300 git ${fo[@]+"${fo[@]}"} -C "$parent" submodule update --init --quiet -- "$path" </dev/null >/dev/null 2>&1; then return 0; fi
  hs_https_opts
  hs_to 300 git ${fo[@]+"${fo[@]}"} "${HS_HTTPS_OPTS[@]}" -C "$parent" submodule update --init --quiet -- "$path" </dev/null >/dev/null 2>&1
}

# hs_mandatory_paths CONST_ABS WITH_TP — print the nested submodule paths to initialise, one per line.
# Source: helix-deps.yaml of the constitution (own-org entries; third_party entries only with WITH_TP=1),
# restricted to paths that .gitmodules really declares.
hs_mandatory_paths() {
  local tp="$2" yaml="$1/helix-deps.yaml" gm="$1/.gitmodules" decl name path third
  [ -f "$yaml" ] && [ -f "$gm" ] || return 0
  decl="$(git config -f "$gm" --get-regexp '^submodule\..*\.path$' 2>/dev/null | awk '{print $2}')"
  awk '
    /^deps:/ { ind=1; next }
    /^[^ #]/ { ind=0 }
    ind && /^  - name:/ { if (name != "") print name "|" path "|" third; name=$3; path=""; third="no"; next }
    ind && /^    path:/ { path=$2; next }
    ind && /^    third_party:[ ]*true/ { third="yes"; next }
    END { if (name != "") print name "|" path "|" third }
  ' "$yaml" | while IFS='|' read -r name path third; do
    [ -n "$path" ] || path="submodules/$name"
    [ "$third" = yes ] && [ "$tp" != 1 ] && continue
    grep -qxF -- "$path" <<<"$decl" || continue
    printf '%s\n' "$path"
  done
}

# hs_carrier_list SUB SUBREL — sets HS_CARRIERS (array) and HS_CARRIER_SRC. The carriers are the agent instruction files the
# constitution root declares in the optional file agent_carriers.list (one file name per line, # comments; plain *.md names only);
# when it has none, the four standard names are used (CLAUDE.md AGENTS.md QWEN.md GEMINI.md) and the run says so.
hs_carrier_list() {
  local sub="$1" f="$1/agent_carriers.list" line
  HS_CARRIERS=(); HS_CARRIER_SRC="built-in default list (the constitution declares no agent_carriers.list)"
  if [ -f "$f" ] && [ ! -L "$f" ]; then
    while IFS= read -r line || [ -n "$line" ]; do
      line="${line%%#*}"; line="${line//[[:space:]]/}"
      [ -n "$line" ] || continue
      [[ "$line" =~ ^[A-Za-z0-9][A-Za-z0-9_.-]*\.md$ ]] || { hs_warn "agent_carriers.list: ignored an invalid entry"; continue; }
      HS_CARRIERS+=("$line")
    done <"$f"
    [ "${#HS_CARRIERS[@]}" -gt 0 ] && { HS_CARRIER_SRC="${2:-constitution}/agent_carriers.list"; return 0; }
  fi
  HS_CARRIERS=(CLAUDE.md AGENTS.md QWEN.md GEMINI.md)
}

# inheritance (review round 3 F3 + round 4 I2, ONE structural rule): FILE inherits only when a pointer in it RESOLVES (pwd -P) to the
# real checkout SUB. A pointer is a line that is exactly `@<path>/NAME`, or (inside setup's own block) the line
# `> Base agent rules: <path>/NAME`; setup's own block (a BEGIN marker line followed later by the END marker line) counts only when
# a pointer INSIDE it resolves. Headings, free text, negations ("does NOT inherit ..."), a BEGIN without END, an EMPTY marker pair
# and a dangling pointer (the legacy `constitution/` layout) never count.
# FILE is looked at AS ITSELF: a symlink is never followed (S6).
# hs_ptr_resolves FILE PTR SUBP — PTR (a path as written in FILE, relative to FILE's directory) is the constitution checkout SUBP
hs_ptr_resolves() {
  local ptr="$2" dir; dir="$(dirname -- "$1")"
  [ -n "$ptr" ] || return 1
  case "$ptr" in /*) ;; *) ptr="$dir/$ptr" ;; esac
  [ -d "$ptr" ] && [ "$(cd "$ptr" 2>/dev/null && pwd -P)" = "$3" ]
}
# hs_block_range FILE — prints "BEGIN_LINE END_LINE" of the FIRST complete setup block (BEGIN marker, later END marker); 1 when none
hs_block_range() {
  LC_ALL=C awk '
    { sub(/\r$/, ""); if (NR == 1) sub(/^\357\273\277/, "") }
    !seen && index($0, "<!-- BEGIN helix-constitution-inheritance") == 1 { seen = 1; b = NR; next }
    seen && index($0, "<!-- END helix-constitution-inheritance") == 1 { print b, NR; ok = 1; exit }
    END { exit ok ? 0 : 1 }' "$1" 2>/dev/null
}
# hs_ptr_inherits FILE NAME PTR SUBP — PTR (a path as written in FILE, ending in a file name) is an inheritance pointer for carrier NAME into
# the real checkout SUBP: either `<dir>/NAME` (the thin import) or the PINNED full-text import `<dir>/carriers/full/<stem>.full.md`
# (context-efficiency WP12, R3-1: a consumer pins the full carrier so that a flip of the constitution's carriers cannot unload its
# rules; setup must neither flag, prepend nor replace it). A pin counts only when the full text really exists in the checkout.
hs_ptr_inherits() {
  local f="$1" name="$2" ptr="$3" subp="$4" stem="${2%.md}" base d1 d2
  base="${ptr##*/}"
  if [ "$base" = "$name" ]; then
    ptr="${ptr%/*}"; [ -n "$ptr" ] || return 1
    hs_ptr_resolves "$f" "$ptr" "$subp"; return $?
  fi
  [ "$base" = "$stem.full.md" ] || return 1
  d1="${ptr%/*}"; [ "${d1##*/}" = full ] || return 1
  d2="${d1%/*}"; [ "${d2##*/}" = carriers ] || return 1
  d2="${d2%/*}"; [ -n "$d2" ] || return 1
  [ -f "$subp/carriers/full/$stem.full.md" ] || return 1
  hs_ptr_resolves "$f" "$d2" "$subp"
}
hs_has_inherit() {
  local f="$1" name="$2" sub="${3:-}" esc="${2//./\\.}" line ptr subp rng b e stemesc
  stemesc="${esc%\\.md}"
  [ -L "$f" ] && return 1
  [ -f "$f" ] || return 1
  [ -n "$sub" ] || return 1
  subp="$(cd "$sub" 2>/dev/null && pwd -P)" || return 1
  # (a) a pointer line anywhere in the file: the thin import `@<path>/NAME` or the pinned import `@<path>/carriers/full/<stem>.full.md`
  while IFS= read -r line; do
    line="${line%$'\r'}"
    ptr="${line#@}"; ptr="${ptr%%[[:space:]]*}"
    hs_ptr_inherits "$f" "$name" "$ptr" "$subp" && return 0
  done < <(grep -E "^@[^[:space:]]*/(${esc}|carriers/full/${stemesc}\\.full\\.md)[[:space:]]*\$" "$f" 2>/dev/null)
  # (b) inside setup's own block: the AGENTS-style `> Base agent rules: <path>/NAME` line (a block with no resolving pointer is stale)
  rng="$(hs_block_range "$f")" || return 1
  b="${rng% *}"; e="${rng#* }"
  while IFS= read -r line; do
    line="${line%$'\r'}"
    case "$line" in '> Base agent rules: '*) ptr="${line#> Base agent rules: }"; ptr="${ptr%%[[:space:]]*}" ;; *) continue ;; esac
    hs_ptr_inherits "$f" "$name" "$ptr" "$subp" && return 0
  done < <(sed -n "${b},${e}p" "$f" 2>/dev/null)
  return 1
}
# hs_order_carriers ROOT — HS_ORDERED = the carriers, regular files first and symlinks last (a link is judged by what its target
# became, so the outcome never depends on the order the constitution lists them in; review round 3 F7)
hs_order_carriers() {
  local n; HS_ORDERED=()
  for n in "${HS_CARRIERS[@]}"; do [ -L "$1/$n" ] || HS_ORDERED+=("$n"); done
  for n in "${HS_CARRIERS[@]}"; do [ -L "$1/$n" ] && HS_ORDERED+=("$n"); done
  return 0
}
HS_MARK_BEGIN='<!-- BEGIN helix-constitution-inheritance (written by setup.sh; keep this block) -->'
HS_MARK_END='<!-- END helix-constitution-inheritance -->'
hs_block_for() { # NAME SUBREL
  case "$1" in
    AGENTS.md)
      printf '%s\n## INHERITED FROM %s/AGENTS.md\n\n> Base agent rules: %s/AGENTS.md\n\nAll rules in `%s/AGENTS.md` and `%s/Constitution.md` apply unconditionally; the project rules below extend them.\n%s\n\n' \
        "$HS_MARK_BEGIN" "$2" "$2" "$2" "$2" "$HS_MARK_END" ;;
    *)
      printf '%s\n## INHERITED FROM %s/%s\n\n@%s/%s\n\nAll rules in `%s/%s` (and the `%s/Constitution.md` it references) apply unconditionally. The project-specific rules below extend them.\n%s\n\n' \
        "$HS_MARK_BEGIN" "$2" "$1" "$2" "$1" "$2" "$1" "$2" "$HS_MARK_END" ;;
  esac
}

# hs_write_carrier ROOT SUBREL NAME — 0 ok (sets HS_CARRIER_RESULT: created | prepended | replaced | unchanged | would-change |
# symlink-ok), 1 failure (HS_CARRIER_RESULT names why). HS_SUB_ABS is the absolute constitution checkout.
# Rules: a SYMLINKED carrier is never written through and never replaced by a regular file (S6): when its target is itself a
# carrier of this project that inherits, it is SKIPPED (symlink-ok, with a warning), otherwise it FAILS. A leading UTF-8 BOM
# stays the first bytes of the file; the block goes right after it (S12). Everything after the block is the original bytes
# (mixed CRLF/LF included). Only a file setup wrote and that carries no other pending edits is staged (S8).
HS_TMPFILE=""
hs_write_carrier() {
  local root="$1" sub="$2" name="$3" f="$1/$3" tmp mode tgt c bom=0 tracked=0 dirty=0 created=0 rng sb=0 se=0 stale=0 nxt
  HS_CARRIER_NOTE=""
  if [ -L "$f" ]; then
    tgt="$(readlink -f -- "$f" 2>/dev/null || true)"
    if [ -n "$tgt" ] && [ -f "$tgt" ] && [ ! -L "$tgt" ]; then
      for c in "${HS_CARRIERS[@]}"; do
        if [ "$tgt" = "$(cd "$root" && pwd -P)/$c" ] && hs_has_inherit "$tgt" "$c" "$HS_SUB_ABS"; then
          HS_CARRIER_RESULT="symlink-ok"; HS_CARRIER_NOTE="symlink to $c, which inherits"; return 0
        fi
      done
    fi
    HS_CARRIER_RESULT="symlink"; return 1
  fi
  if hs_has_inherit "$f" "$name" "$HS_SUB_ABS"; then HS_CARRIER_RESULT="unchanged"; return 0; fi
  [ "$HS_DRY" = 1 ] && { HS_CARRIER_RESULT="would-change"; return 0; }
  git -C "$root" ls-files --error-unmatch -- "$name" >/dev/null 2>&1 && tracked=1
  [ "$tracked" = 1 ] && ! git -C "$root" diff --quiet -- "$name" 2>/dev/null && dirty=1
  tmp="$(mktemp "$root/.${name}.helix.XXXXXX")" || { HS_CARRIER_RESULT="mktemp-failed"; return 1; }
  HS_TMPFILE="$tmp"   # removed by hs_on_signal when an INT/TERM arrives before the rename (m2)
  if [ -f "$f" ]; then
    [ "$(head -c 3 -- "$f" | od -An -tx1 | tr -d ' \n')" = efbbbf ] && bom=1
    # a complete setup block that does NOT inherit (hs_has_inherit said so: its pointer dangles, or the pair is empty) is STALE:
    # it is replaced, never left behind a new one; every byte outside it is kept (head/tail work on bytes and lines, not on content)
    if rng="$(hs_block_range "$f")"; then sb="${rng% *}"; se="${rng#* }"; stale=1
      nxt="$(sed -n "$((se + 1))p" -- "$f" 2>/dev/null || true)"; { [ -z "$nxt" ] || [ "$nxt" = $'\r' ]; } && [ "$(wc -l <"$f")" -gt "$se" ] && se=$((se + 1)); fi
    { if [ "$bom" = 1 ]; then printf '\357\273\277'; fi
      hs_block_for "$name" "$sub"
      if [ "$stale" = 1 ]; then
        if [ "$sb" -gt 1 ]; then if [ "$bom" = 1 ]; then head -n $((sb - 1)) -- "$f" | tail -c +4; else head -n $((sb - 1)) -- "$f"; fi; fi
        tail -n +$((se + 1)) -- "$f"
      elif [ "$bom" = 1 ]; then tail -c +4 -- "$f"; else cat -- "$f"; fi; } >"$tmp" || { rm -f -- "${tmp:?}"; HS_CARRIER_RESULT="write-failed"; return 1; }
    mode="$(stat -c %a -- "$f" 2>/dev/null || echo 644)"
    HS_CARRIER_RESULT="prepended"; [ "$stale" = 1 ] && HS_CARRIER_RESULT="replaced"
  else
    { hs_block_for "$name" "$sub"; printf '# Project rules (%s)\n\nProject-specific rules go below; they extend the Constitution and never weaken it.\n' "$name"; } >"$tmp" \
      || { rm -f -- "${tmp:?}"; HS_CARRIER_RESULT="write-failed"; return 1; }
    mode="$(printf '%o' $(( 0666 & ~0$(umask) )))"
    HS_CARRIER_RESULT="created"; created=1
  fi
  chmod "$mode" "$tmp" && mv -f -- "$tmp" "$f" || { rm -f -- "${tmp:?}"; HS_TMPFILE=""; HS_CARRIER_RESULT="write-failed"; return 1; }
  HS_TMPFILE=""
  # stage ONLY this file, and only when staging it cannot carry along edits that are not setup's (never `git add -A`)
  if [ "$created" = 1 ] || { [ "$tracked" = 1 ] && [ "$dirty" = 0 ]; }; then git -C "$root" add -- "$name" >/dev/null 2>&1 || true
  else HS_CARRIER_NOTE="not staged: the file had changes that are not setup's (stage it yourself after reviewing: git add $name)"; fi
  return 0
}

# hs_rollback_add ROOT SUBREL GM_PRE MOD_PRE DIR_PRE PARENT_PRE — undo exactly what THIS run's `git submodule add` created (only
# called when the add succeeded and a later step of the same install failed). PROVENANCE (review round 4 C1): every step is
# conditional on this run having created the thing. The caller refuses to add over an existing path, so DIR_PRE is 0 here; if it
# is not 0 anyway (the provenance flag is wrong), NOTHING is touched and 1 is returned (fail closed: a leftover is recoverable, a
# deleted pre-existing repository is not).
hs_rollback_add() {
  local root="$1" rel="$2" gm_pre="$3" mod_pre="$4" dir_pre="$5" par_pre="$6" gd mod left
  if [ "$dir_pre" != 0 ] || [ -z "$rel" ]; then
    hs_err "rollback REFUSED: $rel existed before this run, so it is not setup's to remove; it was left exactly as it is"
    return 1
  fi
  hs_to 60 git -C "$root" submodule deinit -f -- "$rel" </dev/null >/dev/null 2>&1 || true
  hs_to 60 git -C "$root" rm -f -q -- "$rel" </dev/null >/dev/null 2>&1 || true
  if [ "$gm_pre" = 0 ]; then
    # .gitmodules was created by this run's add: remove it only when it declares nothing else
    left=""; [ -f "$root/.gitmodules" ] && left="$(git config -f "$root/.gitmodules" --get-regexp '^submodule\..*\.path$' 2>/dev/null || true)"
    if [ -z "$left" ]; then git -C "$root" rm -f -q --cached -- .gitmodules >/dev/null 2>&1 || true; rm -f -- "${root:?}/.gitmodules"; fi
  fi
  if [ "$mod_pre" = 0 ]; then
    gd="$(git -C "$root" rev-parse --absolute-git-dir 2>/dev/null || true)"; mod="$gd/modules/$rel"
    case "$mod" in /*/modules/?*) [ -d "$mod" ] && rm -rf -- "${mod:?}" ;; esac
    # empty parents git made for it (rmdir removes only an EMPTY directory)
    rmdir -- "$gd/modules/${rel%/*}" 2>/dev/null || true
    rmdir -- "$gd/modules" 2>/dev/null || true
  fi
  # the path itself: git rm removed the work tree; anything still there after that is removed only when it is exactly the directory this run made
  if [ "$rel" = submodules/constitution ] && [ -d "$root/$rel" ]; then rm -rf -- "${root:?}/submodules/constitution"; fi
  if [ "$par_pre" = 0 ]; then rmdir -- "${root:?}/submodules" 2>/dev/null || true; fi
  return 0
}
# hs_rollback_init ROOT REL MOD_PRE — undo THIS run's initialisation of a declared-but-uninitialised submodule (it was absent or an
# EMPTY directory before): deinit empties the work tree and leaves the declaration in place; the git directory this run created is removed
hs_rollback_init() {
  local root="$1" rel="$2" mod_pre="$3" gd mod
  hs_to 60 git -C "$root" submodule deinit -f -- "$rel" </dev/null >/dev/null 2>&1 || true
  if [ "$mod_pre" = 0 ]; then
    gd="$(git -C "$root" rev-parse --absolute-git-dir 2>/dev/null || true)"; mod="$gd/modules/$rel"
    case "$mod" in /*/modules/?*) [ -d "$mod" ] && rm -rf -- "${mod:?}" ;; esac
  fi
  return 0
}

# hs_cg_busy ROOT — 0 (and HS_CG_BUSY_NOTE set) when a DETACHED codegraph indexer of the real writer entry is still running for ROOT:
# a run_<id>.pids file whose run_<id>.result does not exist yet and whose indexer/supervisor pid is alive. Never signals anything.
HS_CG_BUSY_NOTE=""
hs_cg_busy() {
  local d="$1/.codegraph/index_runs" f id k pid
  HS_CG_BUSY_NOTE=""
  [ -d "$d" ] || return 1
  for f in "$d"/run_*.pids; do
    [ -f "$f" ] || continue
    id="${f##*/run_}"; id="${id%.pids}"
    [ -f "$d/run_$id.result" ] && continue
    for k in indexer supervisor; do
      pid="$(sed -n "s/^$k=//p" "$f" 2>/dev/null | head -n 1)"
      case "$pid" in ''|*[!0-9]*|0|1) continue ;; esac
      if kill -0 "$pid" 2>/dev/null; then HS_CG_BUSY_NOTE="run $id ($k pid $pid, no result file yet)"; return 0; fi
    done
  done
  return 1
}
# hs_cg_has_wait WRITER — sets HS_CG_WAIT (yes | no | unreadable) and HS_CG_WAIT_NOTE from WRITER's OWN usage text (`bash WRITER --help`),
# never from its name, version or a guess (section 11.4.99 / 11.4.201): --wait is what makes its exit code the RESULT of the run, so a
# writer that does not document the flag must not be run as if it did (review of scripts/setup.sh, residual 2a).
hs_cg_has_wait() {
  local out="" rc=0
  HS_CG_WAIT="unreadable"; HS_CG_WAIT_NOTE="its --help printed nothing"
  out="$(hs_to 60 bash "$1" --help </dev/null 2>&1)" || rc=$?
  if [ -z "$out" ]; then HS_CG_WAIT_NOTE="its --help printed nothing (exit $rc), so whether it has --wait could not be read"; return 1; fi
  case "$out" in
    *--wait*) HS_CG_WAIT="yes"; HS_CG_WAIT_NOTE="its usage lists --wait"; return 0 ;;
  esac
  HS_CG_WAIT="no"; HS_CG_WAIT_NOTE="its usage does not list --wait"; return 1
}
# HS_CG_EXIT_DOC — the writer entry's OWN documented exit codes (scripts/codegraph/codegraph_safe.sh, header block "Exit codes", read from
# that block; t62c derives the set from that source and fails when this text drifts). 0 is success and is not explained here: this is the
# text of the FAILURE message.
HS_CG_EXIT_DOC="1 indexer failed or verification failed, 2 usage error or unknown op, 3 another writer is active (live codegraph lock holder or wrapper flock), 4 stale lock present and not reaped (re-run with --reap-dead-lock), 5 safe runner unavailable, 6 host preflight refused, 7 stall, 8 disk tripwire"
# hs_run_codegraph LABEL TIMEOUT ROOT CG_SAFE OP — the writer entry is run with --wait, so its exit code is the RESULT of the run
# (the real entry runs a bulk init/index/sync DETACHED and exits 0 at once without --wait; its run_<id>.result file, exits 1/5/7/8,
# is what says whether indexing worked). Nothing says "finished" unless the writer itself reported success: its usage is probed first,
# and a writer whose usage has no --wait is run WITHOUT that flag and is never reported as finished (the run it detaches is unobservable).
# A timeout abandons the WAIT, not the detached indexer: that is said, and the run is left to finish on its own (never signalled here).
hs_run_codegraph() {
  local label="$1" to="$2" root="$3" cg="$4" op="$5" rc=0
  hs_cg_has_wait "$cg" || true
  if [ "$HS_CG_WAIT" = no ]; then
    # an older writer: --wait is not passed (it would be an unknown option there), and its exit 0 only says "started", never "finished"
    hs_say "  running: bash $cg --project $root $op   (its usage does not list --wait: the run is detached and will not be waited for)"
    hs_to "$to" bash "$cg" --project "$root" "$op" </dev/null || rc=$?
    if [ "$rc" -eq 0 ]; then hs_warn "$label: $HS_CG_WAIT_NOTE, so this writer started the run detached and exited at once: the run itself was NOT observed and its result is NOT verified (see $root/.codegraph/index_runs/); not claimed finished"
    else hs_warn "$label failed (writer entry exit $rc: $HS_CG_EXIT_DOC); the project is still set up; re-run it by hand: bash $cg --project $root $op"; fi
    return 0
  fi
  [ "$HS_CG_WAIT" = unreadable ] && hs_say "  note: $HS_CG_WAIT_NOTE; --wait is passed (the pre-existing behaviour) and its exit code is read"
  hs_say "  running: bash $cg --project $root --wait $op"
  hs_to "$to" bash "$cg" --project "$root" --wait "$op" </dev/null || rc=$?
  if [ "$rc" -eq 0 ]; then hs_ok "$label finished (the writer entry waited for the run and reported success)"
  elif [ "$rc" -eq 124 ] || [ "$rc" -eq 137 ]; then
    hs_warn "$label: gave up WAITING after ${to}s (--index-timeout); a detached bulk indexer may still be running and its result was NOT verified (see $root/.codegraph/index_runs/); not claimed finished"
  else hs_warn "$label failed (writer entry exit $rc: $HS_CG_EXIT_DOC); the project is still set up; re-run it by hand: bash $cg --project $root --wait $op"; fi
  return 0
}

# hs_run_index NAME TIMEOUT CMD... — run one indexing command; failure is a warning
hs_run_index() {
  local label="$1" to="$2"; shift 2
  local rc=0
  hs_say "  running: $*"
  hs_to "$to" "$@" </dev/null || rc=$?
  if [ "$rc" -eq 0 ]; then hs_ok "$label finished"; else hs_warn "$label failed (exit $rc); the project is still set up; re-run it by hand: $*"; fi
}

hs_on_signal() {
  local c="${HS_CHILD:-}"
  trap '' INT TERM
  # forward the signal to the running child (only a plain pid greater than 1: never kill 0 / 1 / -1, section 11.4.263)
  case "$c" in ''|*[!0-9]*|0|1) ;; *) kill -TERM "$c" 2>/dev/null || true; wait "$c" 2>/dev/null || true ;; esac
  # the one temp file hs_write_carrier may be holding (a file setup itself made in the project root; nothing else is removed)
  case "${HS_TMPFILE:-}" in ?*/.*.helix.??????) rm -f -- "${HS_TMPFILE:?}" ;; esac
  printf '\nsetup.sh: interrupted; nothing was rolled back (re-run is safe and idempotent)\n' >&2; exit "$1"
}

# >>> SD_PDFTOTEXT_PROBE v2 (byte-identical in every copy: scripts/lib/setup_dependencies.sh, scripts/post_update_hook.sh,
# scripts/setup.sh, scripts/install_constitution.sh; tests/deps/test_pdftotext_setup_dependency.sh compares their sha256)
# sd_pdftotext_usable: exit 0 only when `pdftotext` is an executable regular file on PATH that EXTRACTS a per-run random
# token from a tiny embedded PDF within SD_PROBE_TIMEOUT seconds (positive number, default 10). Nothing else counts: a stub
# that prints nothing, prints another text, exits non-zero, crashes, hangs, or only answers `-v` is absent (§11.4.201(11),
# §11.4.289). Exit 1 = the tool is absent/unusable; exit 2 = the CHECK could not run (invalid SD_PROBE_TIMEOUT, no usable
# temporary directory; the cause is in SD_PROBE_WHY), which is a problem of the host environment, never of the tool.
# Only its own temporary directory is written (and removed on every path). A timeout kills the probe's own child and, on the
# no-`timeout` branch, the child's whole process group (never a group id <= 1).
sd_pdftotext_usable() {
    local pt tmp tok body pdf o rc=0 t="${SD_PROBE_TIMEOUT:-10}" tm lim pid w
    SD_PROBE_WHY=""
    pt="$(type -P -- pdftotext 2>/dev/null)" || return 1
    { [ -n "$pt" ] && [ -f "$pt" ] && [ -x "$pt" ]; } || return 1
    case "$t" in ''|*[!0-9.]*|*.*.*|.|*.) lim="" ;; *) lim="$(awk -v t="$t" 'BEGIN { if (t + 0 > 0) printf "%d", t * 5 + 0.999 }' 2>/dev/null)" ;; esac
    if [ -z "$lim" ] || [ "$lim" -lt 1 ] 2>/dev/null; then
        SD_PROBE_WHY="SD_PROBE_TIMEOUT='$t' is not a positive number of seconds (0 would disable the time bound)"; return 2
    fi
    tmp="$(mktemp -d "${TMPDIR:-/tmp}/sdprobe.XXXXXX" 2>/dev/null)" && [ -d "$tmp" ] \
        || { SD_PROBE_WHY="cannot create a temporary directory under '${TMPDIR:-/tmp}' (TMPDIR missing or not writable)"; return 2; }
    tok="HLX${RANDOM}${RANDOM}${RANDOM}X$$"
    body="BT /F1 12 Tf 72 700 Td ($tok) Tj ET"
    pdf="$tmp/p.pdf"; o="$tmp/o.txt"
    printf '%%PDF-1.4\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj\n2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj\n3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 612 792]/Contents 4 0 R/Resources<</Font<</F1 5 0 R>>>>>>endobj\n4 0 obj<</Length %d>>stream\n%s\nendstream\nendobj\n5 0 obj<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>endobj\ntrailer<</Root 1 0 R/Size 6>>\n%%%%EOF\n' "${#body}" "$body" > "$pdf" 2>/dev/null \
        || { SD_PROBE_WHY="cannot write the test PDF under '$tmp'"; rm -f -- "${pdf:?}" 2>/dev/null; rmdir -- "${tmp:?}" 2>/dev/null; return 2; }
    if [ "$rc" = 0 ]; then
        tm="$(type -P -- timeout 2>/dev/null)" || tm="$(type -P -- gtimeout 2>/dev/null)" || tm=""
        if [ -n "$tm" ]; then
            { "$tm" -k 1 "$t" "$pt" -q "$pdf" - >"$o" 2>/dev/null </dev/null; } 2>/dev/null || rc=$?
        else
            # no timeout/gtimeout: poll in a job-control subshell so the child leads its own process group
            ( set -m; "$pt" -q "$pdf" - >"$o" 2>/dev/null </dev/null & pid=$!
              w=0; while kill -0 "$pid" 2>/dev/null && [ "$w" -lt "$lim" ]; do sleep 0.2; w=$((w + 1)); done
              if kill -0 "$pid" 2>/dev/null; then
                  if [ "$pid" -gt 1 ]; then kill -9 -- "-$pid" 2>/dev/null || kill -9 "$pid" 2>/dev/null; fi
                  wait "$pid" 2>/dev/null; exit 124
              fi
              wait "$pid"; w=$?; exit "$w" ) 2>/dev/null || rc=$?
        fi
    fi
    if [ "$rc" = 0 ]; then grep -qF -- "$tok" "$o" 2>/dev/null || rc=1; fi
    rm -f -- "${pdf:?}" "${o:?}" 2>/dev/null; rmdir -- "${tmp:?}" 2>/dev/null
    [ "$rc" = 0 ]
}
# <<< SD_PDFTOTEXT_PROBE v2

hs_main() {
  [ "${1:-}" = "$HS_SENTINEL" ] || { printf 'setup.sh: refusing to run without the entry sentinel (truncated or misused script); nothing was done\n' >&2; return 64; }
  shift
  local DIR="" REF="" SSH=0 INDEX=1 FORCE_UPD=0 INIT_GIT=0 SKIP_HOOKS=0 SKIP_NESTED=0 NOT_CONST=0 WITH_TP=0 IDX_TO=0 INSECURE=0
  # CON-651 wizard presentation + interaction flags
  local BANNER_MODE="auto" JSON_MODE=0 LOG_FILE="" INTERACTIVE=0 SCOPE="project" EXT_MODE="" DO_INDEX="" TOKEN_EFFICIENCY="${TOKEN_EFFICIENCY:-}" IDX_ANSWER=""
  local -a URLS=()
  HS_DRY=0; HS_COLOR=1; HS_N=0; HS_TOTAL=8; HS_WARNINGS=0; HS_WARN_LIST=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --dir|--project-root) [ $# -ge 2 ] && [ -n "$2" ] || { printf 'setup.sh: %s needs a value\n' "$1" >&2; return 2; }; DIR="$2"; shift ;;
      --dir=*|--project-root=*) DIR="${1#*=}"; [ -n "$DIR" ] || { printf 'setup.sh: %s needs a value\n' "${1%%=*}" >&2; return 2; } ;;
      --ref) [ $# -ge 2 ] && [ -n "$2" ] || { printf 'setup.sh: --ref needs a value\n' >&2; return 2; }; hs_refuse_dash --ref "$2" || return 2; REF="$2"; shift ;;
      --ref=*) REF="${1#--ref=}"; [ -n "$REF" ] || { printf 'setup.sh: --ref needs a value\n' >&2; return 2; }; hs_refuse_dash --ref "$REF" || return 2 ;;
      --repo-url) [ $# -ge 2 ] && [ -n "$2" ] || { printf 'setup.sh: --repo-url needs a value\n' >&2; return 2; }; hs_refuse_dash --repo-url "$2" || return 2; URLS+=("$2"); shift ;;
      --repo-url=*) RU="${1#--repo-url=}"; [ -n "$RU" ] || { printf 'setup.sh: --repo-url needs a value\n' >&2; return 2; }; hs_refuse_dash --repo-url "$RU" || return 2; URLS+=("$RU") ;;
      --index-timeout) [ $# -ge 2 ] || { printf 'setup.sh: --index-timeout needs a value\n' >&2; return 2; }; IDX_TO="$2"; shift ;;
      --index-timeout=*) IDX_TO="${1#--index-timeout=}" ;;
      --ssh) SSH=1 ;;
      --allow-insecure-url) INSECURE=1 ;;
      --init-git) INIT_GIT=1 ;;
      --force-update) FORCE_UPD=1 ;;
      --skip-hooks) SKIP_HOOKS=1 ;;
      --skip-nested) SKIP_NESTED=1 ;;
      --with-third-party) WITH_TP=1 ;;
      --no-index) INDEX=0 ;;
      --not-constitution-repo) NOT_CONST=1 ;;
      --dry-run) HS_DRY=1 ;;
      --yes|-y|--non-interactive) ;;
      --no-color) HS_COLOR=0 ;;
      --color) [ $# -ge 2 ] && [ -n "$2" ] || { printf 'setup.sh: --color needs a value (auto|always|never)\n' >&2; return 2; }; WU_COLOR="$2"; WU_COLOR_EXPLICIT="$2"; shift ;;
      --color=*) WU_COLOR="${1#*=}"; WU_COLOR_EXPLICIT="$WU_COLOR"; case "$WU_COLOR" in auto|always|never) ;; *) printf 'setup.sh: --color must be auto, always or never\n' >&2; return 2 ;; esac ;;
      --no-banner) BANNER_MODE=never ;;
      --banner) [ $# -ge 2 ] && [ -n "$2" ] || { printf 'setup.sh: --banner needs a value (auto|always|never)\n' >&2; return 2; }; BANNER_MODE="$2"; shift ;;
      --banner=*) BANNER_MODE="${1#*=}" ;;
      --json) JSON_MODE=1 ;;
      --log-file) [ $# -ge 2 ] && [ -n "$2" ] || { printf 'setup.sh: --log-file needs a value\n' >&2; return 2; }; LOG_FILE="$2"; shift ;;
      --log-file=*) LOG_FILE="${1#*=}"; [ -n "$LOG_FILE" ] || { printf 'setup.sh: --log-file needs a value\n' >&2; return 2; } ;;
      --interactive) INTERACTIVE=1 ;;
      --scope) [ $# -ge 2 ] && [ -n "$2" ] || { printf 'setup.sh: --scope needs a value (project|user)\n' >&2; return 2; }; SCOPE="$2"; shift ;;
      --scope=*) SCOPE="${1#*=}" ;;
      --agent-extensions) [ $# -ge 2 ] && [ -n "$2" ] || { printf 'setup.sh: --agent-extensions needs a value (apply|dry-run|off)\n' >&2; return 2; }; EXT_MODE="$2"; shift ;;
      --agent-extensions=*) EXT_MODE="${1#*=}" ;;
      --index) DO_INDEX=1 ;;
      --token-efficiency|--with-token-efficiency) TOKEN_EFFICIENCY=yes ;;
      --no-token-efficiency) TOKEN_EFFICIENCY=no ;;
      --bootstrap) ;;
      --version) printf 'setup.sh bootstrap %s\n' "$HS_VERSION"; return 0 ;;
      -h|--help) hs_help; return 0 ;;
      --) shift; break ;;
      *) printf 'setup.sh: unknown argument: %s (see --help)\n' "$1" >&2; return 2 ;;
    esac
    shift
  done
  case "$IDX_TO" in ''|*[!0-9]*) printf 'setup.sh: --index-timeout must be a non-negative integer (seconds)\n' >&2; return 2 ;; esac
  # ── wizard presentation/interaction wiring (CON-651) ──────────────────────
  case "$BANNER_MODE" in auto|always|never) ;; *) printf 'setup.sh: --banner must be auto, always or never\n' >&2; return 2 ;; esac
  case "$SCOPE" in project|user) ;; *) printf 'setup.sh: --scope must be project or user\n' >&2; return 2 ;; esac
  if [ -n "$EXT_MODE" ]; then
    case "$EXT_MODE" in apply|dry-run|off) ;; *) printf 'setup.sh: --agent-extensions must be apply, dry-run or off\n' >&2; return 2 ;; esac
    AGENT_EXTENSIONS="$EXT_MODE"
  fi
  [ "${DO_INDEX:-}" = 1 ] && INDEX=1
  WU_PROJECT="Helix Constitution"
  hs_color_init
  WU_BANNER="$BANNER_MODE"
  WU_JSON="$JSON_MODE"
  WU_LOG="$LOG_FILE"
  # Greet first, then ask: the banner introduces the wizard, and the operator
  # should see who is asking before answering anything.
  ui_banner "install / update wizard"
  # A log file is opened fresh for the run: the operator asked for THIS run's
  # transcript, and appending to a previous one would mix two runs together.
  if [ -n "$LOG_FILE" ]; then : >"$LOG_FILE" 2>/dev/null || { printf 'setup.sh: cannot write --log-file %s\n' "$LOG_FILE" >&2; return 2; }; fi
  # --interactive asks the operator a few questions before changing anything. It
  # needs a real terminal: without one it is a HARD ERROR, never a hang and never a
  # silent "yes to everything" (a consent decision taken by a fallback is not a
  # consent decision).
  if [ "$INTERACTIVE" = 1 ]; then
    if [ -t 0 ] && [ -t 1 ]; then :
    else printf 'setup.sh: --interactive needs a terminal on stdin and stdout; use --yes for unattended defaults\n' >&2; return 2; fi
    # Four decisions are genuinely the operator's. Each is stated with its default,
    # each is skippable, and every one of them has an equivalent flag so an
    # automated run never needs a TTY:
    #   scope            -> --scope project|user
    #   agent wiring     -> --agent-extensions apply|dry-run|off
    #   token-efficiency -> --token-efficiency / --no-token-efficiency
    #   indexing         -> --index / --no-index
    hs_ask SCOPE "Which scope should the agent extensions be wired into?" "project" project user
    hs_ask AGENT_EXTENSIONS "How should the agent extensions be wired?" "apply" apply dry-run off
    hs_ask TOKEN_EFFICIENCY "Wire the token-efficiency stack for this project?" "yes" yes no
    hs_ask IDX_ANSWER "Index CodeGraph / Lumen now? (indexing can be slow)" "yes" yes no
    [ "$IDX_ANSWER" = yes ] && INDEX=1 || INDEX=0
  fi
  trap 'hs_on_signal 130' INT
  trap 'hs_on_signal 143' TERM

  # what the caller'"'"'s environment hands down never chooses the repository we write to
  local v
  for v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX CONST_DIR PROJECT_ROOT HELIX_SETUP_INTERNAL_MODE; do unset "$v"; done
  export GIT_TERMINAL_PROMPT=0
  export GIT_SSH_COMMAND="ssh -o BatchMode=yes -o ConnectTimeout=10"

  hs_say "${C_B}Helix Constitution — setup${C_N} (bootstrap $HS_VERSION)$([ "$HS_DRY" = 1 ] && printf ' — DRY RUN, nothing will be changed')"

  # ── 1. preflight ───────────────────────────────────────────────────────
  hs_step "Preflight"
  command -v git >/dev/null 2>&1 || { hs_err "git is required and was not found on PATH"; return 3; }
  # Setup dependency (recorded operator decision 2026-12-18: hard dependency, error on pull): poppler's pdftotext.
  # INLINE on purpose: the constitution (and so scripts/lib/setup_dependencies.sh) is not on disk yet, and this must stop
  # BEFORE anything is written (no .gitmodules, no clone, no carriers, no staging). Same content-verified probe as the
  # library (sd_pdftotext_usable, byte-identical block above hs_main), same declared modes
  # (CONSTITUTION_RULES_SWEEP=rules-only|off are not checked: this implementation's reading, see post_update_hook.sh), same six install lines. Exit 1.
  case "${CONSTITUTION_RULES_SWEEP:-full}" in
    rules-only|off) ;;
    *)
      local prc=0
      sd_pdftotext_usable || prc=$?
      if [ "$prc" = 2 ]; then
        hs_err "the setup dependency check for 'pdftotext' (poppler) could not run: ${SD_PROBE_WHY:-unknown cause}. Nothing was written."
        hs_err "  This is a problem of this host's environment, not of the tool: fix it and re-run."
        return 1
      fi
      if [ "$prc" != 0 ]; then
        hs_err "'pdftotext' (poppler) is a setup dependency of the constitution and was not found on PATH, or it did not extract text from a test PDF. Nothing was written."
        hs_err "  The document-export validation (§11.4.168) reads PDF exports with it. Install the package that provides it, then re-run:"
        hs_err "  Debian / Ubuntu : sudo apt-get install poppler-utils"
        hs_err "  Fedora / RHEL   : sudo dnf install poppler-utils"
        hs_err "  Arch            : sudo pacman -S poppler"
        hs_err "  openSUSE        : sudo zypper install poppler-tools"
        hs_err "  Alpine          : sudo apk add poppler-utils"
        hs_err "  macOS (Homebrew): brew install poppler"
        return 1
      fi ;;
  esac
  [ -n "$DIR" ] || DIR="$PWD"
  [ -d "$DIR" ] || { hs_err "directory does not exist: $DIR"; return 2; }
  local ROOT
  if ! ROOT="$(git -C "$DIR" rev-parse --show-toplevel 2>/dev/null)"; then
    if [ "$INIT_GIT" = 1 ]; then
      if [ "$HS_DRY" = 1 ]; then hs_plan "git init $DIR"; ROOT="$(cd "$DIR" && pwd)"
      else
        git -C "$DIR" init -q || { hs_err "git init failed in $DIR"; return 1; }
        ROOT="$(git -C "$DIR" rev-parse --show-toplevel)" || return 1
        hs_ok "initialised a new git repository in $ROOT"
      fi
    else
      hs_err "$DIR is not inside a git repository. Nothing was changed."
      hs_err "  Run it inside your project, or pass --init-git to let setup run 'git init' here."
      return 3
    fi
  fi
  if [ "$NOT_CONST" != 1 ] && hs_is_const_dir "$ROOT" && [ -f "$ROOT/scripts/post_update_hook.sh" ]; then
    hs_err "$ROOT looks like the Constitution repository itself (Constitution.md, CLAUDE.md, scripts/post_update_hook.sh)."
    hs_err "  Run setup from the project that should USE it. If this project only has its own Constitution.md, pass --not-constitution-repo."
    return 3
  fi
  hs_ok "project root: $ROOT"

  # ── 2. locate or install the constitution ──────────────────────────────
  hs_step "Constitution submodule"
  local SUBREL SUB ADDED=0 OFFLINE=0 used_url="" HS_EMPTY_SUBPATH=0
  hs_find_const "$ROOT"
  SUBREL="$HS_SUBREL"
  case "$HS_SUBSTATE" in
    ok) hs_ok "constitution already present at $SUBREL" ;;
    uninit)
      hs_warn "$SUBREL is declared in .gitmodules but not checked out"
      if [ "$HS_DRY" = 1 ]; then hs_plan "git submodule update --init -- $SUBREL"
      else
        local mod_pre_i=0 gdi; gdi="$(git -C "$ROOT" rev-parse --absolute-git-dir 2>/dev/null || true)"; [ -e "$gdi/modules/$SUBREL" ] && mod_pre_i=1
        if hs_sub_update "$ROOT" "$SUBREL"; then
          # I1: what git just checked out is judged BEFORE anything of it runs; a foreign repository declared under this name is undone
          if hs_identity_refuse "$ROOT/$SUBREL" "$SUBREL" "initialised from its .gitmodules URL"; then hs_ok "initialised $SUBREL"
          else hs_rollback_init "$ROOT" "$SUBREL" "$mod_pre_i"; hs_err "the initialisation was undone (the work tree setup filled was emptied again); the declaration in .gitmodules was left alone; nothing else was done"; return 3; fi
        else hs_err "could not initialise $SUBREL (network or access problem); nothing else was changed"; return 1; fi
      fi ;;
    none)
      SUBREL="submodules/constitution"
      # C1: `git submodule add` onto an existing path ADOPTS it ("Adding existing repo at ... to the index", nothing cloned), and a later
      # rollback would then delete data setup never created. So setup never adds over anything: ADDED=1 means THIS run cloned it.
      if [ -L "$ROOT/$SUBREL" ] || { [ -e "$ROOT/$SUBREL" ] && ! hs_dir_is_empty "$ROOT/$SUBREL"; }; then
        hs_err "$SUBREL already exists in the project and is not the Helix Constitution: setup will not add a submodule over it and did not touch it; nothing was changed"
        hs_err "  Move or rename it, or install the constitution first with: git submodule add <url> <another path> (setup finds it at any path)"
        hs_err "  (a PROVABLY EMPTY directory is not such a path: it holds no entry at all, and setup uses it for the submodule)"
        return 3
      fi
      # a directory that exists but holds no entry at all (hidden ones included) carries no data to protect, and `git submodule add`
      # refuses such a path ("already exists and is not a valid git repo", measured); it is therefore removed with rmdir -- which cannot
      # delete anything but an EMPTY directory -- and the add uses the path. Anything inside it kept the refusal above, untouched.
      [ -e "$ROOT/$SUBREL" ] && HS_EMPTY_SUBPATH=1
      if [ "$HS_EMPTY_SUBPATH" = 1 ] && [ "$HS_DRY" = 1 ]; then hs_say "  $SUBREL exists as an EMPTY directory: it would be removed with rmdir and used for the submodule"; fi
      local -a cand=() ; local line k u
      if [ "${#URLS[@]}" -gt 0 ]; then
        for u in "${URLS[@]}"; do
          case "$u" in http://*|git://*) [ "$INSECURE" = 1 ] || { hs_err "refusing insecure URL $(hs_clean_url "$u") (use --allow-insecure-url)"; return 2; } ;; esac
          hs_url_has_userinfo "$u" && { hs_err "refusing a URL that carries credentials (user information before the host): $(hs_clean_url "$u"); use ssh keys or a credential helper"; return 2; }
          hs_url_has_query "$u" && { hs_err "refusing an http(s) URL with a query string (tokens travel there): $(hs_clean_url "$u")"; return 2; }
          if hs_url_is_local "$u" && [ "${u#file://}" = "$u" ]; then
            case "$u" in /*) ;; *) u="$(cd "$(dirname "$u")" 2>/dev/null && pwd)/$(basename "$u")" ;; esac
          fi
          cand+=("$u")
        done
      else
        while IFS='|' read -r k u line; do
          if [ "$SSH" = 1 ]; then cand+=("$line"); else cand+=("$u"); fi
        done < <(hs_upstream_table)
      fi
      if [ "$HS_DRY" = 1 ]; then
        hs_plan "git submodule add -- <first reachable of ${#cand[@]} URL(s)> $SUBREL"
        for u in "${cand[@]}"; do hs_say "      candidate: $(hs_clean_url "$u")"; done
        # dry-run cannot inspect an install that does not exist: the remaining steps are described only
        HS_DRY_NOINSTALL=1
      else
        for u in "${cand[@]}"; do
          if hs_probe "$u"; then used_url="$u"; break; fi
          hs_warn "not reachable: $(hs_clean_url "$u")"
        done
        if [ -z "$used_url" ]; then
          hs_err "no upstream answered (tried ${#cand[@]}). Nothing was changed. Check the network, or pass --repo-url <url>."
          return 1
        fi
        local -a fo=(); hs_url_is_local "$used_url" && fo=(-c protocol.file.allow=always)
        # the empty directory (when that is what is there) goes before anything is measured or added: rmdir removes ONLY an empty
        # directory, so a directory that gained an entry since the guard above makes it fail and the add is refused, nothing touched
        if [ "$HS_EMPTY_SUBPATH" = 1 ]; then
          if rmdir -- "$ROOT/$SUBREL" 2>/dev/null; then
            hs_say "  removed the empty $SUBREL (rmdir: it held no entry at all) so the submodule can use that path"
          else
            hs_err "$SUBREL is no longer provably empty (rmdir refused it): setup will not add a submodule over it; nothing was touched"
            return 3
          fi
        fi
        # what exists BEFORE the add: a failed install removes only what this run created (hs_rollback_add)
        local gm_pre=0 mod_pre=0 dir_pre=0 par_pre=0 gdir
        [ -e "$ROOT/.gitmodules" ] && gm_pre=1
        [ -e "$ROOT/$SUBREL" ] && dir_pre=1
        [ -e "$ROOT/submodules" ] && par_pre=1
        gdir="$(git -C "$ROOT" rev-parse --absolute-git-dir 2>/dev/null || true)"; [ -e "$gdir/modules/$SUBREL" ] && mod_pre=1
        hs_say "  adding the submodule from $(hs_clean_url "$used_url")"
        if ! hs_to 900 git ${fo[@]+"${fo[@]}"} -C "$ROOT" submodule add --quiet -- "$used_url" "$SUBREL" </dev/null; then
          # m4: whatever this run's failed add left (the work tree, an empty submodules/, a git directory under .git/modules) was created by
          # this run - the path did not exist before (refused above) - and is removed with the same provenance-conditional rollback
          if hs_rollback_add "$ROOT" "$SUBREL" "$gm_pre" "$mod_pre" "$dir_pre" "$par_pre"; then hs_err "git submodule add failed; what this run had created was removed, so a retry starts clean"
          else hs_err "git submodule add failed; the rollback was refused (see above), inspect 'git status' and .gitmodules before re-running"; fi
          return 1
        fi
        ADDED=1
        SUB="$ROOT/$SUBREL"; HS_SUB_ABS="$SUB"; HS_SUB_OWN=0; hs_sub_own "$SUB" && HS_SUB_OWN=1
        hs_ok "added $SUBREL"
        # I1: a repository that is not the Helix Constitution (a mistyped or hostile --repo-url) is undone before any of its scripts can run
        if ! hs_identity_refuse "$SUB" "$SUBREL" "cloned from $(hs_clean_url "$used_url")"; then
          if hs_rollback_add "$ROOT" "$SUBREL" "$gm_pre" "$mod_pre" "$dir_pre" "$par_pre"; then hs_err "the install was undone (only what this run added was removed); nothing else was done"; fi
          return 3
        fi
        if [ -z "$REF" ]; then hs_ok "installed the upstream default-branch (main) tip $(hs_sub_head_short); install_constitution.sh installs the newest release TAG by default; pass --ref <tag> to match it"; fi
        if [ -n "$REF" ]; then
          local rcommit=""
          hs_subgit 120 fetch --quiet --tags origin </dev/null >/dev/null 2>&1 || true
          if rcommit="$(hs_resolve_ref "$REF")" && [ -n "$rcommit" ] && hs_subgit 60 checkout --quiet --detach "$rcommit" </dev/null >/dev/null 2>&1; then
            if ! hs_identity_refuse "$SUB" "$SUBREL" "at ref $REF"; then
              if hs_rollback_add "$ROOT" "$SUBREL" "$gm_pre" "$mod_pre" "$dir_pre" "$par_pre"; then hs_err "the install was undone (only what this run added was removed); nothing else was done"; fi
              return 3
            fi
            git -C "$ROOT" add -- "$SUBREL" >/dev/null 2>&1 || true
            hs_ok "checked out $REF"
          else
            if hs_rollback_add "$ROOT" "$SUBREL" "$gm_pre" "$mod_pre" "$dir_pre" "$par_pre"; then
              hs_err "ref '$REF' does not exist in the constitution; nothing was installed (the half-added submodule entry this run made was removed, so a retry starts clean)"
            else hs_err "ref '$REF' does not exist in the constitution; the rollback was refused (see above)"; fi
            return 1
          fi
        fi
      fi ;;
  esac
  SUB="$ROOT/$SUBREL"
  HS_SUB_ABS="$SUB"
  HS_SUB_OWN=0; hs_sub_own "$SUB" && HS_SUB_OWN=1
  hs_carrier_list "$SUB" "$SUBREL"

  if [ "${HS_DRY_NOINSTALL:-0}" = 1 ]; then
    hs_say ""
    hs_say "Dry run complete: after the install the remaining steps would be: nested submodules, hook wiring,"
    hs_say "carrier files (CLAUDE.md AGENTS.md QWEN.md GEMINI.md), verification, then codegraph/lumen indexing. Nothing was changed."
    return 0
  fi

  # ── 3. update ──────────────────────────────────────────────────────────
  hs_step "Update check"
  local UPDATE_FAILED=0 behind=0 target="" ustate="unknown"
  if [ "$ADDED" = 1 ]; then
    hs_ok "freshly installed: already the latest"
  elif [ "$HS_SUB_OWN" != 1 ]; then
    # F1: a plain directory inside the project is NOT a repository of its own; git run on it would resolve to the PROJECT's repository
    hs_say "  $SUBREL is a vendored copy (a plain directory with no git repository of its own): it is not changed through git and no git command was run on it; re-vendor it, or install it as a submodule, to update it"
    [ -z "$REF" ] || hs_warn "--ref $REF was not applied: a vendored copy cannot be moved to a ref"
    [ "$FORCE_UPD" != 1 ] || hs_warn "--force-update does not apply to a vendored copy"
  elif [ "$HS_DRY" = 1 ]; then
    hs_plan "fetch, compare with the upstream and update (fast-forward only) when behind"
  else
    if hs_subgit 120 fetch --quiet --tags </dev/null >/dev/null 2>&1; then
      if [ -n "$REF" ]; then target="$(hs_resolve_ref "$REF" || true)"
      else target="$(hs_subgit 30 rev-parse --verify -q origin/HEAD 2>/dev/null || hs_subgit 30 rev-parse --verify -q origin/main 2>/dev/null || hs_subgit 30 rev-parse --verify -q origin/master 2>/dev/null || true)"; fi
      local head; head="$(hs_subgit 30 rev-parse HEAD 2>/dev/null || true)"
      if [ -z "$target" ]; then
        hs_warn "could not determine the upstream target${REF:+ for $REF}; update skipped"
      elif [ "$head" = "$target" ]; then ustate=uptodate; hs_ok "up to date ($(hs_sub_head_short))"
      elif hs_subgit 30 merge-base --is-ancestor "$head" "$target" >/dev/null 2>&1; then ustate=behind; behind=1
        hs_say "  behind the latest upstream: $(hs_sub_head_short) -> $(hs_subgit 30 rev-parse --short "$target" 2>/dev/null || echo '?')"
      elif hs_subgit 30 merge-base --is-ancestor "$target" "$head" >/dev/null 2>&1; then ustate=ahead; hs_ok "checkout is ahead of the upstream target; not touched"
      else ustate=diverged; hs_warn "checkout and upstream have diverged; not touched (resolve by hand, never forced)"; fi
      # F6: --force-update re-runs the update on an UP-TO-DATE checkout only; it never overrides the ahead / diverged / unknown guards
      if [ "$FORCE_UPD" = 1 ] && [ "$ustate" != uptodate ] && [ "$ustate" != behind ]; then
        hs_warn "--force-update does not override the ahead / diverged / unknown-target guards (state: $ustate): no update was run"
      fi
    else
      OFFLINE=1
      hs_warn "OFFLINE: the upstream could not be reached; verifying the installed copy only"
    fi
    if [ "$OFFLINE" = 0 ] && { [ "$ustate" = behind ] || { [ "$FORCE_UPD" = 1 ] && [ "$ustate" = uptodate ]; }; }; then
      local urc=99 us="$SUB/scripts/update.sh" uc="$SUB/scripts/update_constitution.sh" how="" reached=0
      # (1) scripts/update.sh: REBASES local commits onto the upstream (not fast-forward only). It cannot target a --ref, and it is
      # used only when its own --help lists the flags used here (S2); it moves the checkout to the upstream branch tip. It never runs on
      # an ahead or diverged checkout (that state never reaches this point), so there are no local commits to rebase.
      if [ -z "$REF" ] && [ -f "$us" ] && hs_update_sh_capable "$us"; then
        how="scripts/update.sh"
        hs_say "  updating with scripts/update.sh --root $SUBREL"
        urc=0; hs_to 900 bash "$us" --root "$SUB" --no-init --no-hook </dev/null || urc=$?
        if [ "$urc" = 2 ]; then hs_warn "scripts/update.sh rejected the arguments (exit 2); falling back"; urc=99; fi
      fi
      # (2) update_constitution.sh with the EXPLICIT target (its own default is the newest release tag, which is not what was measured).
      # --no-hook on BOTH paths: setup runs the constitution hook installer itself, later, and judges it (F11).
      if [ "$urc" = 99 ] && [ -f "$uc" ]; then
        how="scripts/update_constitution.sh"
        hs_say "  updating with scripts/update_constitution.sh${target:+ --ref $(hs_subgit 30 rev-parse --short "$target" 2>/dev/null || echo "$target")} (fast-forward only)"
        local -a ucargs=(--project-root "$ROOT" --no-hook); [ -n "$target" ] && ucargs+=(--ref "$target")
        urc=0; hs_to 900 bash "$uc" "${ucargs[@]}" </dev/null || urc=$?
      fi
      # (3) plain fast-forward
      if [ "$urc" = 99 ]; then
        how="git merge --ff-only"
        hs_say "  updating with git (fast-forward only)"
        urc=0
        if [ -z "$target" ]; then urc=3; hs_err "no upstream target is known; refusing to update blindly"
        elif [ -n "$(hs_subgit 30 status --porcelain 2>/dev/null)" ]; then urc=3; hs_err "the submodule has local changes; refusing to update"
        else hs_subgit 120 merge --ff-only --quiet "$target" </dev/null >/dev/null 2>&1 || urc=$?; fi
      fi
      if [ "$urc" = 0 ]; then
        # an exit code is not proof: the checkout must really contain the target before anything says "updated" (S1)
        if [ -z "$target" ]; then hs_warn "updated with $how (exit 0) but the target is unknown, so the result is NOT verified"; reached=1
        elif hs_subgit 30 merge-base --is-ancestor "$target" HEAD >/dev/null 2>&1; then reached=1
        else hs_err "$how exited 0 but the checkout ($(hs_sub_head_short)) does not contain the target ($(hs_subgit 30 rev-parse --short "$target" 2>/dev/null || echo '?')); NOT reported as updated"; urc=97; fi
      fi
      if [ "$urc" = 0 ] && [ "$reached" = 1 ]; then
        # never record a gitlink to a commit that is on no remote (sections 11.4.288(D) / 11.4.299)
        # and never a gitlink that .gitmodules does not declare (a standalone clone: staging it makes an embedded-repository entry that
        # breaks every fresh clone); such a clone is still updated, only not staged
        if ! hs_registered "$ROOT" "$SUBREL"; then hs_say "  $SUBREL is a standalone clone, not a registered submodule (.gitmodules does not declare it): it was updated, its gitlink was NOT staged (register it with git submodule add to record a version)"
        elif hs_on_remote; then git -C "$ROOT" add -- "$SUBREL" >/dev/null 2>&1 || true
        else hs_warn "the checkout's commit is on no remote branch or tag the remote serves: its gitlink was NOT staged (never record a commit that exists only here)"; fi
        hs_ok "updated to $(hs_sub_head_short) with $how"
      else UPDATE_FAILED=1; hs_err "the update did not complete ($how, exit $urc); the installed copy is unchanged or partially updated"; fi
    fi
  fi

  # I1: the update may have replaced the content; it is judged again before the nested submodules, hooks and carriers use it
  if [ "$HS_DRY" != 1 ] && ! hs_identity_refuse "$SUB" "$SUBREL" "after the update step"; then return 3; fi

  # ── 4. mandatory nested submodules ─────────────────────────────────────
  hs_step "Mandatory nested submodules"
  local -a NESTED_BAD=()
  if [ "$SKIP_NESTED" = 1 ]; then hs_say "  skipped (--skip-nested)"
  elif [ "$HS_SUB_OWN" != 1 ]; then hs_say "  skipped: $SUBREL is a vendored copy (no repository of its own, so no nested submodules to initialise)"
  else
    local np n_ok=0 n_have=0
    while IFS= read -r np; do
      [ -n "$np" ] || continue
      if [ -e "$SUB/$np/.git" ]; then n_have=$((n_have + 1)); continue; fi
      if [ "$HS_DRY" = 1 ]; then hs_plan "init $np"; continue; fi
      if hs_sub_update "$SUB" "$np"; then n_ok=$((n_ok + 1)); hs_say "  initialised $np"
      else NESTED_BAD+=("$np"); hs_warn "could not initialise nested submodule $np"; fi
    done < <(hs_mandatory_paths "$SUB" "$WITH_TP")
    hs_ok "nested submodules: $n_have already present, $n_ok initialised, ${#NESTED_BAD[@]} failed"
  fi

  # ── 5. hooks + helix-deps.yaml ─────────────────────────────────────────
  hs_step "Hook wiring and dependency manifest"
  local HOOKS_RC=0 MANIFEST="present"
  if [ "$SKIP_HOOKS" = 1 ]; then hs_say "  skipped (--skip-hooks)"
  elif [ "$HS_DRY" = 1 ]; then hs_plan "create helix-deps.yaml if missing; run $SUBREL/scripts/setup.sh --project-root $ROOT"
  else
    local ver="$SUB/scripts/deps_manifest/verify_helix_deps_manifests.sh"
    if [ ! -e "$ROOT/helix-deps.yaml" ] && [ -f "$ver" ]; then
      if hs_in "$ROOT" hs_to 120 bash "$ver" --scaffold . --write </dev/null >/dev/null 2>&1 && [ -f "$ROOT/helix-deps.yaml" ]; then
        if hs_in "$ROOT" hs_to 120 bash "$ver" --validate-file helix-deps.yaml </dev/null >/dev/null 2>&1; then
          git -C "$ROOT" add -- helix-deps.yaml >/dev/null 2>&1 || true
          MANIFEST="created"; hs_ok "created helix-deps.yaml (valid, staged)"
        else
          MANIFEST="needs-completion"
          hs_warn "helix-deps.yaml was created with placeholders you must fill (replace every UNKNOWN), then check it with the constitution's manifest verifier ($SUBREL/scripts/deps_manifest), git add it, and re-run setup"
        fi
      else MANIFEST="failed"; hs_warn "could not create helix-deps.yaml"; fi
    elif [ ! -e "$ROOT/helix-deps.yaml" ]; then MANIFEST="unavailable"
    elif [ -f "$ver" ]; then
      # F10: an existing manifest is reported as valid only after the constitution's verifier said so
      if hs_in "$ROOT" hs_to 120 bash "$ver" --validate-file helix-deps.yaml </dev/null >/dev/null 2>&1; then MANIFEST="present-valid"
      else MANIFEST="invalid"; hs_err "helix-deps.yaml exists but the constitution's manifest verifier rejected it"; fi
    else MANIFEST="present-unverified"; fi
    if [ -f "$SUB/scripts/setup.sh" ]; then
      hs_say "  running $SUBREL/scripts/setup.sh (git hooks, skills, MCP config)"
      HELIX_SETUP_INTERNAL_MODE=hooks hs_in "$ROOT" hs_to 900 bash "$SUB/scripts/setup.sh" --project-root "$ROOT" </dev/null || HOOKS_RC=$?
      if [ "$HOOKS_RC" = 0 ]; then hs_ok "hooks installed"; else hs_err "the constitution hook installer failed (exit $HOOKS_RC)"; fi
    else hs_warn "this constitution has no scripts/setup.sh; hooks were not installed"; fi
  fi

  # ── 6. agent carrier files ─────────────────────────────────────────────
  hs_step "Agent instruction files"
  local name CARRIER_BAD=0 n_cr=0 n_pre=0 n_same=0
  hs_say "  carrier list: ${HS_CARRIERS[*]} (source: $HS_CARRIER_SRC)"
  local n_link=0
  hs_order_carriers "$ROOT"
  for name in "${HS_ORDERED[@]}"; do
    [ -f "$SUB/$name" ] || { hs_say "  $name: the constitution has no $name; skipped"; continue; }
    if hs_write_carrier "$ROOT" "$SUBREL" "$name"; then
      case "$HS_CARRIER_RESULT" in
        created)   n_cr=$((n_cr + 1));   hs_ok "$name: created with the inheritance block" ;;
        prepended) n_pre=$((n_pre + 1)); hs_ok "$name: inheritance block added at the top (existing content kept)" ;;
        replaced)  n_pre=$((n_pre + 1)); hs_ok "$name: a STALE inheritance block (its pointer did not resolve to $SUBREL) was replaced by a correct one at the top (everything else kept)" ;;
        would-change) hs_plan "$name: would be created or get the inheritance block at the top" ;;
        symlink-ok) n_link=$((n_link + 1)); hs_warn "$name: SKIPPED, it is a symlink ($HS_CARRIER_NOTE); a link is never rewritten" ;;
        *) n_same=$((n_same + 1));       hs_ok "$name: already inherits; unchanged" ;;
      esac
      [ -z "$HS_CARRIER_NOTE" ] || [ "$HS_CARRIER_RESULT" = symlink-ok ] || hs_warn "$name: $HS_CARRIER_NOTE"
    else CARRIER_BAD=$((CARRIER_BAD + 1)); hs_err "$name: not written ($HS_CARRIER_RESULT)$([ "$HS_CARRIER_RESULT" = symlink ] && printf ': a symlinked carrier is never replaced; make it a regular file, or point it at a carrier that already inherits')"; fi
  done

  # ── 7. validate + verify ───────────────────────────────────────────────
  hs_step "Validation and verification"
  local FAILS=0
  chk() { if [ "$1" = ok ]; then hs_ok "$2"; else hs_err "$2"; FAILS=$((FAILS + 1)); fi; }
  if [ "$HS_DRY" = 1 ]; then hs_plan "would verify: files, gitlink, nested submodules, carriers, hooks, manifest"
  else
    [ -d "$SUB" ] && [ -r "$SUB/Constitution.md" ] && [ -r "$SUB/CLAUDE.md" ] && chk ok "constitution present and readable at $SUBREL" || chk bad "constitution missing or unreadable at $SUBREL"
    local gm_paths=""; [ -f "$ROOT/.gitmodules" ] && gm_paths="$(git config -f "$ROOT/.gitmodules" --get-regexp '^submodule\..*\.path$' 2>/dev/null | awk '{print $2}' || true)"
    if [ -n "$gm_paths" ] && grep -qxF -- "$SUBREL" <<<"$gm_paths"; then
      local ls_s; ls_s="$(git -C "$ROOT" ls-files -s -- "$SUBREL" 2>/dev/null || true)"
      grep -q '^160000' <<<"$ls_s" && chk ok "$SUBREL is registered as a submodule (gitlink)" || chk bad "$SUBREL is declared in .gitmodules but has no gitlink in the index"
    else hs_say "  note: $SUBREL is not a registered submodule (vendored copy); gitlink check skipped"; fi
    if [ "$SKIP_NESTED" != 1 ] && [ "$HS_SUB_OWN" = 1 ]; then
      local miss=0 np2
      while IFS= read -r np2; do [ -n "$np2" ] || continue; [ -e "$SUB/$np2/.git" ] || { miss=$((miss + 1)); hs_say "      missing: $np2"; }; done < <(hs_mandatory_paths "$SUB" "$WITH_TP")
      [ "$miss" = 0 ] && chk ok "every mandatory nested submodule is initialised" || chk bad "$miss mandatory nested submodule(s) not initialised"
    fi
    for name in "${HS_ORDERED[@]}"; do
      [ -f "$SUB/$name" ] || continue
      if [ -L "$ROOT/$name" ]; then
        # a link is judged by its own path: it is neither "inherits" nor a failure when it points at an inheriting carrier (reported as skipped above)
        if hs_write_carrier "$ROOT" "$SUBREL" "$name" && [ "$HS_CARRIER_RESULT" = symlink-ok ]; then hs_say "  note: $name is a symlink to an inheriting carrier; skipped, not counted as inheriting by itself"
        else chk bad "$name is a symlink that does not lead to an inheriting carrier"; fi
      elif hs_has_inherit "$ROOT/$name" "$name" "$SUB"; then chk ok "$name inherits $SUBREL/$name"; else chk bad "$name does not inherit $SUBREL/$name"; fi
    done
    # consumer import form (context-efficiency WP12): a consumer on the thin import without registered hooks loses rules once the
    # carriers are flipped; the check is read-only and its output names the fix command. A warning, never a failure of setup.
    if [ -f "$SUB/scripts/context/consumer_mode.sh" ]; then
      local CM_OUT CM_RC=0
      CM_OUT="$(hs_to "${HELIX_CTX_CHECK_TIMEOUT:-60}" bash "$SUB/scripts/context/consumer_mode.sh" check --root "$ROOT" </dev/null 2>&1)" || CM_RC=$?
      case "$CM_RC" in
        0|3) hs_say "  consumer import form: ${CM_OUT%%$'\n'*}" ;;
        124|137) hs_warn "consumer import form: the check timed out and was skipped" ;;
        *) hs_warn "consumer import form: ${CM_OUT//$'\n'/ }" ;;
      esac
    fi
    if [ "$SKIP_HOOKS" != 1 ]; then
      [ "$HOOKS_RC" = 0 ] && chk ok "hook installer exited 0" || chk bad "hook installer failed (exit $HOOKS_RC): its own run reported a failure (see its output above); the installed hook files are judged separately below"
      if [ -f "$SUB/scripts/setup.sh" ]; then
        local CHK_RC=0
        HELIX_SETUP_INTERNAL_MODE=hooks hs_in "$ROOT" hs_to 300 bash "$SUB/scripts/setup.sh" --check-only --project-root "$ROOT" </dev/null >/dev/null 2>&1 || CHK_RC=$?
        case "$CHK_RC" in
          0) chk ok "installed hook files match the constitution's sources (setup.sh --check-only); this does not say the installer's own gates passed" ;;
          4) chk bad "setup dependency missing (setup.sh --check-only exit 4, not drift): install poppler's pdftotext" ;;
          *) chk bad "installed hook files differ from the constitution's sources (setup.sh --check-only, exit $CHK_RC)" ;;
        esac
      fi
      case "$MANIFEST" in
        needs-completion|failed|invalid) chk bad "helix-deps.yaml is not complete or not valid ($MANIFEST)" ;;
        created) chk ok "helix-deps.yaml: created and valid" ;;
        present-valid) chk ok "helix-deps.yaml: present and valid (the constitution's manifest verifier accepted it)" ;;
        present-unverified) hs_say "  note: helix-deps.yaml is present, not verified (this constitution ships no manifest verifier)" ;;
        *) hs_say "  note: no helix-deps.yaml, and this constitution ships no manifest verifier to create one: not checked" ;;
      esac
    fi
    [ "$CARRIER_BAD" = 0 ] || chk bad "$CARRIER_BAD agent instruction file(s) could not be written"
    [ "$UPDATE_FAILED" = 0 ] || chk bad "the update step did not complete"
  fi
  local VERDICT
  if [ "$HS_DRY" = 1 ]; then VERDICT="DRY-RUN"
  elif [ "$FAILS" -gt 0 ]; then VERDICT="FAILED ($FAILS check(s) failed)"
  elif [ "$HS_WARNINGS" -gt 0 ]; then VERDICT="OK-WITH-WARNINGS ($HS_WARNINGS)"
  else VERDICT="OK"; fi
  hs_say ""
  hs_say "SETUP VERDICT: $VERDICT"

  # ── 8. indexing (only after a successful verdict) ──────────────────────
  hs_step "Code indexing"
  local IDX_NOTE=""
  if [ "$HS_DRY" = 1 ]; then hs_plan "codegraph init/sync and lumen index would run after a successful verdict"
  elif [ "$FAILS" -gt 0 ]; then hs_say "  skipped: verification failed (indexing runs only after a successful setup)"; IDX_NOTE="skipped (verification failed)"
  elif [ "$INDEX" = 0 ]; then hs_say "  skipped (--no-index)"
  else
    # S5: CodeGraph init/sync go ONLY through the constitution's single writer entry (section 11.4.78(7) / 11.4.80(5)); stock
    # `codegraph init .` / `codegraph sync .` is never run by setup (a bulk stock run on a fresh database is the
    # documented full-scan hazard). The writer passes -y to the stock CLI itself, so nothing waits on a prompt.
    local CG_SAFE="$SUB/scripts/codegraph/codegraph_safe.sh"
    if ! command -v codegraph >/dev/null 2>&1; then
      hs_say "  codegraph is not installed: skipped (optional; install it to get the structural code index)"
    elif [ ! -f "$CG_SAFE" ]; then
      hs_say "  this constitution has no scripts/codegraph/codegraph_safe.sh (the sanctioned single writer entry): codegraph indexing skipped; stock init/sync is deliberately not run. Update the constitution to get it."
    else
      local cg_op=init; [ -d "$ROOT/.codegraph" ] && cg_op=sync
      # not in a subshell: the warning counter and list must survive into the summary verdict
      hs_in "$ROOT" hs_run_codegraph "codegraph $cg_op (writer entry)" "$IDX_TO" "$ROOT" "$CG_SAFE" "$cg_op" || true
    fi
    if ! command -v lumen >/dev/null 2>&1; then hs_say "  lumen is not installed: skipped (optional; install it to get the semantic code index)"
    elif hs_cg_busy "$ROOT"; then
      # two heavy indexers at once is a host-safety problem (section 12): lumen waits until the detached codegraph run has ended
      hs_warn "lumen index NOT started: a detached codegraph indexer is still running ($HS_CG_BUSY_NOTE); re-run it by hand after that run ends: lumen index ."
    else hs_in "$ROOT" hs_run_index "lumen index" "$IDX_TO" lumen index . || true; fi
  fi

  # indexing warnings are part of the final verdict shown in the summary
  if [ "$HS_DRY" != 1 ] && [ "$FAILS" -eq 0 ]; then if [ "$HS_WARNINGS" -gt 0 ]; then VERDICT="OK-WITH-WARNINGS ($HS_WARNINGS)"; else VERDICT="OK"; fi; fi
  # ── summary ────────────────────────────────────────────────────────────
  # The domain facts first (what this run did to the project), then the shared
  # per-level tally (changed / already-present / skipped-with-reason / failed),
  # which ui_summary prints or emits as one JSON object under --json.
  if [ "$JSON_MODE" != 1 ]; then printf '\n'; fi
  ui_info "project:      $ROOT"
  ui_info "constitution: $SUBREL @ $(hs_sub_head_short)"
  ui_info "agent files:  $n_cr created, $n_pre prepended, $n_same unchanged, $n_link skipped (symlink)"
  [ "$HS_WARNINGS" -gt 0 ] && { printf '%s' "$HS_WARN_LIST" | while IFS= read -r _w; do [ -n "$_w" ] && ui_warn "$_w"; done; }
  ui_info "verdict:      $VERDICT"
  # setup counts its failures itself; make sure the tally never contradicts it.
  if [ "$FAILS" -gt 0 ] && [ "${#WU_FAILED[@]}" -eq 0 ]; then
    WU_FAILED+=("verification failed ($FAILS check(s))")
  fi
  ui_summary "setup" || true
  # The restart notice is printed LAST, unconditionally (not gated on --quiet or on
  # the dry-run branch): it is the one line an operator must not miss after an
  # install that changed the extension surface. stderr keeps it visible even when
  # stdout is piped to a log (§11.4.304(A)).
  if [ -n "${EXT_RESTART_NOTE:-}" ]; then
    printf '\n%b\n' "$EXT_RESTART_NOTE" >&2
  fi
  if [ "$HS_DRY" != 1 ]; then
    hs_say ""
    hs_say "Next steps: review 'git status' and commit the new/changed files yourself (setup never commits or pushes);"
    hs_say "check for updates any time with: bash $SUBREL/scripts/update_constitution.sh --check"
  fi
  [ "$HS_DRY" = 1 ] && return 0
  [ "$FAILS" -gt 0 ] && { [ "$UPDATE_FAILED" = 1 ] && return 3; return 5; }
  return 0
}

# hs_drain_stdin — when this script arrived on a PIPE (curl ... | bash) swallow the unread rest so the downloader sees no
# broken pipe. Bounded (2 s) and only for a pipe: never on a terminal (the `bash -c "$(curl ...)"` form leaves the terminal as
# stdin, and reading it would block until the user presses Ctrl-D), never without `timeout` (S7).
hs_drain_stdin() {
  # under `bash -s` / `curl | bash` BASH_SOURCE[0] is empty or just "bash": only a real file path means "run from a file"
  hs_src_file >/dev/null && return 0
  [ -p /dev/stdin ] || return 0
  command -v timeout >/dev/null 2>&1 || return 0
  timeout 2 cat >/dev/null 2>&1 || true
}

# hs_src_file — prints the path of the file this script runs from; 1 when it came in on stdin (curl | bash, bash -s). n2: a bare shell
# name ("bash", "sh") is what some shells report for BASH_SOURCE under stdin; a file of that name in the cwd must not be taken for the script.
hs_src_file() {
  local src="${BASH_SOURCE[0]:-}"
  case "$src" in ''|bash|sh|dash|-bash|-sh) return 1 ;; esac
  [ -f "$src" ] || return 1
  printf '%s\n' "$src"
}
hs_is_bootstrap() {
  local a src d
  for a in "$@"; do case "$a" in --bootstrap) return 0 ;; --) break ;; esac; done
  # S9: the mode is chosen by --bootstrap or by the PRIVATE variable HELIX_SETUP_INTERNAL_MODE (set only by scripts/install.sh and by
  # this script's own calls of the constitution hook installer). The public HELIX_SETUP_MODE of earlier text is NOT read: an ambient
  # value exported for another purpose must never turn the hook-mode call of install_constitution.sh into a bootstrap run.
  case "${HELIX_SETUP_INTERNAL_MODE:-}" in bootstrap) return 0 ;; hooks) return 1 ;; esac
  src="$(hs_src_file)" || return 0
  d="$(cd "$(dirname "$src")/.." 2>/dev/null && pwd)" || return 0
  if hs_is_const_dir "$d" && [ -f "$d/scripts/post_update_hook.sh" ]; then return 1; fi
  return 0
}

# Dispatch. When the script is piped (`curl ... | bash`) bash reads it from stdin: the rest of the file is
# drained after the run so the downloader does not see a broken pipe. Under `bash -s` stdin is the script.
if hs_is_bootstrap "$@"; then
  hs_rc=0
  hs_main "$HS_SENTINEL" "$@" || hs_rc=$?
  hs_drain_stdin
  exit "$hs_rc"
fi

# ══════════════════════════════════════════════════════════════════════════
# LEGACY MODE (hook wiring; unchanged behaviour) — runs when this file is
# executed from inside a constitution checkout.
# ══════════════════════════════════════════════════════════════════════════

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# CONST_DIR is ALWAYS this script's own checkout; an environment CONST_DIR is
# accepted only when it names the same directory (checked below, after the
# helpers exist): an ambient value exported for another project must never
# choose which constitution — and so which project — this run writes to.
_SELF_CONST="$(cd "$SCRIPT_DIR/.." && pwd)"

# The legacy colour constants are GONE: they hardcoded ANSI escapes, so these
# three helpers coloured their output even in a pipe and polluted CI logs with
# escape sequences (a real defect CON-651 fixes). info/warn/error now forward to
# the shared convention, which decides colour exactly once in ui_init.

info()  { ui_info "$*"; }
warn()  { ui_warn "$*"; }
error() { ui_err "$*"; }
usage() { sed -n '2,/^set -euo pipefail$/p' "${BASH_SOURCE[0]}" | sed '$d' | sed 's/^# \{0,1\}//'; }

# The ONE layout resolver (both <project>/submodules/constitution and the
# legacy <project>/constitution; any .gitmodules path via the superproject).
# shellcheck source=lib/constitution_layout.sh
. "$SCRIPT_DIR/lib/constitution_layout.sh"
# The ONE hook install / backup / scope-check implementation (shared with
# post_update_hook.sh STEP 4).
# shellcheck source=lib/hook_install.sh
. "$SCRIPT_DIR/lib/hook_install.sh"
# Round 8: an ambient GIT_DIR / GIT_WORK_TREE / GIT_INDEX_FILE & co. (left over
# for another repository) would choose which repository every `git -C` below
# reads and WRITES (hooks, constitution.autoPropagate). They are dropped here,
# once, with a notice; the repository is discovered from the project path.
cl_scrub_git_env

if [ -n "${CONST_DIR:-}" ] && ! cl_same_dir "$CONST_DIR" "$_SELF_CONST"; then
  error "CONST_DIR=$CONST_DIR (from the environment) is not this checkout ($_SELF_CONST): nothing was written."
  error "  Unset CONST_DIR, or run that checkout's own scripts/setup.sh."
  exit 2
fi
CONST_DIR="$_SELF_CONST"

CHECK_ONLY=0
SYNC_UPSTREAMS="${CONSTITUTION_SYNC_UPSTREAMS:-off}"
ARG_PROJECT_ROOT=""
ALLOW_GLOBAL_HOOKS=0
AUTO_PROP=""
while [ $# -gt 0 ]; do
  case "$1" in
    --check-only) CHECK_ONLY=1 ;;
    --project-root)
      if [ $# -lt 2 ] || [ -z "${2:-}" ]; then
        error "--project-root needs a directory argument"; exit 2
      fi
      ARG_PROJECT_ROOT="$2"; shift ;;
    --project-root=*)
      ARG_PROJECT_ROOT="${1#--project-root=}"
      [ -n "$ARG_PROJECT_ROOT" ] || { error "--project-root= needs a directory"; exit 2; } ;;
    --allow-global-hooks-path) ALLOW_GLOBAL_HOOKS=1 ;;
    --sync-upstreams=off|--sync-upstreams=check|--sync-upstreams=apply|--sync-upstreams=ask)
      SYNC_UPSTREAMS="${1#--sync-upstreams=}" ;;
    --sync-upstreams*) error "--sync-upstreams takes =off, =check, =apply or =ask"; exit 2 ;;
    --auto-propagate=on|--auto-propagate=true) AUTO_PROP=true ;;
    --auto-propagate=off|--auto-propagate=false) AUTO_PROP=false ;;
    --auto-propagate*) error "--auto-propagate takes =on or =off"; exit 2 ;;
    -h|--help) usage; exit 0 ;;
    *) error "unknown argument: $1 (see --help)"; exit 2 ;;
  esac
  shift
done

case "$SYNC_UPSTREAMS" in
  off|check|apply|ask) ;;
  *) error "CONSTITUTION_SYNC_UPSTREAMS must be off, check, apply or ask: '$SYNC_UPSTREAMS'"; exit 2 ;;
esac

BACKUP_STAMP="${CONSTITUTION_SETUP_BACKUP_STAMP:-$(date -u +%Y%m%dT%H%M%SZ)}"
case "$BACKUP_STAMP" in
  ''|.|..|*[!A-Za-z0-9._-]*)
    error "CONSTITUTION_SETUP_BACKUP_STAMP must match [A-Za-z0-9._-]+ (and not . or ..): '$BACKUP_STAMP'"
    exit 2 ;;
esac

if [ -n "$ARG_PROJECT_ROOT" ]; then
  PROJECT_ROOT="$ARG_PROJECT_ROOT"
else
  # An AMBIENT $PROJECT_ROOT (exported in a shell for another project) must
  # never redirect writes into another repository: when this checkout has an
  # OWNER project (its git superproject, or the work tree holding a vendored
  # plain copy), the owner wins and the ambient value is reported. Only a
  # standalone checkout (no owner) takes $PROJECT_ROOT.
  _owner="$(cl_owner_project_of "$CONST_DIR")" || _owner=""
  if [ -n "$_owner" ]; then
    if [ -n "${PROJECT_ROOT:-}" ] && ! cl_same_dir "$PROJECT_ROOT" "$_owner"; then
      warn "ignoring the ambient PROJECT_ROOT=$PROJECT_ROOT: this constitution checkout belongs to $_owner (use --project-root to choose another project explicitly)."
    fi
    PROJECT_ROOT="$_owner"
  elif [ -z "${PROJECT_ROOT:-}" ]; then
    PROJECT_ROOT="$(cl_project_root_of "$CONST_DIR")" || PROJECT_ROOT=""
  fi
fi
if [ -z "${PROJECT_ROOT:-}" ] || [ ! -d "$PROJECT_ROOT" ]; then
  error "project root does not exist or could not be resolved: '${PROJECT_ROOT:-}'"
  exit 2
fi
PROJECT_ROOT="$(cd "$PROJECT_ROOT" && pwd)"

info "Constitution Setup"
info "  Constitution: $CONST_DIR"
info "  Project root: $PROJECT_ROOT"

# ─── 1. Verify identity ──────────────────────────────────────────────

if ! cl_is_constitution_dir "$CONST_DIR"; then
  error "Not a constitution submodule: $CONST_DIR"
  exit 1
fi

# ─── 1b. Setup dependencies (poppler's pdftotext; operator decision 2026-12-18) ───
# Checked BEFORE any write. Same rule as post_update_hook.sh: required unless the declared
# CONSTITUTION_RULES_SWEEP=rules-only|off mode is chosen (this implementation's reading, not a recorded decision; in those
# two modes the dependency is not checked and its absence is not reported). --check-only is read-only: it runs
# the drift check FIRST, then reports a missing dependency as its own result (exit 4), so exit 1 keeps meaning
# "drift" only and a status probe never reads a host that cannot run the validation as healthy.
SETUP_DEP_MISSING=0
case "${CONSTITUTION_RULES_SWEEP:-full}" in
  rules-only|off) ;;
  *)
    # shellcheck source=lib/setup_dependencies.sh
    . "$SCRIPT_DIR/lib/setup_dependencies.sh"
    if ! sd_require_pdftotext; then
      if [ "$CHECK_ONLY" -eq 1 ]; then SETUP_DEP_MISSING=1
      else error "setup dependency missing: nothing was written."; exit 1; fi
    fi ;;
esac

# ─── 2. Resolve git dirs, refuse shared hooks dirs ──────────────────

sha_of() { { sha256sum < "$1" || shasum -a 256 < "$1"; } 2>/dev/null | awk '{ print $1 }'; }

IS_GIT=0
GIT_HOOKS_DST="$(cl_git_hooks_dir "$PROJECT_ROOT" 2>/dev/null)" || GIT_HOOKS_DST=""
if [ -n "$GIT_HOOKS_DST" ] && git -C "$PROJECT_ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  IS_GIT=1
fi
COMMON_DIR=""; STATE_DIR=""
if [ "$IS_GIT" -eq 1 ]; then
  COMMON_DIR="$(git -C "$PROJECT_ROOT" rev-parse --path-format=absolute --git-common-dir 2>/dev/null || true)"
  STATE_DIR="$(git -C "$PROJECT_ROOT" rev-parse --absolute-git-dir 2>/dev/null || true)"
fi

# Is the constitution a real submodule (gitlink, mode 160000) of the project?
IS_SUBMODULE=0
SUB_REL="$(cl_rel_path "$PROJECT_ROOT" "$CONST_DIR")"
_proot_phys="$(cd "$PROJECT_ROOT" && pwd -P)"
if [ "$IS_GIT" -eq 1 ]; then
  case "$SUB_REL" in
    ''|/*|..|../*|*/..|*/../*) ;;
    *)
      _super="$(git -C "$CONST_DIR" rev-parse --show-superproject-working-tree 2>/dev/null || true)"
      if [ -n "$_super" ] && [ "$_super" = "$_proot_phys" ] && \
         git -C "$PROJECT_ROOT" --literal-pathspecs ls-files -s -- "$SUB_REL" 2>/dev/null | \
           awk -v p="$SUB_REL" -F '\t' '{ split($1, a, " ") } a[1] == "160000" && $2 == p { f = 1 } END { exit !f }'; then
        IS_SUBMODULE=1
      fi ;;
  esac
fi
CONSUMER_SRC="$SCRIPT_DIR/hooks/constitution-submodule-post-checkout"
SUB_HOOKS_DST=""
if [ "$IS_SUBMODULE" -eq 1 ]; then
  SUB_HOOKS_DST="$(cl_git_hooks_dir "$CONST_DIR" 2>/dev/null)" || SUB_HOOKS_DST=""
fi

if [ "$CHECK_ONLY" -eq 1 ]; then
  CHK_ERR=0
  info "Check-only mode: post_update_hook.sh parse check + installed-hook drift (nothing written)"
  if [ -x "$SCRIPT_DIR/post_update_hook.sh" ]; then
    if bash -n "$SCRIPT_DIR/post_update_hook.sh" 2>&1; then info "  post_update_hook.sh: OK"
    else error "  post_update_hook.sh: PARSE ERROR"; CHK_ERR=1; fi
  else
    error "  post_update_hook.sh: MISSING or not executable"; CHK_ERR=1
  fi
  # chk_drift LABEL INSTALLED SOURCE
  chk_drift() {
    if [ ! -f "$3" ]; then warn "  $1: no source $3"; return 0; fi
    if [ ! -f "$2" ] || [ -L "$2" ]; then
      error "  $1: NOT INSTALLED as a regular file at $2 — run setup.sh"; CHK_ERR=1
    elif cmp -s "$2" "$3"; then
      info "  $1: in sync (sha256 $(sha_of "$3"))"
    else
      error "  $1: DRIFT — installed $2 sha256 $(sha_of "$2") != source $3 sha256 $(sha_of "$3"); re-run setup.sh"
      CHK_ERR=1
    fi
  }
  if [ "$IS_GIT" -eq 1 ]; then
    chk_drift "project post-merge" "$GIT_HOOKS_DST/post-merge" "$SCRIPT_DIR/hooks/post-merge"
    if [ "$IS_SUBMODULE" -eq 1 ] && [ -n "$SUB_HOOKS_DST" ]; then
      chk_drift "submodule post-checkout consumer" "$SUB_HOOKS_DST/post-checkout" "$CONSUMER_SRC"
    fi
  else
    warn "  $PROJECT_ROOT is not a git work tree: installed hooks not checked"
  fi
  if [ "$CHK_ERR" -ne 0 ]; then exit 1; fi
  if [ "$SETUP_DEP_MISSING" -eq 1 ]; then error "setup dependency missing (not drift): the hook files themselves are in sync; install pdftotext (see above)"; exit 4; fi
  exit 0
fi

# Git hooks need a real git work tree; never fabricate a .git directory.
if [ "$IS_GIT" -ne 1 ]; then
  error "$PROJECT_ROOT is not a git work tree — cannot install git hooks (nothing written)."
  exit 1
fi
if [ -z "$COMMON_DIR" ] || [ ! -d "$COMMON_DIR" ] || [ -z "$STATE_DIR" ] || [ ! -d "$STATE_DIR" ]; then
  error "cannot resolve the git dirs of $PROJECT_ROOT (nothing written)."
  exit 1
fi
BACKUP_ROOT="$COMMON_DIR/constitution-hook-backup"

# A shared hooks dir (core.hooksPath at a non-local scope, or a hooks dir that
# PHYSICALLY resolves outside the repository, e.g. a symlinked .git/hooks):
# refuse BEFORE anything is written or run. Same for the submodule's hooks dir.
SUB_HOOKS_OK=1
_refuse=()
if ! chi_hooks_dir_check "$PROJECT_ROOT" "$GIT_HOOKS_DST" repo; then
  if [ "$ALLOW_GLOBAL_HOOKS" -eq 1 ]; then
    warn "$CHI_WHY: installing there anyway (--allow-global-hooks-path); every repository using that dir is affected."
  else
    _refuse+=("project: $CHI_WHY")
  fi
fi
if [ "$IS_SUBMODULE" -eq 1 ] && [ -n "$SUB_HOOKS_DST" ] && \
   ! chi_hooks_dir_check "$CONST_DIR" "$SUB_HOOKS_DST" gitdir; then
  SUB_HOOKS_OK=0; _sub_why="$CHI_WHY"
  [ "$ALLOW_GLOBAL_HOOKS" -eq 1 ] || _refuse+=("constitution submodule: $_sub_why")
fi
if [ "${#_refuse[@]}" -gt 0 ]; then
  for _r in "${_refuse[@]}"; do error "$_r."; done
  error "  Installing would REPLACE the post-merge/post-checkout hooks of every repository using it. Nothing written, nothing run."
  error "  Either use a repository-local hooks dir (git -C $(printf '%q' "$PROJECT_ROOT") config --local core.hooksPath .git/hooks,"
  error "  or replace a symlinked hooks dir by a real directory), or re-run with --allow-global-hooks-path if you really"
  error "  want to modify that shared dir (the submodule consumer is never installed outside the submodule's own git dir)."
  exit 1
fi

# ─── 2b. Trust model of auto-propagation (§11.4.164) ─────────────────

if [ -n "$AUTO_PROP" ]; then
  git -C "$PROJECT_ROOT" config --local constitution.autoPropagate "$AUTO_PROP" || {
    error "could not record constitution.autoPropagate=$AUTO_PROP"; exit 1; }
elif [ -z "$(git -C "$PROJECT_ROOT" config --get constitution.autoPropagate 2>/dev/null || true)" ]; then
  git -C "$PROJECT_ROOT" config --local constitution.autoPropagate true || \
    warn "could not record constitution.autoPropagate=true (auto-propagation stays on by default)"
fi
_ap_raw="$(git -C "$PROJECT_ROOT" config --get constitution.autoPropagate 2>/dev/null || true)"
_ap_eff="$(git -C "$PROJECT_ROOT" config --type=bool --get constitution.autoPropagate 2>/dev/null || true)"
info ""
info "Trust model of auto-propagation (§11.4.164):"
info "  after a pull / submodule update, the installed hooks RUN <constitution>/scripts/post_update_hook.sh"
info "  of the NEWLY CHECKED-OUT constitution commit (code fetched from the submodule's upstream),"
info "  automatically, only when that commit is reachable from the submodule's upstream default branch"
info "  (origin/HEAD, origin/main or origin/master as last fetched; the hooks never fetch) and is not a"
info "  downgrade; otherwise they print the manual command and run nothing (git has still checked it out)."
info "  The installed hooks are self-contained copies: they run nothing from the checkout before those checks."
info "  setup.sh itself (this run) runs THIS checkout's post_update_hook.sh WITHOUT these checks."
info "  NOT covered: a branch switch / checkout / reset that moves the submodule via submodule.recurse=true"
info "  or --recurse-submodules runs NO hook and prints nothing; re-run setup.sh (or post_update_hook.sh) after it."
if [ "$_ap_eff" = true ]; then
  info "  current choice: ON (git config constitution.autoPropagate=$_ap_raw)."
  info "  disable: git -C $(printf '%q' "$PROJECT_ROOT") config constitution.autoPropagate false  (or env CONSTITUTION_AUTO_PROPAGATE=off,"
  info "  or re-run setup.sh --auto-propagate=off)"
else
  info "  current choice: OFF (git config constitution.autoPropagate=${_ap_raw:-<unset>}); run post_update_hook.sh by hand after each update."
fi
case "$(printf '%s' "${CONSTITUTION_AUTO_PROPAGATE:-}" | tr 'A-Z' 'a-z')" in
  off|0|false|no) info "  NOTE: CONSTITUTION_AUTO_PROPAGATE=${CONSTITUTION_AUTO_PROPAGATE} disables it for processes with that env." ;;
esac

# ─── 2c. Run post-update hook ────────────────────────────────────────

# kv FILE KEY -> value of the first KEY= line (regular files only).
kv() { [ -f "$1" ] || return 1; local l; while IFS= read -r l; do case "$l" in "$2="*) printf '%s' "${l#"$2"=}"; return 0 ;; esac; done < "$1"; return 1; }
PENDING_STAMP="$STATE_DIR/constitution-pending-update"
APPLIED_REF="$STATE_DIR/constitution-applied-ref"
SUB_HEAD=""
RANGE_OLD=""; RANGE_NEW=""; CONSUME_STAMP=0
if [ "$IS_SUBMODULE" -eq 1 ]; then
  SUB_HEAD="$(git -C "$CONST_DIR" rev-parse HEAD 2>/dev/null || true)"
  if [ "$(kv "$PENDING_STAMP" ROOT || true)" = "$_proot_phys" ] && [ "$(kv "$PENDING_STAMP" REL || true)" = "$SUB_REL" ] && \
     [ -n "$SUB_HEAD" ] && [ "$(kv "$PENDING_STAMP" NEW || true)" = "$SUB_HEAD" ]; then
    RANGE_OLD="$(kv "$PENDING_STAMP" OLD || true)"
    if [ -z "$RANGE_OLD" ] || [[ "$RANGE_OLD" =~ ^([0-9a-f]{40}|[0-9a-f]{64})$ ]]; then
      RANGE_NEW="$SUB_HEAD"; CONSUME_STAMP=1
    else
      RANGE_OLD=""
    fi
  fi
fi

info ""
info "Running post-update hook (skill registry + hook wiring) ..."
PU_RC=0; PU_LOCK_BUSY=0; PU_RECLAIM_WHY=""
# Take the SAME propagation lock as the git hooks (post-merge, the submodule
# post-checkout consumer), so setup.sh never runs the post-update hook while
# another propagation runs. Exclusive create only (bash noclobber = open
# O_CREAT|O_EXCL; nothing is created or opened when the path exists). A lock
# whose recorded owner is provably dead (SIGKILLed run) is reclaimed
# (pu_lock_reclaim_dead); a live or unprovable holder is reported and the run
# is INCOMPLETE (exit 1; the pending stamp is kept).
PU_LOCK=""; PU_NONCE="setup.$$.$(date +%s%N 2>/dev/null).${RANDOM}${RANDOM}"
pu_start() { local s f; [ -r "/proc/$1/stat" ] || return 0; s="$(cat "/proc/$1/stat" 2>/dev/null)" || return 0; s="${s##*) }"; read -r -a f <<<"$s"; printf '%s' "${f[19]:-}"; }
pu_lock_mine() { [ -n "$PU_LOCK" ] && [ -f "$PU_LOCK" ] && [ ! -L "$PU_LOCK" ] && [ "$(kv "$PU_LOCK" NONCE 2>/dev/null || true)" = "$PU_NONCE" ]; }
pu_lock_release() { if pu_lock_mine; then rm -f -- "$PU_LOCK"; fi; }
pu_lock_create() { # exclusive create only; 0 iff THIS process now holds the lock
  { [ -e "$PU_LOCK" ] || [ -L "$PU_LOCK" ]; } && return 1
  ( set -o noclobber; printf 'PID=%s\nSTART=%s\nNONCE=%s\n' "$$" "$(pu_start "$$")" "$PU_NONCE" > "$PU_LOCK" ) 2>/dev/null && pu_lock_mine
}
# pu_lock_reclaim_dead — reclaim PU_LOCK iff it is a REGULAR file whose owner
# record names a process that is provably gone: no /proc/<pid> (needs a
# readable /proc), or the pid exists with a DIFFERENT start time than the
# recorded one (pid reused). A live holder, a lock without a readable owner
# record, a symlink or anything else is left alone (busy). The lock is moved
# aside by one rename; if the renamed file is not the snapshot judged dead
# (a live holder created a new lock meanwhile) it is linked back at once.
pu_lock_reclaim_dead() {
  local pid st nonce cur u pid2 st2 nonce2
  [ -d /proc/self ] || return 1
  [ -f "$PU_LOCK" ] && [ ! -L "$PU_LOCK" ] || return 1
  pid="$(kv "$PU_LOCK" PID || true)"; st="$(kv "$PU_LOCK" START || true)"; nonce="$(kv "$PU_LOCK" NONCE || true)"
  [[ "$pid" =~ ^[0-9]+$ ]] && [ -n "$nonce" ] || return 1
  if [ -d "/proc/$pid" ]; then
    cur="$(pu_start "$pid")"
    [ -n "$st" ] && [ -n "$cur" ] && [ "$st" != "$cur" ] || return 1   # alive (or unprovable): keep
  fi
  # reclaimers are serialised by an flock on "${PU_LOCK%.lock}.reclaim", shared with the
  # submodule post-checkout consumer and the other locker; under it the owner record
  # is re-read right before the rename, so a lock created after the judgement (a
  # live holder's) is never renamed away. No flock: never reclaimed.
  # The mutex path must be absent or a regular non-symlink file BEFORE any open: an
  # open of a FIFO (or a device) at that path blocks forever, before flock -w applies.
  command -v flock >/dev/null 2>&1 || { PU_RECLAIM_WHY="the stale lock is NOT reclaimed: flock(1) is unavailable to serialise reclaimers; remove $PU_LOCK by hand"; return 1; }
  if [ -L "${PU_LOCK%.lock}.reclaim" ] || { [ -e "${PU_LOCK%.lock}.reclaim" ] && [ ! -f "${PU_LOCK%.lock}.reclaim" ]; } || ! : 2>/dev/null >>"${PU_LOCK%.lock}.reclaim"; then
    PU_RECLAIM_WHY="the stale lock is NOT reclaimed: the reclaim mutex ${PU_LOCK%.lock}.reclaim is not a regular file or cannot be opened"; return 1
  fi
  {
      flock -w 10 8 || { PU_RECLAIM_WHY="the stale lock is NOT reclaimed: the reclaim mutex ${PU_LOCK%.lock}.reclaim was not obtained within 10 s (another reclaimer)"; return 1; }
      [ "$(kv "$PU_LOCK" PID 2>/dev/null || true)" = "$pid" ] && [ "$(kv "$PU_LOCK" START 2>/dev/null || true)" = "$st" ] && [ "$(kv "$PU_LOCK" NONCE 2>/dev/null || true)" = "$nonce" ] || return 1
      u="$PU_LOCK.stale.$PU_NONCE"
      mv -- "$PU_LOCK" "$u" 2>/dev/null || return 1
      pid2="$(kv "$u" PID || true)"; st2="$(kv "$u" START || true)"; nonce2="$(kv "$u" NONCE || true)"
      if [ "$pid2" != "$pid" ] || [ "$st2" != "$st" ] || [ "$nonce2" != "$nonce" ]; then
        ln -- "$u" "$PU_LOCK" 2>/dev/null && rm -f -- "$u"      # a live holder's new lock: put it back
        return 1
      fi
      rm -f -- "$u"
  } 8>>"${PU_LOCK%.lock}.reclaim"
  warn "reclaimed a stale propagation lock $PU_LOCK: its owner pid $pid is gone (${st:+recorded start $st; }a SIGKILLed setup.sh / hook leaves one)."
  return 0
}
# pu_lock_describe — one line: the holder record (PID / START) and WHY the lock
# could not be reclaimed (for the busy message).
pu_lock_describe() {
  local pid st cur
  if [ -L "$PU_LOCK" ]; then printf 'the lock is a symlink (never followed or reclaimed)'; return 0; fi
  [ -f "$PU_LOCK" ] || { printf 'the lock path is not a regular file (never reclaimed)'; return 0; }
  pid="$(kv "$PU_LOCK" PID || true)"; st="$(kv "$PU_LOCK" START || true)"
  if ! [[ "$pid" =~ ^[0-9]+$ ]]; then printf 'no readable owner record (PID=%s START=%s): an owner-less lock is never reclaimed by setup.sh' "${pid:-<none>}" "${st:-<none>}"; return 0; fi
  if [ -n "${PU_RECLAIM_WHY:-}" ]; then printf 'PID=%s START=%s: %s' "$pid" "${st:-<none>}" "$PU_RECLAIM_WHY"; return 0; fi
  if [ ! -d /proc/self ]; then printf 'PID=%s START=%s; /proc is not readable, so the owner cannot be proven gone' "$pid" "${st:-<none>}"; return 0; fi
  if [ -d "/proc/$pid" ]; then
    cur="$(pu_start "$pid")"
    if [ -n "$st" ] && [ -n "$cur" ]; then printf 'PID=%s START=%s: the owner is ALIVE (its start time matches), so it is not stale' "$pid" "$st"
    else printf 'PID=%s START=%s: the owner pid is alive and its start time cannot be compared, so it is not provably stale' "$pid" "${st:-<none>}"; fi
  else printf 'PID=%s START=%s: the owner is gone but the lock could not be reclaimed (rename/put-back raced, or it changed meanwhile)' "$pid" "${st:-<none>}"; fi
}
if [ -n "$STATE_DIR" ] && [ -d "$STATE_DIR" ]; then
  PU_LOCK="$STATE_DIR/constitution-pending-update.lock"
  if pu_lock_create || { pu_lock_reclaim_dead && pu_lock_create; }; then
    trap pu_lock_release EXIT
  else
    PU_LOCK_BUSY=1
  fi
fi
if [ "$PU_LOCK_BUSY" -eq 1 ]; then
  PU_RC=75
  error "the propagation lock $PU_LOCK exists (another propagation is running, or a stale lock is left):"
  error "  holder record: $(pu_lock_describe)"
  error "  post_update_hook.sh was NOT run by this setup.sh; a pending stamp (if any) is kept."
  error "  When no other propagation is running (remove a stale lock first), re-run setup.sh."
elif [ "$CONSUME_STAMP" -eq 1 ]; then
  info "  consuming the pending update stamp: ${RANGE_OLD:0:8}..${RANGE_NEW:0:8} ($SUB_REL)"
  ( cd "$PROJECT_ROOT" && CONST_DIR="$CONST_DIR" PROJECT_ROOT="$PROJECT_ROOT" \
    CONSTITUTION_UPDATE_OLD_REF="$RANGE_OLD" CONSTITUTION_UPDATE_NEW_REF="$RANGE_NEW" \
    CONSTITUTION_PENDING_UPDATE_RUNNING=1 bash "$SCRIPT_DIR/post_update_hook.sh" --project-root "$PROJECT_ROOT" ) || PU_RC=$?
else
  ( cd "$PROJECT_ROOT" && CONST_DIR="$CONST_DIR" PROJECT_ROOT="$PROJECT_ROOT" \
    CONSTITUTION_PENDING_UPDATE_RUNNING=1 bash "$SCRIPT_DIR/post_update_hook.sh" --project-root "$PROJECT_ROOT" ) || PU_RC=$?
fi
if [ -n "$PU_LOCK" ] && [ "$PU_LOCK_BUSY" -eq 0 ]; then
  pu_lock_mine || warn "the propagation lock $PU_LOCK was no longer this setup.sh's when the post-update hook finished (removed meanwhile): another propagation may have run concurrently."
  pu_lock_release
fi
if [ "$PU_LOCK_BUSY" -eq 1 ]; then
  :
elif [ "$PU_RC" -ne 0 ]; then
  error ""
  error "post_update_hook.sh FAILED (exit $PU_RC) — see its output above. The git hooks are still"
  error "  installed below, but setup.sh will exit 1. No applied ref is recorded and a pending stamp is"
  error "  kept, so re-running setup.sh after fixing the cause retries the propagation."
elif [ "$IS_SUBMODULE" -eq 1 ] && [ -n "$SUB_HEAD" ]; then
  _t="$(mktemp "$STATE_DIR/.constitution-applied-ref.XXXXXX")" && \
    printf 'REL=%s\nREF=%s\n' "$SUB_REL" "$SUB_HEAD" > "$_t" && mv -f "$_t" "$APPLIED_REF" || \
    warn "could not record $APPLIED_REF"
  if [ "$CONSUME_STAMP" -eq 1 ]; then rm -f "$PENDING_STAMP"; fi
fi

# ─── 2d. Cross-agent extension wiring (§11.4.228(D)) ────────────────
# The constitution's extensions (skills/ + plugins/pi-constitution/) are LINKED
# from their ONE canonical source into every agent platform DETECTED on this host
# — a symlink by reference, never a divergent copy (§11.4.228(B)(2)). This is the
# reachability seam: an extension that exists only in the submodule is invisible
# to every agent (§11.4.108 source-present, runtime-absent).
#
# Scope: PROJECT by default — <project>/.pi, <project>/.claude, <project>/.opencode.
# Nothing is written into the operator's HOME (that needs an explicit --scope user).
# Idempotent: STEP 4g of the post-update hook above normally ran it already, so this
# call typically reports already-present; it exists so the wiring also happens when
# that hook is skipped (no submodule, propagation lock busy, hook disabled).
# The same call also re-asserts the DECLARED Pi package set (§11.4.304) by
# delegation: a missing package degrades SILENTLY (the working spinner costs ~40%
# of a core and the session looks STUCK), so drift is repaired and reported here.
# Modes (env AGENT_EXTENSIONS): apply (default) | dry-run | off. --dry-run implies
# dry-run. The installer is the ONE authoritative seam both setup.sh and update.sh
# invoke, resolved from THIS constitution checkout (`$SCRIPT_DIR`) — a consuming
# project inherits it by reference and never carries its own copy (§11.4.177).
# A failure is recorded as a WARNING that is REPLAYED by text in the closing summary
# and counted in SETUP VERDICT (a bare warn would scroll past); set
# AGENT_EXTENSIONS_STRICT=1 to make it fatal (exit 1) AND to make the declared
# REQUIRED Pi package set strict in the same call (§11.4.304).
# When anything was NEWLY installed, a RESTART-REQUIRED notice is printed at the end
# of the run: agents read their extension/command/picker surface only at STARTUP.
AGENT_EXT_RC=0
EXT_RESTART_NOTE=""
_ae_mode=$(printf '%s' "${AGENT_EXTENSIONS:-apply}" | tr 'A-Z' 'a-z')
_exb="$SCRIPT_DIR/agent_extensions/install_agent_extensions.sh"
if [ "$_ae_mode" = off ]; then
  info "AGENT_EXTENSIONS=off — cross-agent extension wiring skipped."
elif [ ! -f "$_exb" ]; then
  # A missing installer means one of TWO different things, and the shared classifier
  # (scripts/lib/agent_wiring_verdict.sh — the ONE place that decides this, §11.4.227)
  # answers which: a checkout that never CARRIED the mechanism (a vendored subset or a
  # fixture) cannot wire anything for an EXTERNAL reason and must not be reported as a
  # defect (§11.4.201(1): a false refusal is as bad as a false pass); a checkout whose
  # git HEAD tracks it while the disk copy is gone is a BROKEN checkout — a DEFECT.
  _ae_mech=UNKNOWN
  _ae_awv="$SCRIPT_DIR/lib/agent_wiring_verdict.sh"
  if [ -r "$_ae_awv" ]; then
    # shellcheck source=lib/agent_wiring_verdict.sh
    . "$_ae_awv"
    _ae_mech=$(CONST_DIR="$SCRIPT_DIR/.." _agent_wiring_missing_mechanism "scripts/agent_extensions/install_agent_extensions.sh")
  fi
  case "$_ae_mech" in
    MISSING-DEFECT)
      hs_warn "agent-extension installer missing from a checkout that TRACKS it: $_exb — broken checkout, extensions stay UNWIRED"
      AGENT_EXT_RC=1 ;;
    *)
      info "agent-extension installer not carried by this checkout ($_exb) — nothing to wire here (§11.4.108); extensions stay unwired on this checkout" ;;
  esac
else
  _exb_args=(--non-interactive)
  [ "$HS_DRY" -eq 1 ] && _ae_mode=dry-run
  [ "$_ae_mode" = dry-run ] && _exb_args+=(--dry-run)
  info "Wiring constitution extensions into the detected agents (mode: $_ae_mode, scope: project)"
  # §11.4.304: AGENT_EXTENSIONS_STRICT must reach the DECLARED (required) Pi package
  # set as well, or "strict wiring" would silently exempt the one set the constitution
  # marks required. Scoped to this call (env prefix), never leaked into the rest of
  # the run. On a single authoritative path: this is the SAME one installer both
  # flows invoke, resolved from THIS (constitution) checkout — never a consumer copy.
  _ae_env=()
  [ "${AGENT_EXTENSIONS_STRICT:-0}" = 1 ] && _ae_env+=(PI_REQUIRED_PACKAGES_STRICT=1)
  _ae_out=$(env ${_ae_env[@]+"${_ae_env[@]}"} bash "$_exb" "${_exb_args[@]}" --project-root "$PROJECT_ROOT" 2>&1) || AGENT_EXT_RC=$?
  while IFS= read -r _l; do [ -n "$_l" ] && info "  $_l"; done <<<"$_ae_out"
  case "$AGENT_EXT_RC" in
    0) info "  -> extensions wired/verified (§11.4.228(D))." ;;
    4) info "  -> no agent platform detected — nothing wired (BLIND, not a pass; nothing to wire on this host)" ;;
    *) hs_warn "install_agent_extensions.sh exited $AGENT_EXT_RC — extensions this checkout is responsible for were NOT wired" ;;
  esac
  # §11.4.304: the DECLARED Pi package set is asserted in the same run (the
  # installer delegates to install_pi_required_packages.sh). A package that was
  # missing is repaired there and the repair is reported here, so drift after an
  # install or an update is never silent; an unsatisfied set is surfaced with the
  # one command that fixes it. A REQUIRED-group failure is loud and, with
  # AGENT_EXTENSIONS_STRICT=1 or PI_REQUIRED_PACKAGES_STRICT=1, non-zero; a failed
  # FETCH stays an honest §11.4.3 SKIP (§11.4.304(D)) and never fails the run.
  if printf '%s\n' "$_ae_out" | grep -q 'PI-PKG.*RESULT.*[[:space:]]installed[[:space:]]'; then
    hs_warn "  -> Pi extension DRIFT repaired during setup (§11.4.304) — see the PI-PKG lines above"
  fi
  if printf '%s\n' "$_ae_out" | grep -q 'PI-PKG.*VERDICT:SKIP'; then
    hs_warn "Pi extension set is NOT satisfied (pi present, a declared package missing) — run: bash $SCRIPT_DIR/agent_extensions/install_pi_required_packages.sh  (§11.4.304)"
  fi
  # A FAILED / BLIND declared-set verdict is a failure of THIS step even when the
  # installer exits 0 (it records the delegate outcome as a RESULT line). BLIND is an
  # unreadable instrument, never a clean pass (§11.4.201). Like every other wiring
  # failure it is fatal only on request (the documented exit contract).
  if printf '%s\n' "$_ae_out" | grep -q 'PI-PKG.*VERDICT:\(FAIL\|BLIND\)'; then
    _ae_pi_v=$(printf '%s\n' "$_ae_out" | sed -n 's/^PI-PKG[[:space:]]*VERDICT:\(FAIL\|BLIND\).*/\1/p' | head -n1)
    [ "$AGENT_EXT_RC" -eq 0 ] && AGENT_EXT_RC=1
    hs_warn "declared REQUIRED Pi extension set: VERDICT:${_ae_pi_v:-FAIL} — a required extension did not install; fix it before relying on Pi (§11.4.304)"
  fi
  # ── RESTART-REQUIRED (§11.4.304(A), §11.4.228(D)) ────────────────────────
  # MEASURED TRAP, the reason this notice exists: agents read the extension /
  # command / picker surface ONCE, at startup. A mid-session install left
  # pi-multi-account INVISIBLE and the operator lost two Claude subscriptions
  # before discovering it. "installed" is not "visible" until the session is
  # restarted, so the count is parsed from the installer's own machine-readable
  # SUMMARY line (never guessed from prose) and echoed at the END of the run.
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
      EXT_RESTART_NOTE="RESTART WOULD BE REQUIRED — $_ae_new extension link(s) would be installed and $_ae_rel relinked (--dry-run wrote NOTHING, so no restart is needed yet)."
    else
      EXT_RESTART_NOTE="RESTART REQUIRED — $_ae_new extension link(s) were NEWLY installed and $_ae_rel relinked.\n  Pi (and every other agent CLI detected) reads its extension/command/picker surface ONCE, at STARTUP:\n  a session that was already running when this run happened will NOT see them.\n  MEASURED TRAP: a mid-session install left pi-multi-account invisible and the operator lost two Claude\n  subscriptions before discovering it. Restart pi (and any open agent session) before using the new\n  commands or pickers (§11.4.304(A))."
    fi
  fi
fi
if [ "$AGENT_EXT_RC" -ne 0 ] && [ "${AGENT_EXTENSIONS_STRICT:-0}" = 1 ]; then
  error "cross-agent extension wiring FAILED (exit $AGENT_EXT_RC) and AGENT_EXTENSIONS_STRICT=1"
  exit 1
fi

# ─── 2e. Pi render budget (§11.4.304) ───────────────────────────────
# The tuning existed but NOTHING invoked it, so every fresh host kept Pi's
# unbounded transcript render cost until a session died of it (§11.4.205: a rule
# with no seam is worse than none). MEASURED: pi CPU 95% -> 38% once applied.
#
# Scope: Pi's OWN settings file (~/.pi/agent/settings.json, or PI_SETTINGS). Pi
# reads its settings from there, so a project-scoped copy would tune nothing —
# this is deliberately the one user-level write setup.sh performs, it touches only
# the two keys the tuner owns (every other key is preserved), it is idempotent,
# and it backs the file up once. Nothing is created when no such file exists, so a
# host that does not run Pi is untouched.
#
# A failure is a WARNING and never fatal — a settings write must not break setup,
# and AGENT_EXTENSIONS_STRICT deliberately does NOT reach here: the CPU safeguard
# is not extension wiring. Opt out with PI_RENDER_BUDGET=off; --dry-run reports
# only (the tuner's --check) and writes nothing.
PI_RB_RC=0
_rb_mode=$(printf '%s' "${PI_RENDER_BUDGET:-apply}" | tr '[:upper:]' '[:lower:]')
_rb_script="$SCRIPT_DIR/agent_extensions/apply_pi_render_budget.sh"
_rb_settings="${PI_SETTINGS:-${HOME:-}/.pi/agent/settings.json}"
if [ "$_rb_mode" = off ] || [ "$_rb_mode" = false ] || [ "$_rb_mode" = 0 ]; then
  info "PI_RENDER_BUDGET=off — Pi render-budget tuning skipped."
elif [ -z "${PI_SETTINGS:-}" ] && [ -z "${HOME:-}" ]; then
  warn "cannot locate Pi settings (HOME unset and PI_SETTINGS unset) — render-budget tuning skipped (§11.4.304)"
elif [ ! -f "$_rb_script" ]; then
  warn "render-budget policy script missing: $_rb_script — Pi keeps its render cost (§11.4.304)"
else
  info "Applying the Pi render-budget tuning (settings: $_rb_settings)"
  # --dry-run must write NOTHING, so the policy is asked to report only. The
  # assignment is scoped to this one call: the caller's environment is untouched.
  if [ "$HS_DRY" -eq 1 ]; then
    _rb_out=$(PI_RENDER_BUDGET=dry-run bash "$_rb_script" 2>&1) || PI_RB_RC=$?
  else
    _rb_out=$(bash "$_rb_script" 2>&1) || PI_RB_RC=$?
  fi
  while IFS= read -r _rb_l; do [ -n "$_rb_l" ] && info "  $_rb_l"; done <<<"$_rb_out"
  if [ "$PI_RB_RC" -ne 0 ]; then
    warn "Pi render-budget tuning did NOT apply (exit $PI_RB_RC) — see the RENDER-BUDGET lines above; setup continues (§11.4.304)"
  fi
fi

# ─── 3. Install git hooks ────────────────────────────────────────────
# Only real git hook names are installed (scripts/hooks/ also holds Claude Code
# guards, test suites and caches that must never land in .git/hooks). A
# consumer hook that differs from ours is BACKED UP before it is replaced:
#   <git-common-dir>/constitution-hook-backup/<UTC timestamp>/<pass>/<name>
# An identical hook is left alone, so a re-run is a no-op.

HOOK_ERRORS=0
CONST_HOOK_NAMES=" "   # names installed by the constitution pass (collision check)

# install_one_hook SRC NAME LABEL [HOOKS_DIR] — scripts/lib/hook_install.sh
# (backup to $BACKUP_ROOT/<stamp>/<label>/<name>, never overwriting a backup;
# a symlink hook is backed up AS A LINK; other file types refused).
install_one_hook() {
  chi_install_hook "$1" "$2" "${3:-constitution}" "${4:-$GIT_HOOKS_DST}" "$BACKUP_ROOT" "$BACKUP_STAMP"
}

# install_hooks_from DIR LABEL
install_hooks_from() {
  local src_dir="$1" label="$2" hook name n=0
  for hook in "$src_dir"/*; do
    [ -f "$hook" ] || continue
    name="$(basename "$hook")"
    if ! cl_is_git_hook_name "$name"; then
      continue
    fi
    if [ "$label" = project ]; then
      case "$CONST_HOOK_NAMES" in
        *" $name "*)
          if ! cmp -s "$hook" "$SCRIPT_DIR/hooks/$name"; then
            error "  $name: hook-name COLLISION — project hook $hook and the constitution hook"
            error "    $SCRIPT_DIR/hooks/$name differ. The constitution hook stays installed;"
            error "    the project hook is NOT installed, and setup exits 1 on every run until"
            error "    this is resolved: rename $hook (e.g. to scripts/git_hooks/$name.project,"
            error "    which is not installed) and call it from your own wrapper, or make it"
            error "    byte-identical to the constitution hook; then re-run setup."
            HOOK_ERRORS=$((HOOK_ERRORS + 1))
            continue
          fi ;;
      esac
    fi
    # recorded even when its install fails: a project hook must never take
    # a constitution hook's name just because the constitution install failed.
    if [ "$label" = constitution ]; then CONST_HOOK_NAMES="$CONST_HOOK_NAMES$name "; fi
    if install_one_hook "$hook" "$name" "$label"; then
      n=$((n + 1))
    else
      HOOK_ERRORS=$((HOOK_ERRORS + 1))
    fi
  done
  info "$n $label git hook(s) in place"
}

info ""
info "Installing constitution git hooks into $GIT_HOOKS_DST"

# A hooks dir holding TRACKED files (core.hooksPath at a committed dir, or a
# .git/hooks SYMLINKED into the work tree; physical path): installing writes
# into tracked files (differing ones are backed up first).
if chi_tracked_hooks_dir "$PROJECT_ROOT" "$GIT_HOOKS_DST"; then
  warn "the git hooks dir (core.hooksPath / .git/hooks) $GIT_HOOKS_DST resolves to $CHI_TRACKED_PHYS, a directory TRACKED by the project:"
  warn "  installing hooks there modifies TRACKED files — review 'git status' before committing."
fi

if ! mkdir -p "$GIT_HOOKS_DST"; then
  error "cannot create the git hooks dir $GIT_HOOKS_DST"
  exit 1
fi
if [ -d "$SCRIPT_DIR/hooks" ]; then
  install_hooks_from "$SCRIPT_DIR/hooks" "constitution"
else
  warn "No hooks source dir: $SCRIPT_DIR/hooks"
fi

# ─── 3b. Pending-update consumer in the constitution SUBMODULE ───────

if [ "$IS_SUBMODULE" -ne 1 ]; then
  warn "the constitution at $CONST_DIR is not a submodule (gitlink) of $PROJECT_ROOT:"
  warn "  the pending-update consumer hook was NOT installed; after a 'git pull' that moves the"
  warn "  constitution, run its scripts/post_update_hook.sh from the project root by hand."
elif [ ! -f "$CONSUMER_SRC" ]; then
  warn "No consumer hook source: $CONSUMER_SRC"
elif [ "$SUB_HOOKS_OK" -ne 1 ]; then
  warn "the constitution submodule's hooks dir $SUB_HOOKS_DST is outside its own git dir ($_sub_why):"
  warn "  the pending-update consumer hook was NOT installed there (never, even with --allow-global-hooks-path);"
  warn "  after a 'git pull' run post_update_hook.sh from the project root by hand."
else
  info ""
  info "Installing the pending-update consumer into the submodule hooks dir $SUB_HOOKS_DST"
  if [ -z "$SUB_HOOKS_DST" ] || ! mkdir -p "$SUB_HOOKS_DST"; then
    error "  cannot resolve or create the submodule hooks dir"; HOOK_ERRORS=$((HOOK_ERRORS + 1))
  elif ! install_one_hook "$CONSUMER_SRC" post-checkout submodule "$SUB_HOOKS_DST"; then
    HOOK_ERRORS=$((HOOK_ERRORS + 1))
  fi
fi

# ─── 4. Install project-level git hooks (project-side) ───────────────

PROJECT_HOOKS="$PROJECT_ROOT/scripts/git_hooks"
if [ -d "$PROJECT_HOOKS" ]; then
  info ""
  info "Installing project-level git hooks"
  install_hooks_from "$PROJECT_HOOKS" "project"
fi

# ─── 5. Upstream sync (opt-in; scripts/sync/sync_all_upstreams.sh) ───

SYNC_RC=0
if [ -f "$SCRIPT_DIR/sync/sync_step_lib.sh" ]; then
  info ""
  info "Upstream sync: $SYNC_UPSTREAMS"
  # shellcheck source=sync/sync_step_lib.sh
  . "$SCRIPT_DIR/sync/sync_step_lib.sh"
  sync_step "$SYNC_UPSTREAMS" "$PROJECT_ROOT" "$SCRIPT_DIR/sync/sync_all_upstreams.sh" || SYNC_RC=1
  if [ "$SYNC_RC" -ne 0 ]; then
    error "upstream sync (apply) FAILED: see the report above; nothing was pushed or committed."
  elif [ "${SYNC_STEP_VERDICT:-}" = INTERRUPTED ]; then
    SYNC_RC=1  # stopped by a signal: setup did not finish its sync step (the report records what moved)
    error "upstream sync was INTERRUPTED (exit 8): see the report above; re-run setup.sh to finish."
  fi
fi

if [ "$HOOK_ERRORS" -ne 0 ]; then
  error "$HOOK_ERRORS git hook(s) could not be installed — see above."
fi
if [ "$PU_LOCK_BUSY" -eq 1 ]; then
  error "post_update_hook.sh was NOT run (the propagation lock is busy): setup is INCOMPLETE — re-run setup.sh when no other propagation runs."
elif [ "$PU_RC" -ne 0 ]; then
  error "post_update_hook.sh failed (exit $PU_RC): setup is INCOMPLETE — fix the cause reported above and re-run setup.sh."
fi
if [ "$HOOK_ERRORS" -ne 0 ] || [ "$PU_RC" -ne 0 ] || [ "$SYNC_RC" -ne 0 ]; then
  exit 1
fi

# §11.4.177: every project this setup touches gets its release shim. Non-fatal; the reason is printed.
_shim_helper="$SCRIPT_DIR/release/ensure_release_shim.sh"
if [ -x "$_shim_helper" ]; then
    bash "$_shim_helper" "$PROJECT_ROOT" || info "WARNING: release shim not installed; re-run: bash $_shim_helper $PROJECT_ROOT"
fi

info ""
info "Constitution setup complete."
info "Hooks installed. Re-run after every constitution submodule update."

# __HELIX_SETUP_SH_END__ (a truncated download lacks this last line; scripts/install.sh checks for it)
