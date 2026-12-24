#!/bin/sh
# Purpose: run_all.sh --shard K/N and the own-unit header (triage B9, review F4): the shards partition the tests
# exactly (every test in one shard, none twice), an own-unit test is never run by run_all.sh, bad shard arguments
# are refused with exit 2, and each of three mutations of a COPY of run_all.sh is caught (paired section 1.1 check).
# Usage: sh test_run_all_shard.sh   (needs only sh, cksum, grep, sed; touches only its own mktemp directory)
here=$(cd "$(dirname "$0")" && pwd)
RA="$here/run_all.sh"
pass=0; fail=0
ok() { pass=$((pass + 1)); echo "PASS $1"; }
no() { fail=$((fail + 1)); echo "FAIL $1"; }
T=$(mktemp -d) || { echo "cannot make temp dir" >&2; exit 2; }
trap 'rm -rf "${T:?}"' EXIT
mkdir -p "$T/tests"
i=1
# host-limit: test-fixture 31 generated fixture tests, enough to give every one of three shards several tests
while [ "$i" -le 31 ]; do printf '#!/bin/sh\nexit 0\n' >"$T/tests/test_s$i.sh"; i=$((i + 1)); done
printf '#!/bin/sh\n# fastcycle-own-unit: has its own manifest row\nexit 1\n' >"$T/tests/test_own.sh"
printf '#!/bin/sh\n# fastcycle-own-unit:\nexit 0\n' >"$T/tests/test_badown.sh"   # empty reason: not a skip marker, runs
run() { script=$1; shift; env -i PATH="$PATH" sh "$script" "$@" 2>&1; }
# 1. the three shards of 3 run every runnable test exactly once (31 plain + test_badown; test_own is skipped)
: >"$T/seen"
for k in 1 2 3; do run "$RA" --shard "$k/3" "$T/tests" | sed -n 's/^PASS //p' >>"$T/seen"; done
n=$(wc -l <"$T/seen" | tr -d ' ')
u=$(sort "$T/seen" | uniq | wc -l | tr -d ' ')
[ "$n" -eq 32 ] && [ "$u" -eq 32 ] && ok "shards 1..3 of 3 run 32 tests, each exactly once" || no "partition: $n runs, $u distinct (want 32 and 32)"
# 2. a run without --shard runs the same 32
w=$(run "$RA" "$T/tests" | grep -c '^PASS ')
[ "$w" -eq 32 ] && ok "no --shard runs all 32" || no "no --shard ran $w (want 32)"
# 3. the own-unit test is announced and never run; an empty marker does not skip
o=$(run "$RA" "$T/tests")
echo "$o" | grep -q '^OWN-UNIT test_own.sh$' && ! echo "$o" | grep -E '^(PASS|FAIL) test_own.sh$' >/dev/null && ok "own-unit test announced, not run" || no "own-unit handling"
echo "$o" | grep -q '^PASS test_badown.sh$' && ok "empty own-unit marker does not skip" || no "empty own-unit marker skipped a test"
# 4. a failing test fails only its own shard
printf '#!/bin/sh\nexit 1\n' >"$T/tests/test_s7.sh"
f=0; for k in 1 2 3; do run "$RA" --shard "$k/3" "$T/tests" >/dev/null; [ $? -eq 1 ] && f=$((f + 1)); done
[ "$f" -eq 1 ] && ok "exactly one shard fails for one failing test" || no "$f shards failed (want 1)"
printf '#!/bin/sh\nexit 0\n' >"$T/tests/test_s7.sh"
# 5. bad shard arguments exit 2
for a in "0/3" "4/3" "1/0" "a/b" "1/100" "" "1-3" "3"; do
  run "$RA" --shard "$a" "$T/tests" >/dev/null; r=$?
  [ "$r" -eq 2 ] && ok "--shard '$a' refused (exit 2)" || no "--shard '$a' gave exit $r"
done
run "$RA" --shard >/dev/null; [ $? -eq 2 ] && ok "--shard with no value refused" || no "--shard with no value"
# 6. paired mutations of a copy of run_all.sh must each break a check above
mut() { # name, sed script
  cp "$RA" "$T/mut.sh"; sed -i "$2" "$T/mut.sh"
  cmp -s "$RA" "$T/mut.sh" && { no "mutation $1 changed nothing"; return; }
  : >"$T/mseen"; for k in 1 2 3; do run "$T/mut.sh" --shard "$k/3" "$T/tests" | sed -n 's/^PASS //p' >>"$T/mseen"; done
  mo=$(run "$T/mut.sh" "$T/tests")
  mn=$(wc -l <"$T/mseen" | tr -d ' '); mu=$(sort "$T/mseen" | uniq | wc -l | tr -d ' ')
  if [ "$mn" -ne 32 ] || [ "$mu" -ne 32 ] || echo "$mo" | grep -E '^(PASS|FAIL) test_own.sh$' >/dev/null; then ok "mutation $1 is caught"; else no "mutation $1 survived"; fi
}
mut drop-shard-filter 's/\[ \$((h % shard_n + 1)) -eq "\$shard_k" \] || continue/:/'
mut shard-off-by-one 's/\$((h % shard_n + 1))/$((h % shard_n))/'
mut own-unit-ignored 's/echo "OWN-UNIT \$(basename "\$t")"; continue;/:;/'
echo "test_run_all_shard: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
