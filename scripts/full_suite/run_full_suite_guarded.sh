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
# Usage:    scripts/full_suite/run_full_suite_guarded.sh [run_full_suite.py args...]
# Inputs:   HEAVY_SUITE_SLOTS (default 2), HEAVY_SUITE_WAIT_S (default 900);
#           all other arguments are passed through verbatim to run_full_suite.py.
# Outputs:  the suite's own output, unchanged.
# Exit:     0-124 from the suite; 75 if no heavy-suite slot freed up in time
#           (EX_TEMPFAIL — "host busy, retry later", NOT a suite failure);
#           2 on a limiter configuration error.
# Side-effects: creates/removes a slot directory under the lock root.
# Dependencies: bash 4+, flock(1), python3.
# Cross-references: scripts/lib/heavy_suite_slot.sh, §12.6, §12.11, §12.12,
#           §11.4.225, §11.4.40, docs/research/tui_glitch_root_cause.md
# Last verified: 2026-12-06
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"

# shellcheck source=../lib/heavy_suite_slot.sh
. "$ROOT/scripts/lib/heavy_suite_slot.sh"

heavy_suite_acquire "run_full_suite" || {
  rc=$?
  # 75 = refused under host pressure; 2 = limiter misconfiguration. Both are
  # "did not run", and neither must ever be mistaken for a suite verdict.
  printf 'run_full_suite_guarded: NOT RUN (slot %s)\n' \
    "$([ "$rc" -eq 75 ] && echo refused || echo config-error)" >&2
  exit "$rc"
}

# Release the slot when the suite finishes, preserving its exit status.
exec python3 "$ROOT/scripts/full_suite/run_full_suite.py" "$@"
