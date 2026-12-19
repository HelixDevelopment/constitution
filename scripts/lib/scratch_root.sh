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
# Numbers: NEED_BYTES, the floor and the measured free space are validated as plain decimal integers of at most 18 significant digits
# (below 2^63) BEFORE any comparison or arithmetic; anything else is exit 2 (BLIND), because a `[ -gt ]` on an overlong number errors,
# reads as false and would silently pass the budget and the floor (review S1-1, section 11.4.201(4)).
# Created directories (the base, a declared root and its tmp/ or copies/) are made under umask 077, never world-writable (S1-4).
# Arguments: [--copy] [--skip-undeclared] PREFIX NEED_BYTES and nothing else; an extra or misplaced argument is exit 2 (S1-5).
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
# sr_u63 is the twin of storage_budget.sh _storage_norm (R3: one rule, pinned to agree by test_scratch_root.sh section 47). It is NOT shared on purpose: the
# floor library's ANSWERS are validated here again, so a library that prints a padded or overlong number can never reach the arithmetic below.
# sr_u63 VALUE -- 0 when VALUE is a decimal integer of at most 18 significant digits (fits a signed 64-bit shell integer)
sr_u63() { case "$1" in ""|*[!0-9]*) return 1;; esac; local s="${1#"${1%%[!0]*}"}"; [ "${#s}" -le 18 ]; }
[ "$#" -le 2 ] || { echo "scratch_root: unexpected argument '$3' (usage: [--copy] [--skip-undeclared] PREFIX NEED_BYTES)" >&2; exit 2; }
prefix="${1:-}"; need="${2:-}"
case "$prefix" in ""|*/*|-*|..*) echo "scratch_root: PREFIX required, no slash, not starting with a dash or with two dots (a mktemp may drop a leading '..')" >&2; exit 2;; esac
case "$need" in ""|*[!0-9]*) echo "scratch_root: NEED_BYTES must be an integer" >&2; exit 2;; esac
sr_u63 "$need" || { echo "scratch_root: NEED_BYTES is too large (more than 18 digits)" >&2; exit 2; }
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
roots=(); file_bad=0
[ -n "${HELIX_WORK_DIR:-}" ] && roots+=("$HELIX_WORK_DIR")
if [ -n "${HELIX_WORK_DIR_FILE:-}" ]; then
  if [ -f "$HELIX_WORK_DIR_FILE" ] && [ -r "$HELIX_WORK_DIR_FILE" ]; then
    l="$(sed -n '1{/^[[:space:]]*$/d;p;q}' "$HELIX_WORK_DIR_FILE")"; [ -n "$l" ] && roots+=("$l")
  else
    file_bad=1  # S1-8: a declaration that was made but cannot be read is a configuration error, never "nothing declared"
  fi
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
  [ "${#roots[@]}" = 0 ] || why="every declared work-data location was refused or is not an absolute path (HELIX_WORK_DIR, HELIX_WORK_DIR_FILE, HELIX_WORK_VOLUMES)"
  [ "$file_bad" = 0 ] || why="HELIX_WORK_DIR_FILE is set but cannot be read; $why"
  [ "$mode" = scratch ] && why="TMPDIR is not usable and $why"
  if [ "$skip_undeclared" = 1 ] && [ "${#roots[@]}" = 0 ] && [ "$file_bad" = 0 ]; then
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
for _v in "${STORAGE_FLOOR_MIN_BYTES:-}" "${STORAGE_FLOOR_PCT:-}"; do
  [ -z "$_v" ] || sr_u63 "$_v" || { echo "scratch_root: a declared floor value is not a plain integer of at most 18 digits" >&2; exit 2; }
done
. "$HERE/storage_budget.sh" || { echo "scratch_root: cannot load storage_budget.sh from $HERE" >&2; exit 2; }
if [ -z "${STORAGE_FLOOR_MIN_BYTES:-}" ] && [ -n "${STORAGE_FLOOR_PCT:-}" ]; then
  # a percentage floor multiplies the volume total by the percentage: a total above 2^63/pct would wrap and could yield a small floor.
  # The bound is exact for the declared percentage (review hdr_s4 F6); a percentage outside 1..99 is refused by storage_floor_bytes below.
  tot="$(storage_volume_total_bytes "$base")" || { echo "scratch_root: cannot measure the volume size of $base" >&2; exit 2; }
  sr_u63 "$tot" || { echo "scratch_root: the volume size '$tot' is not usable for a percentage floor" >&2; exit 2; }
  pp=$((10#${STORAGE_FLOOR_PCT}))
  if [ "$pp" -ge 1 ] && [ "$pp" -le 99 ] && [ "$((10#$tot))" -gt $(( 9223372036854775807 / pp )) ]; then
    echo "scratch_root: the volume size '$tot' is not usable for a percentage floor" >&2; exit 2
  fi
fi
floor="$(storage_floor_bytes "$base")"; frc=$?
[ "$frc" = 0 ] || { echo "scratch_root: no usable declared floor (STORAGE_FLOOR_MIN_BYTES / STORAGE_FLOOR_PCT, rc $frc)" >&2; exit 2; }
free="$(storage_free_bytes "$base")" || { echo "scratch_root: cannot measure free space of $base" >&2; exit 2; }
sr_u63 "$floor" && sr_u63 "$free" || { echo "scratch_root: the floor or the free space is not a usable number (floor '$floor', free '$free')" >&2; exit 2; }
floor=$((10#$floor)); free=$((10#$free))
if [ "$free" -lt "$floor" ]; then echo "scratch_root: free-space floor not met on $base (free $free, floor $floor)" >&2; exit 1; fi
if [ "$need" -gt $(( free - floor )) ]; then
  echo "scratch_root: budget $need bytes does not fit above the floor on $base (free $free, floor $floor)" >&2; exit 1
fi
( umask 077; mkdir -p -- "$base" ) || { echo "scratch_root: cannot create $base" >&2; exit 2; }
d="$(mktemp -d -- "$base/${prefix}XXXXXXXX")" || { echo "scratch_root: cannot create a directory in $base" >&2; exit 2; }
chmod 700 -- "$d" || { echo "scratch_root: cannot set mode 0700 on $d" >&2; exit 2; }  # S2-10: some mktemp builds create the leaf with the caller's umask (0777 gives mode 000)
printf '%s\n' "$d"
