#!/usr/bin/env bash
# Purpose:  Prove that the four shard wrappers of the CON-339 round-2 mutation run (CON-313) split the
#           runner's mutants into disjoint parts whose union is every mutant, that each part is small enough
#           for the 3600 s heavy budget of the recent-work validator, and that a malformed shard cannot
#           select nothing and pass.
# Usage:    bash tests/workable_items/test_created_at_r2_shards_partition.sh
# Inputs:   scripts/workable-items/mutation/created_at_r2_mutation_runner.py (--list / --dry-run --shard i/n) and the
#           four created_at_r2_mutation_shard_<i>of4.sh wrappers next to it; python3.
# Outputs:  one PASS/FAIL line per assertion, `RESULT: PASS|FAIL`; exit 0 iff every assertion passed.
# Side-effects: one scratch directory under ${TMPDIR:-/tmp}, removed by a trap. No git, go or network use
#           (--list and --dry-run return before the runner adds a worktree or runs go).
# Dependencies: bash >= 4, python3, sort, comm, mktemp.
# Cross-references: docs/scripts/created_at_r2_mutation_runner.md, 11.4.40, 11.4.201(6), 11.4.224(A).
set -u
for _v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_v"; done
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd) || exit 3
root=$(cd -- "$here/../.." && pwd) || exit 3
dir="$root/scripts/workable-items/mutation"
runner="$dir/created_at_r2_mutation_runner.py"
N=4
# 135 mutants measured 2026-12-22: 23 mutants took ~240 s idle (load ~5); a quarter must stay below this ceiling
# so even a 10x slower host fits 3600 s (ceiling is a count, not a time).
MAX_PER_SHARD=40
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "PASS $1"; }
bad() { fail=$((fail+1)); echo "FAIL $1"; }
tmp=$(mktemp -d "${TMPDIR:-/tmp}/r2shards.XXXXXX") || exit 3
trap 'rm -rf -- "${tmp:?}"' EXIT

python3 -I "$runner" --list | grep -v '^total' | cut -f1 | sort > "$tmp/all"
total=$(wc -l < "$tmp/all")
# control needle: the instrument must see a known mutant and must not see a made-up one
grep -qx 'RM01-prefix-no-separator' "$tmp/all" && ok "control: --list sees a known mutant" || bad "control: --list is blind to a known mutant"
grep -qx 'ZZ99-not-a-mutant' "$tmp/all" && bad "control: --list shows a made-up mutant" || ok "control: --list does not show a made-up mutant"
[ "$total" -ge 100 ] && ok "total mutants listed: $total" || bad "total mutants listed: $total (<100, census blind?)"

: > "$tmp/union"
: > "$tmp/wunion"
for ((i=0;i<N;i++)); do
  python3 -I "$runner" --list --shard "$i/$N" | grep -v '^total' | cut -f1 | sort > "$tmp/s$i"
  c=$(wc -l < "$tmp/s$i")
  [ "$c" -ge 1 ] && [ "$c" -le "$MAX_PER_SHARD" ] && ok "shard $i/$N size $c within 1..$MAX_PER_SHARD" || bad "shard $i/$N size $c outside 1..$MAX_PER_SHARD"
  cat "$tmp/s$i" >> "$tmp/union"
  # CON-313 review F3: RUN each wrapper in --dry-run mode (it goes through the runner's real run loop and stops before
  # any mutation); what it selects must equal the --list answer for that shard, and its exit status must reach us.
  w="$dir/created_at_r2_mutation_shard_${i}of${N}.sh"
  if [ -x "$w" ]; then
    bash "$w" --dry-run > "$tmp/w$i.out" 2>"$tmp/w$i.err"; wrc=$?
    grep '^DRY ' "$tmp/w$i.out" | cut -d' ' -f2 | sort > "$tmp/w$i"
    [ "$wrc" -eq 0 ] && ok "wrapper ${i}of${N} --dry-run exits 0" || bad "wrapper ${i}of${N} --dry-run exit $wrc (want 0)"
    cmp -s "$tmp/w$i" "$tmp/s$i" && [ -s "$tmp/w$i" ] && ok "wrapper ${i}of${N} runs exactly the $c mutants --list gives for $i/$N" || bad "wrapper ${i}of${N} runs a different set than --list $i/$N"
    grep -qx "DRY-TALLY $c" "$tmp/w$i.out" && ok "wrapper ${i}of${N} run loop tally $c" || bad "wrapper ${i}of${N} run loop tally is not $c"
    cat "$tmp/w$i" >> "$tmp/wunion"
    bash "$w" --mode bogus >/dev/null 2>&1; mrc=$?
    [ "$mrc" -eq 64 ] && ok "wrapper ${i}of${N} passes the runner's exit status on (bad --mode -> 64)" || bad "wrapper ${i}of${N} swallowed the runner's exit status ($mrc, want 64)"
  else
    bad "wrapper ${i}of${N} missing or not executable"
  fi
done
sort "$tmp/union" > "$tmp/union.s"
dups=$(uniq -d "$tmp/union.s" | wc -l)
[ "$dups" -eq 0 ] && ok "shards are disjoint" || bad "shards overlap ($dups duplicated mutants)"
diff -q "$tmp/all" "$tmp/union.s" >/dev/null && ok "union of the $N shards equals all $total mutants" || bad "union of the shards differs from the full list"

sort "$tmp/wunion" > "$tmp/wunion.s"
[ "$(uniq -d "$tmp/wunion.s" | wc -l)" -eq 0 ] && diff -q "$tmp/all" "$tmp/wunion.s" >/dev/null && ok "what the four wrappers' run loops select is each of the $total mutants exactly once" || bad "the wrappers' run loops do not select every mutant exactly once"
# the real-run selection and --list share one function: a per-shard dry run of the runner itself agrees too
python3 -I "$runner" --dry-run --shard 1/$N | grep -c '^DRY ' | grep -qx "$(wc -l < "$tmp/s1")" && ok "runner --dry-run --shard 1/$N agrees with --list" || bad "runner --dry-run --shard 1/$N disagrees with --list"
for spec in 4/4 -1/4 0/0 x/4 3 "" +1/4 "1/ 4" 1_0/40 1/4/1 abc; do
  python3 -I "$runner" --list --shard "$spec" >/dev/null 2>&1; rc=$?
  [ "$rc" -eq 64 ] && ok "malformed shard '$spec' refused (exit 64)" || bad "malformed shard '$spec' exit $rc (want 64)"
done
python3 -I "$runner" --list --shard=1/4 >/dev/null 2>&1; rc=$?
[ "$rc" -eq 64 ] && ok "--shard=1/4 (glued form) refused (exit 64)" || bad "--shard=1/4 exit $rc (want 64)"
python3 -I "$runner" --list --shard >/dev/null 2>&1; rc=$?
[ "$rc" -eq 64 ] && ok "bare --shard without a value refused (exit 64, no traceback)" || bad "bare --shard exit $rc (want 64)"
python3 -I "$runner" --list --shard >/dev/null 2>"$tmp/bare.err"; grep -q Traceback "$tmp/bare.err" && bad "bare --shard prints a traceback" || ok "bare --shard prints no traceback"
# CON-313 round 2 R2-1: an empty selection is BLIND (exit 3), never a green with nothing run
for spec in "--only RM01-prefix-no-separator --shard 1/4" "--shard 200/300"; do
  python3 -I "$runner" --dry-run $spec >"$tmp/empty.out" 2>"$tmp/empty.err"; rc=$?
  [ "$rc" -eq 3 ] && grep -q '^BLIND' "$tmp/empty.err" && ok "empty selection '$spec' is BLIND (exit 3)" || bad "empty selection '$spec' exit $rc (want 3 + BLIND line)"
done
python3 -I "$runner" --list --shard 200/300 >/dev/null 2>&1; rc=$?
[ "$rc" -eq 3 ] && ok "--list with an empty selection is BLIND (exit 3)" || bad "--list empty selection exit $rc (want 3)"
bash "$dir/created_at_r2_mutation_shard_1of4.sh" --dry-run --only RM01-prefix-no-separator >/dev/null 2>&1; rc=$?
[ "$rc" -eq 3 ] && ok "wrapper 1of4 --only <mutant of another shard> is BLIND (exit 3)" || bad "wrapper 1of4 with empty selection exit $rc (want 3)"
echo "total: $((pass+fail)) pass: $pass fail: $fail"
if [ "$fail" -eq 0 ]; then echo "RESULT: PASS"; exit 0; fi
echo "RESULT: FAIL"; exit 1
