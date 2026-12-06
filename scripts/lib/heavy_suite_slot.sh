#!/usr/bin/env bash
# Purpose:  Bound how many HEAVY suites (full-suite runs, mutation sweeps, build+test
#           rounds) may run CONCURRENTLY on this host, so a bursty agent fleet cannot
#           drive the kernel into memory direct reclaim and freeze the operator's TUI.
#
#           ROOT CAUSE this addresses (measured 2026-12-06, see
#           docs/research/tui_glitch_root_cause.md): the TUI glitch is NOT CPU
#           throttling (nr_throttled=0, cpu.max=max) and NOT agent count alone — a
#           light fleet of 7 agents holds memory PSI `full` at 0.00. The stall appears
#           when many agents each run a multi-GB test suite simultaneously. Direct
#           reclaim makes the ALLOCATING thread steal pages, and a TUI redraw
#           allocates, so the TUI thread does kernel reclaim mid-frame.
#
# Usage:    source scripts/lib/heavy_suite_slot.sh
#           heavy_suite_acquire "<name>"   # blocks until a slot is free, or exits 75
#           heavy_suite_release            # idempotent
#           heavy_suite_status             # prints used/limit/waiters
#
# Inputs:   HEAVY_SUITE_SLOTS  max concurrent heavy suites (default 2, DATA per §11.4.35)
#           HEAVY_SUITE_WAIT_S seconds to wait for a slot before refusing (default 900)
#           HEAVY_SUITE_LOCK_DIR override lock directory (default $XDG_RUNTIME_DIR or /tmp)
#
# Outputs:  stderr notices; exit 75 (EX_TEMPFAIL) when no slot frees up in time, so a
#           caller can distinguish "refused due to host pressure" from a test failure.
#
# Side-effects: creates and removes a slot directory under the lock dir; installs an
#           EXIT/INT/TERM trap to release the slot, so a crashed suite cannot leak one.
#
# Dependencies: bash 4+, flock(1), coreutils mkdir/rmdir.
#
# Cross-references: §12.6 memory ceiling, §12.12 thread headroom, §11.4.225 quota/throttle
#           telemetry, §11.4.201 conservative-safe refusal, docs/research/tui_glitch_root_cause.md
#
# Last verified: 2026-12-06 against tests/lib/test_heavy_suite_slot.sh
set -uo pipefail

HEAVY_SUITE_SLOTS="${HEAVY_SUITE_SLOTS:-2}"
HEAVY_SUITE_WAIT_S="${HEAVY_SUITE_WAIT_S:-900}"
_HEAVY_LOCK_DIR="${HEAVY_SUITE_LOCK_DIR:-${XDG_RUNTIME_DIR:-/tmp}}"
_HEAVY_ROOT="${_HEAVY_LOCK_DIR}/helix-heavy-suite-slots"
_HEAVY_HELD=""

# Refuse a nonsensical limit rather than silently behave as unbounded.
case "$HEAVY_SUITE_SLOTS" in
  ''|*[!0-9]*)
    printf 'heavy_suite_slot: HEAVY_SUITE_SLOTS=%q is not a positive integer\n' "$HEAVY_SUITE_SLOTS" >&2
    return 2 2>/dev/null || exit 2 ;;
esac
if [ "$HEAVY_SUITE_SLOTS" -lt 1 ]; then
  printf 'heavy_suite_slot: HEAVY_SUITE_SLOTS must be >= 1, got %s\n' "$HEAVY_SUITE_SLOTS" >&2
  return 2 2>/dev/null || exit 2
fi

# Print a machine-readable one-liner of current occupancy.
heavy_suite_status() {
  local used=0 d
  if [ -d "$_HEAVY_ROOT" ]; then
    for d in "$_HEAVY_ROOT"/slot-*; do [ -d "$d" ] && used=$((used + 1)); done
  fi
  printf 'HEAVY_SUITES used=%d limit=%d\n' "$used" "$HEAVY_SUITE_SLOTS"
}

heavy_suite_release() {
  [ -n "$_HEAVY_HELD" ] || return 0
  # The slot dir holds an `owner` file, so rmdir alone would fail on a non-empty
  # directory and LEAK the slot forever — the worst failure mode for a limiter.
  # Remove our own ownership file first, then the (now empty) directory.
  [ -f "$_HEAVY_HELD/owner" ] && rm -f "$_HEAVY_HELD/owner" 2>/dev/null
  [ -d "$_HEAVY_HELD" ] && rmdir "$_HEAVY_HELD" 2>/dev/null
  # Verify the slot is genuinely gone; if not, force it (it is our own dir
  # under our own lock root, so this cannot touch anything else).
  [ -d "$_HEAVY_HELD" ] && rm -rf "${_HEAVY_HELD:?}" 2>/dev/null
  _HEAVY_HELD=""
  return 0
}

heavy_suite_acquire() {
  local name="${1:-heavy}"
  mkdir -p "$_HEAVY_ROOT" 2>/dev/null || {
    printf 'heavy_suite_slot: cannot create %s\n' "$_HEAVY_ROOT" >&2
    return 2
  }
  local waited=0 poll=2 slot candidate

  # Serialise the CLAIM itself with flock so two suites cannot both see "one free".
  while :; do
    candidate=""
    exec 9>"$_HEAVY_ROOT/.claim.lock" || return 2
    if flock -w 30 9; then
      for slot in $(seq 1 "$HEAVY_SUITE_SLOTS"); do
        if mkdir "$_HEAVY_ROOT/slot-$slot" 2>/dev/null; then
          candidate="$_HEAVY_ROOT/slot-$slot"
          break
        fi
      done
      # Record the owner INSIDE the slot so status can name the holder. Only
      # write when a slot was actually claimed; a missing candidate is a normal
      # contention outcome, not an error (previously this wrote to the nonsense
      # path /dev/null/owner and printed a spurious 'Not a directory').
      if [ -n "$candidate" ]; then
        printf '%s\n' "$$ $name" > "$candidate/owner" 2>/dev/null || true
      fi
    fi
    flock -u 9 2>/dev/null || true
    # §11.4.67(6) FOOTGUN, caught live in this file: a COMMAND-LESS `exec` applies
    # every redirection on its line to the CURRENT shell permanently. The earlier
    # `exec 9>&- 2>/dev/null` therefore redirected this shell's STDERR to /dev/null
    # for the rest of its life, so the REFUSED diagnostic was written into the bit
    # bucket while the caller saw a bare exit 75 with no explanation. Brace-scope
    # the side redirection so only the exec is affected.
    { exec 9>&-; } 2>/dev/null || true

    if [ -n "$candidate" ]; then
      _HEAVY_HELD="$candidate"
      # CRITICAL: preserve the exit status across the release trap. A bare
      # `trap 'heavy_suite_release' EXIT` runs on subshell exit and its
      # `return 0` OVERWRITES this function's status, so a REFUSED acquire
      # (75) surfaced to the caller as success — a limiter reporting
      # "acquired" when it refused is a false pass (§11.4.201).
      trap 'rc=$?; heavy_suite_release; exit $rc' EXIT INT TERM
      printf 'heavy_suite_slot: acquired %s for %s\n' "$(basename "$candidate")" "$name" >&2
      return 0
    fi

    if [ "$waited" -ge "$HEAVY_SUITE_WAIT_S" ]; then
      printf 'heavy_suite_slot: REFUSED %s after %ss — all %s slots busy (host pressure guard)\n' \
        "$name" "$waited" "$HEAVY_SUITE_SLOTS" >&2
      return 75
    fi
    sleep "$poll"
    waited=$((waited + poll))
  done
}
