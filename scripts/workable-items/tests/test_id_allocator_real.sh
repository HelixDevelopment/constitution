#!/usr/bin/env bash
# test_id_allocator_real.sh -- id_allocator.py against THIS repository's real refs (read-only).
#
# Documentation (§11.4.18): docs/guides/id_allocator_guide.md, section "Tests".
# Nothing is reserved and nothing is written to git. The checks use instruments independent of
# the tool (sqlite3 on the tracked database, git log | grep) with control needles (§11.4.273):
#   1. `next` is greater than the largest CON id in the working-tree database (sqlite3).
#   2. `next` appears in no commit message of any ref (git log --all | grep -w), with the
#      positive control CON-001 (must be found) and a fabricated negative control (must not).
#   3. `audit` exits 1 and names CON-047, measured 2026-12-09 to name two different items in two
#      database copies on refs (git show <ref>:docs/workable_items.db, sqlite3).
# Exit 0 all hold; 1 a check failed; 2 cannot determine (no database, sqlite3 or git missing).
# Runtime: several minutes (every ref tip and every commit message is read).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
top="$(git -C "$here" rev-parse --show-toplevel 2>/dev/null)" || { echo "BLIND: not a git checkout"; exit 2; }
db="$top/docs/workable_items.db"
command -v sqlite3 >/dev/null || { echo "BLIND: sqlite3 absent"; exit 2; }
[ -f "$db" ] || { echo "BLIND: $db absent"; exit 2; }
tool="$top/scripts/workable-items/id_allocator.py"
fail=0

next="$(python3 "$tool" next --repo "$top")"; rc=$?
[ "$rc" -eq 0 ] || { echo "BLIND: next exited $rc"; exit 2; }
n="${next#CON-}"; n=$((10#$n))
max="$(sqlite3 -readonly "$db" "select max(cast(substr(atm_id,5) as integer)) from items where atm_id like 'CON-%'")"
echo "next=$next worktree-db-max=CON-$max"
if [ "$n" -gt "$max" ]; then echo "PASS 1 next > database max"; else echo "FAIL 1"; fail=1; fi

msgs="$(git -C "$top" log --all --format=%B)"
pos="$(printf '%s\n' "$msgs" | grep -cwE 'CON-0*1')"
neg="$(printf '%s\n' "$msgs" | grep -cwE 'CON-0*987654321123')"
hit="$(printf '%s\n' "$msgs" | grep -cwE "CON-0*$n")"
echo "needles: positive CON-1=$pos negative=$neg next=$hit"
if [ "$pos" -gt 0 ] && [ "$neg" -eq 0 ] && [ "$hit" -eq 0 ]; then
  echo "PASS 2 next is in no commit message"
else
  echo "FAIL 2"; fail=1
fi

audit="$(python3 "$tool" audit --repo "$top" --no-tree-scan)"; arc=$?
echo "$audit" | tail -1
if [ "$arc" -eq 1 ] && printf '%s\n' "$audit" | grep -q '^COLLISION CON-047:'; then
  echo "PASS 3 audit names the measured CON-047 collision"
else
  echo "FAIL 3 (audit rc=$arc)"; fail=1
fi
exit "$fail"
