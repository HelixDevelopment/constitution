#!/usr/bin/env bash
# scripts/lib/scratch_root.sh [--copy] [--skip-undeclared] PREFIX NEED_BYTES -- print a fresh private directory for a test, chosen by ONE authority.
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
# --skip-undeclared: when NO work-data location is declared (and TMPDIR is not usable) exit 77 with `SKIP reason=work_dir_undeclared`
# instead of 2, so a runner records a SKIP; a declared but refused location is still exit 2.
# Exit: 0 printed a directory | 1 refused (floor, budget) | 2 BLIND: usage, unresolvable or unwritable (nothing was measured) | 77 SKIP (only with the flag).
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
mode=scratch; skip_undeclared=0
while :; do
  case "${1:-}" in
    --copy) mode=copy; shift;;
    --skip-undeclared) skip_undeclared=1; shift;;
    *) break;;
  esac
done
prefix="${1:-}"; need="${2:-}"
case "$prefix" in ""|*/*) echo "scratch_root: PREFIX required, no slash" >&2; exit 2;; esac
case "$need" in ""|*[!0-9]*) echo "scratch_root: NEED_BYTES must be an integer" >&2; exit 2;; esac
pwh="$(getent passwd "$(id -u)" | cut -d: -f6)"
[ -n "$pwh" ] || { echo "scratch_root: cannot resolve the passwd home (refusing, conservative default)" >&2; exit 2; }
pwh="$(realpath -m -- "$pwh")"
repo="$(cd "$HERE/../.." && pwd -P)"

under() { [ "$2" = / ] && return 0  # a passwd home of / contains every path: refuse (fail closed), never match nothing
  case "$1/" in "$2"/*|"$2/") return 0;; esac; return 1; }
# sr_validate PATH DECLARED(0|1) -- the single location authority. 0 accepted, 1 refused (reason on stderr).
sr_validate() {
  local p r="$1" declared="${2:-0}"
  p="$(realpath -m -- "$r")" || return 1
  under "$p" /tmp && { echo "scratch_root: refused $p: under /tmp" >&2; return 1; }
  if [ "$declared" = 1 ]; then
    # R4-3: a declared root inside the checkout is only acceptable as the gitignored .helix/work area (a clone there would be an
    # untracked nested repository otherwise)
    under "$p" "$repo" && ! under "$p" "$repo/.helix/work" && { echo "scratch_root: refused $p: inside the repository checkout (only .helix/work is allowed)" >&2; return 1; }
    return 0
  fi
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
if [ -z "$base" ]; then
  why="no work-data location is declared (set HELIX_WORK_DIR)"
  [ "$mode" = scratch ] && why="TMPDIR is not usable and $why"
  if [ "$skip_undeclared" = 1 ] && [ "${#roots[@]}" = 0 ]; then
    # nothing is declared at all: the caller asked for an honest SKIP (exit 77, reason work_dir_undeclared), not a BLIND failure
    echo "scratch_root: SKIP reason=work_dir_undeclared (mode $mode): $why" >&2; exit 77
  fi
  echo "scratch_root: no acceptable location (mode $mode): $why" >&2; exit 2
fi
# R4-5: the nearest existing ancestor must be a writable directory, else nothing could be made there: BLIND (2), not "floor not met"
a="$base"; while [ ! -e "$a" ] && [ "$a" != / ]; do a="$(dirname -- "$a")"; done
if ! { [ -d "$a" ] && [ -w "$a" ] && [ -x "$a" ]; }; then
  echo "scratch_root: $base cannot be created (nearest existing $a is not a writable directory)" >&2; exit 2
fi

# floor: declared data only. An exported variable wins; else config/scratch_work.conf; else refuse (no invented default).
if [ -z "${STORAGE_FLOOR_MIN_BYTES:-}" ] && [ -z "${STORAGE_FLOOR_PCT:-}" ]; then
  fm="$(confval STORAGE_FLOOR_MIN_BYTES)"; fp="$(confval STORAGE_FLOOR_PCT)"
  [ -n "$fm" ] && export STORAGE_FLOOR_MIN_BYTES="$fm"
  [ -n "$fp" ] && export STORAGE_FLOOR_PCT="$fp"
fi
. "$HERE/storage_budget.sh" || { echo "scratch_root: cannot load storage_budget.sh from $HERE" >&2; exit 2; }
floor="$(storage_floor_bytes "$base")"; frc=$?
[ "$frc" = 0 ] || { echo "scratch_root: no usable declared floor (STORAGE_FLOOR_MIN_BYTES / STORAGE_FLOOR_PCT, rc $frc)" >&2; exit 2; }
free="$(storage_free_bytes "$base")" || { echo "scratch_root: cannot measure free space of $base" >&2; exit 2; }
if [ "$free" -lt "$floor" ]; then echo "scratch_root: free-space floor not met on $base (free $free, floor $floor)" >&2; exit 1; fi
if [ "$need" -gt $(( free - floor )) ]; then
  echo "scratch_root: budget $need bytes does not fit above the floor on $base (free $free, floor $floor)" >&2; exit 1
fi
mkdir -p -- "$base" || { echo "scratch_root: cannot create $base" >&2; exit 2; }
d="$(mktemp -d -- "$base/${prefix}XXXXXXXX")" || { echo "scratch_root: cannot create a directory in $base" >&2; exit 2; }
printf '%s\n' "$d"
