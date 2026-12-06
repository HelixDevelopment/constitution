# shellcheck shell=bash
# scripts/pr/lib/lock.sh -- per-repository+task exclusive lock of the delivery engine (sourced; never executed).
#
# Purpose
#   Two agents delivering the same task at the same time would create two branches or two pull requests. The
#   engine takes ONE exclusive lock keyed on (repository slug, task id) before it mutates anything, and a second
#   run exits 7 LOCKED instead of interleaving (11.4.176 exactly-once claim, 11.4.119 single resource owner).
#
# Inputs
#   the lock directory: <journal dir>/.locks
#   PR_LOCK_WAIT_S  how long a second run waits for the lock before giving up (default 0: fail fast)
#
# Outputs
#   pr_lock_acquire KEY   status 0 when the lock was taken, 7 when another LIVE holder owns it
#   pr_lock_release KEY   idempotent: releasing a lock you do not hold is a no-op
#   pr_lock_holder KEY    prints the holder pid when the lock is held, nothing otherwise
#
# Side-effects
#   Creates and removes one directory per key. A lock whose recorded pid is provably dead is REAPED
#   (11.4.180: liveness proven with kill -0, never assumed from age); a lock whose holder is alive is never
#   stolen, and an unreadable lock file is treated as HELD (conservative, 11.4.201(4)).
#
# Cross-references
#   docs/scripts/pr_deliver.md, 11.4.176, 11.4.119, 11.4.180.
#
# Classification: universal (11.4.17).

PR_LOCK_HELD=""

pr_lock_path() { printf '%s/.locks/%s.lock' "$(pr_journal_dir)" "$1"; }

pr_lock_holder() {
  local p
  p="$(pr_lock_path "$1")"
  [ -f "$p/pid" ] || return 1
  local pid
  pid="$(cat "$p/pid" 2>/dev/null)"
  [ -n "$pid" ] || return 1
  printf '%s' "$pid"
}

# pr_lock_acquire KEY -> 0 taken / 7 held by a live process
pr_lock_acquire() {
  local key="$1" p wait_s="${PR_LOCK_WAIT_S:-0}" i=0 pid
  p="$(pr_lock_path "$key")"
  mkdir -p "$(dirname "$p")" 2>/dev/null || true
  while :; do
    if mkdir "$p" 2>/dev/null; then
      printf '%s\n' "$$" >"$p/pid"
      printf '%s\n' "$key" >"$p/key"
      PR_LOCK_HELD="$key"
      return 0
    fi
    # held: prove liveness before deciding anything
    if pid="$(pr_lock_holder "$key")"; then
      if kill -0 "$pid" 2>/dev/null; then
        if [ "$i" -lt "$wait_s" ]; then sleep 1; i=$((i + 1)); continue; fi
        return 7
      fi
      # provably dead: reap, then retry once
      pr_say "lock: reaping the stale lock of a dead holder (pid $pid)"
      rm -rf -- "${p:?must be non-empty}" 2>/dev/null || true
      continue
    fi
    # a lock directory with no readable pid: treat as HELD (never steal an unreadable lock)
    return 7
  done
}

pr_lock_release() {
  local key="${1:-$PR_LOCK_HELD}" p pid
  [ -n "$key" ] || return 0
  p="$(pr_lock_path "$key")"
  pid="$(cat "$p/pid" 2>/dev/null || true)"
  if [ "$pid" = "$$" ]; then rm -rf -- "${p:?}" 2>/dev/null || true; fi
  PR_LOCK_HELD=""
  return 0
}
