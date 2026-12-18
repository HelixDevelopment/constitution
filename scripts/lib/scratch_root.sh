#!/usr/bin/env bash
# scripts/lib/scratch_root.sh [--copy] PREFIX NEED_BYTES -- print a fresh private directory for a test, chosen by ONE authority.
#
# Two needs, two modes (review R3, §12.9):
#   scratch (default)  small temp data. The operator's TMPDIR is KEPT when the location check below accepts it, else the declared
#                      work-data location's tmp/ is used.
#   --copy             an ISOLATED CHECKOUT COPY (a shared clone, a linked worktree, a reflink copy). §12.9 rule 3: never inside
#                      TMPDIR or a scratch area; it goes ONLY to the declared work-data location (copies/), never to TMPDIR.
# The one authority: sr_validate PATH refuses (non-zero, reason on stderr, NO fallback to a different location of the same
# class) a location that, after symlink resolution, is under the PASSWD home (getent, the predicate the pi harness uses, not
# $HOME), under /tmp (a sandbox puts a tmpfs there), or inside this repository checkout. The only exemption is a location the
# caller DECLARED as the work-data location (HELIX_WORK_DIR, HELIX_WORK_DIR_FILE, HELIX_WORK_VOLUMES): /tmp stays refused.
# Nothing is created while choosing (no probing mkdir). The floor comes from DECLARED config (environment, else
# config/scratch_work.conf), never from a literal here; a declared STORAGE_FLOOR_PCT is honoured. No host path is hard-coded.
# Cleanup: the caller owns removal (scratch_root.py does it on exit and on TERM/INT/HUP and stops its child processes).
# Exit: 0 printed a directory | 1 refused (floor, budget) | 2 BLIND: usage or unresolvable (nothing was measured).
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
mode=scratch
[ "${1:-}" = "--copy" ] && { mode=copy; shift; }
prefix="${1:-}"; need="${2:-}"
case "$prefix" in ""|*/*) echo "scratch_root: PREFIX required, no slash" >&2; exit 2;; esac
case "$need" in ""|*[!0-9]*) echo "scratch_root: NEED_BYTES must be an integer" >&2; exit 2;; esac
pwh="$(getent passwd "$(id -u)" | cut -d: -f6)"
[ -n "$pwh" ] || { echo "scratch_root: cannot resolve the passwd home (refusing, conservative default)" >&2; exit 2; }
pwh="$(realpath -m -- "$pwh")"
repo="$(cd "$HERE/../.." && pwd -P)"

under() { case "$1/" in "$2"/*|"$2/") return 0;; esac; return 1; }
# sr_validate PATH DECLARED(0|1) -- the single location authority. 0 accepted, 1 refused (reason on stderr).
sr_validate() {
  local p r="$1" declared="${2:-0}"
  p="$(realpath -m -- "$r")" || return 1
  under "$p" /tmp && { echo "scratch_root: refused $p: under /tmp" >&2; return 1; }
  [ "$declared" = 1 ] && return 0
  under "$p" "$pwh" && { echo "scratch_root: refused $p: under the passwd home" >&2; return 1; }
  under "$p" "$repo" && { echo "scratch_root: refused $p: inside the repository checkout" >&2; return 1; }
  return 0
}

# declared work-data roots, in order: HELIX_WORK_DIR, first line of HELIX_WORK_DIR_FILE, HELIX_WORK_VOLUMES (colon list)
roots=()
[ -n "${HELIX_WORK_DIR:-}" ] && roots+=("$HELIX_WORK_DIR")
if [ -n "${HELIX_WORK_DIR_FILE:-}" ] && [ -r "$HELIX_WORK_DIR_FILE" ]; then
  l="$(sed -n '1{/^[[:space:]]*$/d;p;q}' "$HELIX_WORK_DIR_FILE")"; [ -n "$l" ] && roots+=("$l")
fi
conf="$repo/config/scratch_work.conf"
confval() { sed -n "s/^$1=\\(.*\\)\$/\\1/p" "$conf" 2>/dev/null | head -n1; }
vols="${HELIX_WORK_VOLUMES:-$(confval HELIX_WORK_VOLUMES)}"
if [ -n "$vols" ]; then IFS=: read -r -a _v <<<"$vols"; roots+=("${_v[@]}"); fi

base=""
if [ "$mode" = scratch ]; then
  t="${TMPDIR:-/tmp}"
  case "$t" in /*) ;; *) t="$PWD/$t";; esac
  sr_validate "$t" 0 2>/dev/null && base="$(realpath -m -- "$t")"
fi
if [ -z "$base" ]; then
  sub=tmp; [ "$mode" = copy ] && sub=copies
  for r in ${roots[@]+"${roots[@]}"}; do
    case "$r" in /*) ;; *) continue;; esac
    c="$(realpath -m -- "$r/$sub")"
    sr_validate "$c" 1 && { base="$c"; break; }
  done
fi
[ -n "$base" ] || { echo "scratch_root: no acceptable location (mode $mode): TMPDIR is not usable and no work-data location is declared (set HELIX_WORK_DIR)" >&2; exit 2; }

# floor: declared data only. An exported variable wins; else config/scratch_work.conf; else refuse (no invented default).
if [ -z "${STORAGE_FLOOR_MIN_BYTES:-}" ] && [ -z "${STORAGE_FLOOR_PCT:-}" ]; then
  fm="$(confval STORAGE_FLOOR_MIN_BYTES)"; fp="$(confval STORAGE_FLOOR_PCT)"
  [ -n "$fm" ] && export STORAGE_FLOOR_MIN_BYTES="$fm"
  [ -n "$fp" ] && export STORAGE_FLOOR_PCT="$fp"
fi
. "$HERE/storage_budget.sh" || exit 2
floor="$(storage_floor_bytes "$base")"; frc=$?
[ "$frc" = 0 ] || { echo "scratch_root: no usable declared floor (STORAGE_FLOOR_MIN_BYTES / STORAGE_FLOOR_PCT, rc $frc)" >&2; exit 2; }
free="$(storage_free_bytes "$base")" || { echo "scratch_root: cannot measure free space of $base" >&2; exit 2; }
if [ "$free" -lt "$floor" ]; then echo "scratch_root: free-space floor not met on $base (free $free, floor $floor)" >&2; exit 1; fi
if [ "$need" -gt $(( free - floor )) ]; then
  echo "scratch_root: budget $need bytes does not fit above the floor on $base (free $free, floor $floor)" >&2; exit 1
fi
mkdir -p -- "$base" || exit 2
mktemp -d -- "$base/${prefix}XXXXXXXX"
