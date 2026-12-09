#!/usr/bin/env bash
# Purpose:  Recommended entry point for the §11.4.40 full suite. Acquires a
#           heavy-suite slot BEFORE starting the suite, so the host can never be
#           driven into memory direct reclaim by several suites at once.
#
#           ROOT CAUSE (measured 2026-12-06, docs/research/tui_glitch_root_cause.md):
#           the operator's TUI froze. CPU was ruled out (nr_throttled=0,
#           cpu.max=max, cpu PSI full=0.00). The mechanism was MEMORY direct
#           reclaim: pgsteal_direct=11710, allocstall_movable=39. Direct reclaim
#           makes the ALLOCATING thread steal pages, and a TUI redraw allocates,
#           so the TUI thread did kernel page-reclaim mid-frame. Concurrent
#           multi-GB suites were the driver.
#
# Usage:    run_full_suite_guarded.sh [heavy-suite args...]
#
#           UNIVERSALITY (§11.4.17): this wrapper ships in the constitution
#           submodule and is inherited BY REFERENCE, so it must work out of the
#           box for EVERY consuming project. The heavy suite's entry point is
#           therefore CONSUMER DATA, never a hardcoded literal:
#             HEAVY_SUITE_ENTRY  command to run under the slot (default: the
#                                repo's own scripts/full_suite/run_full_suite.py)
#             HEAVY_SUITE_LABEL  name recorded as the slot owner (default "heavy-suite")
#           A consumer whose suite lives elsewhere sets HEAVY_SUITE_ENTRY and the
#           wrapper works unchanged. The default is a default, not an assumption.
#
# Inputs:   HEAVY_SUITE_SLOTS (default 2), HEAVY_SUITE_WAIT_S (default 900),
#           HEAVY_SUITE_ENTRY, HEAVY_SUITE_LABEL; all positional arguments are
#           passed through verbatim to the entry point.
# Outputs:  the suite's own output, unchanged.
# Exit:     0-124 from the suite; 75 if no heavy-suite slot freed up in time
#           (EX_TEMPFAIL — "host busy, retry later", NOT a suite failure);
#           2 on a limiter configuration error.
# Side-effects: creates/removes a slot directory under the lock root.
# Dependencies: bash 4+, flock(1), python3.
# Cross-references: scripts/lib/heavy_suite_slot.sh, §12.6, §12.11, §12.12,
#           §11.4.225, §11.4.40, docs/research/tui_glitch_root_cause.md
# Last verified: 2026-12-06
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# ROOT discovery by MARKER, not by counting '../..'. Counting parent components
# bakes in an assumption about where this file sits, so a consumer that places it
# at a different depth silently resolves the WRONG root (measured: copied to
# <proj>/scripts/ it resolved one level ABOVE the project and could not find the
# limiter). Walk up until a directory that actually contains the marker is found.
ROOT=""
d="$HERE"
while [ -n "$d" ] && [ "$d" != "/" ]; do
  if [ -f "$d/scripts/lib/heavy_suite_slot.sh" ] || [ -e "$d/.git" ]; then
    ROOT="$d"
    break
  fi
  d="$(dirname "$d")"
 done
[ -n "$ROOT" ] || ROOT="$HERE"

# Consumer DATA (§11.4.17 / §11.4.35): the entry point is configurable so this
# wrapper is reusable by any project that incorporates the constitution.
ENTRY="${HEAVY_SUITE_ENTRY:-}"
if [ -z "$ENTRY" ]; then
  for cand in \
    "$ROOT/scripts/full_suite/run_full_suite.py" \
    "$ROOT/scripts/run_full_suite.py" \
    "$ROOT/run_full_suite.py"; do
    [ -f "$cand" ] && { ENTRY="$cand"; break; }
  done
fi
if [ -z "$ENTRY" ]; then
  printf 'run_full_suite_guarded: no heavy-suite entry point found.\n' >&2
  printf '  Set HEAVY_SUITE_ENTRY to your project suite command.\n' >&2
  printf '  Looked for: scripts/full_suite/run_full_suite.py, scripts/run_full_suite.py, run_full_suite.py\n' >&2
  exit 2
fi
LABEL="${HEAVY_SUITE_LABEL:-heavy-suite}"

# Locate the limiter relative to the discovered root; if the consumer vendored
# it elsewhere, allow HEAVY_SUITE_SLOT to point at it directly.
SLOT_LIB="${HEAVY_SUITE_SLOT:-$ROOT/scripts/lib/heavy_suite_slot.sh}"
if [ ! -f "$SLOT_LIB" ]; then
  # last resort: the limiter may sit beside this script
  [ -f "$HERE/heavy_suite_slot.sh" ] && SLOT_LIB="$HERE/heavy_suite_slot.sh"
fi
if [ ! -f "$SLOT_LIB" ]; then
  printf 'run_full_suite_guarded: limiter not found at %s\n' "$SLOT_LIB" >&2
  printf '  Set HEAVY_SUITE_SLOT to scripts/lib/heavy_suite_slot.sh in your project.\n' >&2
  exit 2
fi
# shellcheck source=../lib/heavy_suite_slot.sh
. "$SLOT_LIB"

heavy_suite_acquire "$LABEL" || {
  rc=$?
  # 75 = refused under host pressure; 2 = limiter misconfiguration. Both are
  # "did not run", and neither must ever be mistaken for a suite verdict.
  printf 'run_full_suite_guarded: NOT RUN (slot %s)\n' \
    "$([ "$rc" -eq 75 ] && echo refused || echo config-error)" >&2
  exit "$rc"
}

# Release the slot when the suite finishes, preserving its exit status.
# $ENTRY is deliberately unquoted: it is a COMMAND (possibly "python3 path"),
# not a single path, so word splitting is the intent here.
# shellcheck disable=SC2086
exec $ENTRY "$@"
