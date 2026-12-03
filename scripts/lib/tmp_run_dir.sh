#!/usr/bin/env bash
# scripts/lib/tmp_run_dir.sh — one per-run temp directory, removed on every exit path.
#
# Purpose (TMP-LEAK-07, docs/jev/MASTER_TODO.md): a script or test that calls `mktemp -d`
# many times (often inside `$(...)`, where a registration array is lost) and relies on
# `trap ... EXIT` leaks directories whenever it is killed or a subshell hides the path.
# This helper creates ONE run directory, points TMPDIR at it, and removes it on EXIT,
# INT, TERM and HUP. Every mktemp in the script and in its children (including a child
# later killed by SIGKILL) then allocates inside that one directory, so the single
# removal reclaims all of it.
#
# Usage (source, never execute):
#   . "$REPO/scripts/lib/tmp_run_dir.sh"
#   tmp_run_dir_init <prefix>        # sets and exports TMP_RUN_DIR, exports TMPDIR=$TMP_RUN_DIR
#   ... mktemp -d ...                # lands inside $TMP_RUN_DIR
#   tmp_run_dir_cleanup              # optional early removal (also runs from the traps)
#
# SUPPORTED-SHELL CONTRACT (round 4, S-5): BASH ONLY.
#   * bash >= 4 is the verified target (bash 5.3 is what the test suite runs on).
#   * A non-bash shell (dash, busybox sh, ...) cannot use this library: sourcing it prints a diagnostic on
#     stderr and returns 1 BEFORE any bash-only syntax is parsed (no run dir is created, nothing is chained).
#   * bash < 4 (no $BASHPID, e.g. macOS /bin/bash 3.2) is UNCONFIRMED (no such bash on the development host; the
#     missing-$BASHPID path was exercised only by `unset BASHPID`). There the signal is re-raised through a
#     direct `sh -c 'kill -s SIG "$PPID"'` child (PPID is the current shell instance); if even that cannot kill
#     the process, a diagnostic is printed on stderr and the process exits 128+N: the behaviour difference is
#     announced, never silent. Whether `$(trap -p EXIT)` shows the CURRENT shell's trap on bash 3.2 is also
#     UNCONFIRMED; if it does not, a caller EXIT trap installed before init is not chained there.
#
# Caller traps. An EXIT trap that already exists in THIS shell when tmp_run_dir_init runs is chained (ours first,
# then the caller's). INT/TERM/HUP traps are REPLACED by ours (not chained). On INT/TERM/HUP the EXIT trap in force
# at that moment is run (in a subshell, so an `exit` inside it cannot skip the re-raise) before the process
# re-raises the signal and dies BY it. A script that installs its own EXIT trap AFTER init must call
# tmp_run_dir_cleanup from it. Honest limits (P-c): on the signal path the caller's trap runs in a subshell, so it
# sees variables but its own state changes do not reach the dying shell; the chained trap runs with `errexit`
# restored to the caller's setting, as plain bash would run it; a post-init caller trap that is itself
# interrupted by a second signal may run twice (S-8, tracked).
#
# Structural properties (round 4):
#   * OWNERSHIP (S-1): the INT/TERM/HUP traps are installed BEFORE the EXIT trap is read. In a subshell bash shows
#     the PARENT's EXIT trap to `trap -p` until the subshell sets any trap of its own; reading it first would chain
#     (and later EXECUTE) a trap that belongs to another shell instance. After setting any trap only a trap this
#     shell instance really installed is visible. The installing instance is recorded (_TMP_RUN_DIR_OWNER) and both
#     handlers refuse to act in any other instance.
#   * errexit (S-2): the handlers switch errexit off for their own work and give the chained trap an exit status
#     through an `if (exit N); then ...; else ...; fi` (a condition is exempt from errexit), so a `set -e` caller
#     still has its trap run on every non-zero exit and on every signal.
#   * re-entrancy (S-3): the run dir path is forgotten only AFTER the removal finished, the removal is retried,
#     and a handler entered while another cleanup is mid-flight ignores further INT/TERM/HUP while it finishes the
#     removal synchronously, then runs the chain ONCE (it takes the pending chain; the interrupted outer handler
#     never resumes because the process dies by the signal).
#   * POSIX mode (S-4): `trap -p` prints `-` for "no trap" there; that is treated as no trap.
#   * relative TMPDIR (S-6): made absolute at init (or init fails loudly); a cleanup that cannot remove the run
#     dir says so on stderr, it is never silent.
# SIGKILL cannot be trapped: the run directory then survives, but it is ONE directory under the original TMPDIR
# instead of hundreds. Removal uses safe_rm_rf (§11.4.287) on the "${TMP_RUN_DIR:?}"-guarded path, with TMPDIR
# restored first (safe_rm_rf refuses to delete the temp root itself).
# shellcheck shell=bash

# Shell contract guard: POSIX syntax only up to here, so a non-bash shell gets a clear message, not a parse error.
if [ -z "${BASH_VERSION:-}" ]; then
  echo "tmp_run_dir.sh: this library supports bash only (sourced by a non-bash shell); no run dir was created and no cleanup is armed" >&2
  return 1 2>/dev/null || exit 1
fi

# guardrails:allow §11.4.287 class U: eval of the CALLER's own EXIT-trap text (read from `trap -p`) is the point of the chain; no deletion target is built from it, the removal path is the mktemp-made TMP_RUN_DIR

# S-7: sourcing twice in one shell must not forget the first run dir or its chained caller trap.
if [ -n "${_TMP_RUN_DIR_LOADED:-}" ]; then return 0; fi
_TMP_RUN_DIR_LOADED=1   # deliberately NOT exported: a child process loads its own copy

_TMP_RUN_DIR_LIB="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=safe_rm.sh
. "$_TMP_RUN_DIR_LIB/safe_rm.sh"

TMP_RUN_DIR=""
_TMP_RUN_DIR_OLD_TMPDIR=""
_TMP_RUN_DIR_BASE=""
_TMP_RUN_DIR_PREV_EXIT=""
_TMP_RUN_DIR_OWNER=""

# Removal of the run dir. The path is cleared only after the dir is gone (S-3): a handler that interrupts this
# function finds the path still set and finishes the job. Retried: an interrupt that killed `rm` part-way (a group
# signal reaches rm too) leaves a partial tree that the next attempt removes.
tmp_run_dir_cleanup() {
  local d="${TMP_RUN_DIR:-}" i
  [ -n "$d" ] || return 0
  # safe_rm_rf refuses to delete the temp root itself and wants an ABSOLUTE TMPDIR: during the removal TMPDIR is the
  # absolute parent of the run dir; the caller's original value (possibly relative, S-6) is restored afterwards.
  export TMPDIR="${_TMP_RUN_DIR_BASE:-/tmp}"
  for i in 1 2 3; do
    [ -d "$d" ] || break
    safe_rm_rf "${d:?}" >/dev/null 2>&1
  done
  if [ -d "$d" ]; then
    echo "tmp_run_dir: could not remove run dir $d (left behind); reason follows" >&2
    safe_rm_rf "${d:?}" >/dev/null   # stderr visible: a refusal names its rule
  fi
  TMP_RUN_DIR=""
  if [ -n "${_TMP_RUN_DIR_OLD_TMPDIR:-}" ]; then export TMPDIR="$_TMP_RUN_DIR_OLD_TMPDIR"; else unset TMPDIR; fi
  return 0
}

# The command text of the EXIT trap currently in force in THIS shell ("" when none). `trap -p` prints
# `trap -- 'cmd' EXIT`; the eval/set splits it back into words (cmd is the 3rd word after `trap --`). POSIX mode
# prints `trap -- - EXIT` for "none": `-` is no trap (S-4).
_tmp_run_dir_exit_trap_cmd() {
  local out cmd
  out="$(trap -p EXIT)"
  [ -n "$out" ] || return 0
  eval "set -- $out"
  cmd="${3:-}"
  if [ "$cmd" = "-" ]; then cmd=""; fi
  printf '%s' "$cmd"
}

# Re-raise a signal on THIS shell instance so the process really dies BY it. $BASHPID, never $$ (N1: inside
# ( ... ), $( ... ) or a pipeline stage $$ is the PARENT shell's pid). Without $BASHPID (bash < 4) a direct `sh`
# child kills its PPID, which is the current shell instance (S-5).
_tmp_run_dir_reraise() { # <NAME>
  if [ -n "${BASHPID:-}" ]; then
    kill -s "$1" "$BASHPID"
  else
    sh -c 'kill -s "$0" "$PPID"' "$1"
  fi
}

# EXIT trap installed by init: our cleanup, then the caller's own EXIT trap that was in place at init time
# (N2: chained, never replaced), with the original exit status visible to it and preserved after. errexit is off
# for our own work (S-2) and handed back to the caller's setting for the chained trap, as plain bash would run it.
_tmp_run_dir_exit() {
  local rc=$? had_e=0 prev
  case $- in *e*) had_e=1;; esac
  set +e
  # S-1: act only in the shell instance that installed us
  if [ "${BASHPID:-$$}" != "${_TMP_RUN_DIR_OWNER:-}" ]; then return "$rc"; fi
  tmp_run_dir_cleanup
  prev="$_TMP_RUN_DIR_PREV_EXIT"; _TMP_RUN_DIR_PREV_EXIT=""
  if [ -n "$prev" ]; then
    if [ "$had_e" = 1 ]; then set -e; fi
    if (exit "$rc"); then eval "$prev"; else eval "$prev"; fi
  fi
  return "$rc"
}

# Clean up, run the EXIT trap that is in force NOW (ours, whose only extra work is the chain, or one the caller
# installed after init), then RE-RAISE the signal so the process dies BY it. Swallowing it with `exit 128+N`
# would make the parent believe the child finished normally: bash only stops a `for`/`while` loop on Ctrl-C when
# the foreground child died of SIGINT (F1, independent review 2026-12-03).
# S-3: further INT/TERM/HUP are ignored while the removal is finished, so a second signal cannot interrupt it.
# The pending chain is TAKEN here (cleared in this shell), so even when this handler interrupted an outer
# _tmp_run_dir_exit that never resumes, the caller's trap runs exactly once.
# The caller's trap runs in a subshell so that an `exit` inside it cannot skip the re-raise.
_tmp_run_dir_on_signal() { # <NAME: INT|TERM|HUP> <number>
  local had_e=0 ecmd prev
  case $- in *e*) had_e=1;; esac
  set +e
  if [ "${BASHPID:-$$}" = "${_TMP_RUN_DIR_OWNER:-}" ]; then
    trap '' INT TERM HUP
    ecmd="$(_tmp_run_dir_exit_trap_cmd)"
    prev="$_TMP_RUN_DIR_PREV_EXIT"; _TMP_RUN_DIR_PREV_EXIT=""
    tmp_run_dir_cleanup
    trap - EXIT INT TERM HUP
    if [ "$ecmd" = "_tmp_run_dir_exit" ]; then ecmd="$prev"; fi   # ours = cleanup (done) + chain: run the chain itself
    if [ -n "$ecmd" ]; then
      if [ "$had_e" = 1 ]; then set -e; fi
      ( if (exit $((128 + $2))); then eval "$ecmd"; else eval "$ecmd"; fi )
      set +e
    fi
  else
    trap - EXIT INT TERM HUP   # a foreign instance never touches the owner's run dir
  fi
  _tmp_run_dir_reraise "$1"
  # reached only if the signal did not terminate us (blocked/ignored, or no way to signal ourselves): say so, never silently
  echo "tmp_run_dir: could not re-raise SIG$1 (signal blocked or ignored?); exiting with status $((128 + $2)) instead - a parent shell will NOT see death by signal" >&2
  exit $((128 + $2))
}

tmp_run_dir_init() {
  local prefix="${1:-run}" base abs cur
  [ -z "${TMP_RUN_DIR:-}" ] || return 0   # idempotent: one run dir per process
  base="${TMPDIR:-/tmp}"
  case "$base" in
    /*) ;;
    *) # S-6: a relative TMPDIR would make the removal refuse (safe_rm_rf wants an absolute path) and leak every run
       abs="$(cd "$base" 2>/dev/null && pwd -P)" || { echo "tmp_run_dir: TMPDIR '$base' is relative and is not a directory" >&2; return 1; }
       base="$abs" ;;
  esac
  _TMP_RUN_DIR_OLD_TMPDIR="${TMPDIR:-}"
  _TMP_RUN_DIR_BASE="${base%/}"
  # S-1 + S-9: signal traps FIRST (setting any trap drops a parent's display-inherited EXIT trap in a subshell),
  # then read the EXIT trap this instance really owns, then install ours, then allocate the directory.
  trap '_tmp_run_dir_on_signal INT 2' INT
  trap '_tmp_run_dir_on_signal TERM 15' TERM
  trap '_tmp_run_dir_on_signal HUP 1' HUP
  cur="$(_tmp_run_dir_exit_trap_cmd)"
  # a caller trap installed BEFORE init is chained, not lost; our own trap from an earlier init is not "a caller trap"
  if [ "$cur" != "_tmp_run_dir_exit" ]; then _TMP_RUN_DIR_PREV_EXIT="$cur"; fi
  _TMP_RUN_DIR_OWNER="${BASHPID:-$$}"
  trap _tmp_run_dir_exit EXIT
  TMP_RUN_DIR="$(mktemp -d "${base%/}/${prefix}.XXXXXX")" || {
    echo "tmp_run_dir: mktemp failed" >&2; TMP_RUN_DIR=""
    trap - INT TERM HUP
    if [ -n "${_TMP_RUN_DIR_PREV_EXIT:-}" ]; then trap -- "$_TMP_RUN_DIR_PREV_EXIT" EXIT; else trap - EXIT; fi
    _TMP_RUN_DIR_PREV_EXIT=""
    return 1
  }
  export TMP_RUN_DIR
  export TMPDIR="$TMP_RUN_DIR"
  return 0
}
