#!/usr/bin/env bash
# scripts/lib/tmp_root_for_tests.sh PREFIX NEED_BYTES — print a fresh private temp directory for a test that must not run under
# the account's PASSWD home directory (the pi harness refuses such a temp root, and bubblewrap sandboxes mask home and
# put a tmpfs over /tmp).
#
# Rules (§12.9, review R2-1)
#   - "under home" means the passwd home (getent), the predicate the harness uses, NOT $HOME: a fake $HOME changes nothing.
#   - The operator's TMPDIR is KEPT whenever it is outside the passwd home and is not /tmp.
#   - Otherwise the sanctioned work-data location (scripts/lib/helix_work_dir.sh) is used, never a hard-coded path.
#   - Before anything is created the free-space floor of the chosen volume is checked (scripts/lib/storage_budget.sh:
#     STORAGE_FLOOR_MIN_BYTES, else the declared default TTR_DEFAULT_FLOOR_BYTES = 20 GiB) and NEED_BYTES (the caller's
#     byte budget) must fit above the floor. A violation prints the reason on stderr, creates nothing, exits non-zero.
#   - The caller owns removal of the printed directory (trap EXIT/INT/TERM/HUP). A SIGKILLed caller leaves it behind;
#     it lives in the work-data / TMPDIR area, never in the checkout.
# Exit: 0 printed a directory | 1 refused (floor or budget) | 2 usage or unresolvable.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
prefix="${1:-}"; need="${2:-}"
case "$prefix" in ""|*/*) echo "tmp_root_for_tests: PREFIX required, no slash" >&2; exit 2;; esac
case "$need" in ""|*[!0-9]*) echo "tmp_root_for_tests: NEED_BYTES must be an integer" >&2; exit 2;; esac
pwh="$(getent passwd "$(id -u)" | cut -d: -f6)"
[ -n "$pwh" ] || { echo "tmp_root_for_tests: cannot resolve the passwd home (refusing, conservative default)" >&2; exit 2; }
pwh="$(realpath -m -- "$pwh")"
t="$(realpath -m -- "${TMPDIR:-/tmp}")"
bad() { case "$1/" in "$pwh"/*|/tmp/*) return 0;; esac; return 1; }
if ! bad "$t"; then
  base="$t"
else
  . "$HERE/helix_work_dir.sh" || exit 2
  repo="$(cd "$HERE/../.." && pwd -P)"
  unusable() { bad "$1" || case "$1/" in "$repo"/*) return 0;; esac; return 1; }  # the harness also refuses a temp root inside the repository
  base=""
  cand="$(helix_work_subdir tmp 2>/dev/null)" && cand="$(realpath -m -- "$cand")" && ! unusable "$cand" && base="$cand"
  if [ -z "$base" ]; then  # the resolved location is project-local or under home: take the declared large volumes
    for v in /mnt/DATA7TB/helix-work /mnt/DATA1TB/helix-work; do
      [ -d "$v" ] || continue
      cand="$(HELIX_WORK_DIR="$v" helix_work_subdir tmp 2>/dev/null)" && cand="$(realpath -m -- "$cand")" && ! unusable "$cand" && { base="$cand"; break; }
    done
  fi
  [ -n "$base" ] || { echo "tmp_root_for_tests: no work-data directory outside the passwd home, /tmp and the repository (set HELIX_WORK_DIR)" >&2; exit 2; }
fi
. "$HERE/storage_budget.sh" || exit 2
: "${STORAGE_FLOOR_MIN_BYTES:=${TTR_DEFAULT_FLOOR_BYTES:-21474836480}}"
export STORAGE_FLOOR_MIN_BYTES
mkdir -p -- "$base" 2>/dev/null
storage_check_floor "$base" || { echo "tmp_root_for_tests: free-space floor not met on $base" >&2; exit 1; }
free="$(storage_free_bytes "$base")" || exit 2
if [ "$need" -gt $(( free - STORAGE_FLOOR_MIN_BYTES )) ]; then
  echo "tmp_root_for_tests: budget $need bytes does not fit above the floor on $base (free $free, floor $STORAGE_FLOOR_MIN_BYTES)" >&2; exit 1
fi
mktemp -d -- "$base/${prefix}XXXXXXXX"
