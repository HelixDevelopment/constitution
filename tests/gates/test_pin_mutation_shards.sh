#!/usr/bin/env bash
# tests/gates/test_pin_mutation_shards.sh -- the six shards of the CM-SUBMODULE-PIN-NOT-DOWNGRADED mutation proof partition its
#   mutants and equivalence proofs exactly once, keep every group of cross-checked names whole, and a broken partition is caught
#   (CON-PENDING-TRIAGE-B5, review of PR 127 finding F3).
# Purpose   The proof (scripts/gates/cm_submodule_pin_not_downgraded_mutation_test.sh) classifies about 576 mutants and does not finish
#           in the runner's 14400 s in one process, so MUT_SHARD=k/N runs 1/N of them. Splitting is only sound when no mutant is lost,
#           none runs twice, and the names a lint or an equivalence proof reads together land in ONE shard. This test proves that
#           without running a mutant.
# Usage     bash tests/gates/test_pin_mutation_shards.sh        (no arguments, about 20 s; manifest tier default)
# Inputs    the test, the shard library, the shard helper and the three tables in scripts/gates/; python3, bash >= 4.
# Outputs   one PASS/FAIL line per assertion and `RESULT: PASS|FAIL`; exit 0 iff all passed.
# Side-effects  a mktemp scratch tree under ${TMPDIR:-/tmp}, removed by a trap. No git, no network, no mutant run.
#   P1..P3  the real partition: helper check 6 clean; names found; control needle (a known name is there, a made-up one is not)
#   R0..R2  the REAL bash pin_owned() of the test, extracted from the file and run for k = 1..6: every name is owned by exactly one shard
#   W1      the six wrapper scripts exist, each sets MUT_SHARD=k/6 for its own k and nothing else
#   S1      the test calls pin_owned in all four registration functions and for both self-tests (a path that skips it would run in every shard)
#   R3      each shard's owned list equals the helper's assignment, name by name; R3m/R3d paired mutant D (pin_owned ignores the group map)
#   S2      the registration functions return when not owned, with the exact guard line; the launched-vs-classified check exists
#   J1..J4  pin_default_jobs: hc_jobs rc 0 caps at 8, rc 3 gives 1 job, rc 2 exits 2 with the notice, missing library gives 1 job; J2m/J3m paired mutants
#   U1      the un-sharded pin_owned() counts every name it owns (shown = names asked); U1m paired mutant: the early return before counting
#   L1      every library the mutation test sources by name exists next to it; L1m paired mutant: a stale name
#   M1..M5  paired mutations of a scratch copy: hash drift bash vs python, groups no longer united, an inventory row naming an
#           unregistered mutant, more shards than names (empty shard), a name's shard that depends on the name and not its group
#           -> each must make `check` fail
set -u
for _v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_v"; done
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 3
G="$(cd "$here/../../scripts/gates" && pwd)" || exit 3
T="$G/cm_submodule_pin_not_downgraded_mutation_test.sh"
sb="$(mktemp -d)"; : "${sb:?}"; trap 'rm -rf -- "${sb:?}"' EXIT
pass=0; fail=0
chk() { if [ "$1" = 0 ]; then pass=$((pass+1)); echo "PASS $2"; else fail=$((fail+1)); echo "FAIL $2"; fi; }
N=6
H="$G/cm_submodule_pin_not_downgraded_shards.py"

python3 -I "$H" check "$N" >"$sb/p1.out" 2>&1; rc_p1=$?
[ "$rc_p1" = 0 ] && grep -q 'findings 0$' "$sb/p1.out"; chk $? "P1 helper check $N: clean ($(head -1 "$sb/p1.out" | cut -c1-110))"
python3 -I "$H" names >"$sb/names" 2>"$sb/names.err"; rc_p2=$?
[ "$rc_p2" = 0 ] && [ "$(wc -l <"$sb/names")" -ge 500 ]; chk $? "P2 names listed: $(wc -l <"$sb/names") (at least 500)"
grep -qx 'downgrade-never-detected' "$sb/names" && grep -qx 'selftest-date-skew' "$sb/names" && ! grep -qx 'zz-not-a-mutant' "$sb/names"; chk $? "P3 control needle: known names found, a made-up one is not"

# R: the real pin_owned of the test, run per shard over every name
python3 -I "$H" map >"$sb/map" 2>/dev/null; rc_map=$?
[ "$rc_map" = 0 ] && [ "$(wc -l <"$sb/map")" -ge 100 ]; chk $? "R0 group map: $(wc -l <"$sb/map") names in multi-name groups"
sed -n '/^pin_owned() {/,/^}/p' "$T" >"$sb/pin_owned.fn"
[ -s "$sb/pin_owned.fn" ]; chk $? "R0b pin_owned() found in the test"
ownrun() { # k: the names owned by shard k, from the extracted function
  bash -c '. "$1"; . "$2"; shK="$3"; shN="$4"; declare -A shroot=(); shtot=0; shown=0; MUT_SHARD="$3/$4"; export PIN_OWNED_FILE="$5"; : >"$5"
    while IFS=$(printf "\t") read -r a b; do [ -n "$a" ] && shroot[$a]="$b"; done <"$6"
    . "$7"; while IFS= read -r nm; do pin_owned "$nm"; done <"$8"; cat "$5"' _ "$G/submodule_pin_not_downgraded_shard_lib.sh" "$sb/pin_owned.fn" "$1" "$N" "$sb/own.$1" "$sb/map" "$sb/pin_owned.fn" "$sb/names" 2>"$sb/own.$1.err"
}
: >"$sb/allowned"
for k in 1 2 3 4 5 6; do ownrun "$k" >"$sb/o$k"; rc_o=$?; if [ "$rc_o" = 0 ] && [ -s "$sb/o$k" ]; then cat "$sb/o$k" >>"$sb/allowned"; else echo "  shard $k: rc $rc_o"; fi; done
sort "$sb/names" >"$sb/names.s"; sort "$sb/allowned" >"$sb/allowned.s"
cmp -s "$sb/names.s" "$sb/allowned.s"; chk $? "R1 exactly once: the six runs own $(wc -l <"$sb/allowned") names, every one of the $(wc -l <"$sb/names") once (a name twice or never would differ)"
n_each="$(for k in 1 2 3 4 5 6; do wc -l <"$sb/o$k"; done | tr '\n' ' ')"; chk 0 "R2 names per shard: $n_each"
{ cat "$sb/allowned.s"; head -1 "$sb/allowned.s"; } | sort >"$sb/dbl.s"; ! cmp -s "$sb/names.s" "$sb/dbl.s"; chk $? "R1 control needle: a name owned twice is detected"

# W: wrappers
w_ok=0
for k in 1 2 3 4 5 6; do f="$G/submodule_pin_not_downgraded_mutation_shard_${k}of6.sh"
  if [ -x "$f" ] && grep -q "^MUT_SHARD=$k/6 exec bash " "$f" && [ "$(grep -c "^MUT_SHARD=" "$f")" = 1 ]; then :; else w_ok=1; echo "  wrapper $k wrong"; fi; done
[ "$w_ok" = 0 ] && [ "$(ls "$G"/submodule_pin_not_downgraded_mutation_shard_*of*.sh | wc -l)" = 6 ]; chk $? "W1 six wrappers, each sets MUT_SHARD=k/6 for its own k"
# S: every registration path asks pin_owned
s_ok=0
for fn in 'mutant()' 'mutpath()' 'hkmutf()' 'eqp()'; do
  if sed -n "/^$fn/,/^}/p" "$T" | grep -q 'pin_owned'; then :; else s_ok=1; echo "  no pin_owned in $fn"; fi; done
grep -q 'pin_owned selftest-date-skew' "$T" && grep -q 'pin_owned selftest-resource-failure' "$T" || s_ok=1
[ "$s_ok" = 0 ]; chk $? "S1 mutant, mutpath, hkmutf, eqp and both self-tests ask pin_owned"

# R3: each shard's owned list equals the helper's assignment (root of the group -> pin_shard_of), not only "exactly once"
. "$G/submodule_pin_not_downgraded_shard_lib.sh"
declare -A _rt=(); while IFS=$'\t' read -r _a _b; do [ -n "$_a" ] && _rt[$_a]="$_b"; done <"$sb/map"
: >"$sb/exp"; while IFS= read -r _nm; do printf '%s %s\n' "$(pin_shard_of "${_rt[$_nm]:-$_nm}" "$N")" "$_nm"; done <"$sb/names" | LC_ALL=C sort >"$sb/exp"
assign_cmp() { # fn-file: the lists the extracted pin_owned produces, as "k name" lines, against the helper's assignment
  : >"$sb/got.raw"; local k
  for k in 1 2 3 4 5 6; do bash -c '. "$1"; . "$2"; shK="$3"; shN="$4"; declare -A shroot=(); shtot=0; shown=0; MUT_SHARD="$3/$4"; export PIN_OWNED_FILE="$5"; : >"$5"
    while IFS=$(printf "\t") read -r a b; do [ -n "$a" ] && shroot[$a]="$b"; done <"$6"
    . "$7"; while IFS= read -r nm; do pin_owned "$nm"; done <"$8"; cat "$5"' _ "$G/submodule_pin_not_downgraded_shard_lib.sh" "$1" "$k" "$N" "$sb/own.$k" "$sb/map" "$1" "$sb/names" 2>/dev/null | sed "s/^/$k /" >>"$sb/got.raw"; done
  LC_ALL=C sort "$sb/got.raw" | cmp -s - "$sb/exp"; }
assign_cmp "$sb/pin_owned.fn"; rcx=$?; [ "$rcx" = 0 ] || { LC_ALL=C sort "$sb/got.raw" | diff - "$sb/exp" | head -5; }; [ "$rcx" = 0 ]; chk $? "R3 the six owned lists equal the helper's assignment name by name"
sed 's/local r="${shroot\[\$1\]:-\$1}"/local r="$1"/' "$sb/pin_owned.fn" >"$sb/pin_owned.mutD"
! cmp -s "$sb/pin_owned.fn" "$sb/pin_owned.mutD"; chk $? "R3m mutant D really changed pin_owned (group map ignored)"
assign_cmp "$sb/pin_owned.mutD"; [ $? != 0 ]; chk $? "R3d mutant D (pin_owned ignores the group map) -> the assignment comparison fails"
# S2: the registration functions return when NOT owned, with the exact guard line (`pin_owned "$1"; return` would launch nothing)
s2=0; for fn in 'mutant()' 'mutpath()' 'hkmutf()'; do sed -n "/^$fn/,/^}/p" "$T" | grep -qxF '  pin_owned "$1" || return' || { s2=1; echo "  guard line missing in $fn"; }; done
grep -q 'a registered mutant was never launched' "$T" || s2=1
[ "$s2" = 0 ]; chk $? "S2 exact guard line in mutant, mutpath, hkmutf; the launched-vs-classified check exists"
# J: the default job count honours the capacity library's refusals (pin_default_jobs)
mkdir "$sb/hc"
printf 'hc_jobs() { echo 14; return 0; }\n' >"$sb/hc/ok.sh"
printf 'hc_jobs() { echo "hc_jobs: no job fits" >&2; echo 1; return 3; }\n' >"$sb/hc/rc3.sh"   # host-limit: test-fixture stub of hc_jobs refusing with rc 3; not a host limit
printf 'hc_jobs() { echo "hc_jobs: memory unmeasurable; refused" >&2; return 2; }\n' >"$sb/hc/rc2.sh"   # host-limit: test-fixture stub of hc_jobs refusing with rc 2; not a host limit
pdj() { bash -c '. "$1"; if [ -r "$2" ]; then . "$2"; fi; pin_default_jobs' _ "$G/submodule_pin_not_downgraded_shard_lib.sh" "$1"; }
o="$(pdj "$sb/hc/ok.sh" 2>&1)"; rc=$?; [ "$rc" = 0 ] && [ "${o%%|*}" = 8 ]; chk $? "J1 hc_jobs 14 -> capped at 8 (got '$o')"
o="$(pdj "$sb/hc/rc3.sh" 2>"$sb/rc3.err")"; rc=$?; [ "$rc" = 0 ] && [ "${o%%|*}" = 1 ] && grep -q 'no job fits' "$sb/rc3.err"; chk $? "J2 hc_jobs rc 3 -> 1 job, the library notice stays on stderr (got '$o')"
o="$(pdj "$sb/hc/rc2.sh" 2>"$sb/rc2.err")"; rc=$?; [ "$rc" = 2 ] && [ -z "$o" ] && grep -q 'unmeasurable' "$sb/rc2.err"; chk $? "J3 hc_jobs rc 2 (memory unmeasurable) -> rc 2, no job count, notice kept (rc $rc)"
o="$(pdj "$sb/hc/none.sh" 2>&1)"; [ "${o%%|*}" = 1 ]; chk $? "J4 missing library -> 1 job"
cp "$G/submodule_pin_not_downgraded_shard_lib.sh" "$sb/m7lib.sh"; sed -i 's/^  \[ "\$rc" -ne 2 \] || return 2$/  :/' "$sb/m7lib.sh"
cp "$G/submodule_pin_not_downgraded_shard_lib.sh" "$sb/m8lib.sh"; sed -i "s/printf '1|hc_jobs rc %s/printf '3|hc_jobs rc %s/" "$sb/m8lib.sh"
o="$(bash -c '. "$1"; . "$2"; pin_default_jobs' _ "$sb/m7lib.sh" "$sb/hc/rc2.sh" 2>/dev/null)"; rc=$?; [ "$rc" != 2 ]; chk $? "J3m mutant: rc 2 no longer refused -> J3 detects it (rc $rc, out '$o')"
o="$(bash -c '. "$1"; . "$2"; pin_default_jobs' _ "$sb/m8lib.sh" "$sb/hc/rc3.sh" 2>/dev/null)"; [ "${o%%|*}" != 1 ]; chk $? "J2m mutant: rc 3 gives 3 jobs -> J2 detects it (got '$o')"

# M: paired mutations of a scratch copy of the shard files (fresh directory each, nothing is deleted)
mk() { mkdir "$sb/m$1" && cp "$G"/cm_submodule_pin_not_downgraded_{mutation_test.sh,shards.py,inventory.tsv,members.tsv,members_eq.tsv} "$sb/m$1"/ && cp "$G"/submodule_pin_not_downgraded_shard_lib.sh "$sb/m$1"/; }
mk 1; sed -i 's/h \* 33 + c/h * 31 + c/' "$sb/m1/submodule_pin_not_downgraded_shard_lib.sh"
python3 -I "$sb/m1/cm_submodule_pin_not_downgraded_shards.py" check "$N" >"$sb/m1.out" 2>&1; rc_m1=$?
[ "$rc_m1" = 1 ] && grep -q '^BAD  HASH' "$sb/m1.out"; chk $? "M1 bash hash drifts from the python hash -> check fails (rc $rc_m1)"
mk 2; sed -i 's/^            for m in ns\[1:\]:$/            for m in []:/' "$sb/m2/cm_submodule_pin_not_downgraded_shards.py"
python3 -I "$sb/m2/cm_submodule_pin_not_downgraded_shards.py" check "$N" >"$sb/m2.out" 2>&1; rc_m2=$?
[ "$rc_m2" = 1 ] && grep -q '^BAD  SPLIT' "$sb/m2.out"; chk $? "M2 inventory rows no longer united into groups -> a row is split over shards, check fails (rc $rc_m2)"
mk 3; awk -F'\t' 'BEGIN{OFS="\t"} /^#/ || done {print; next} {$3="no-such-mutant"; done=1; print}' "$G/cm_submodule_pin_not_downgraded_inventory.tsv" >"$sb/m3/cm_submodule_pin_not_downgraded_inventory.tsv"
python3 -I "$sb/m3/cm_submodule_pin_not_downgraded_shards.py" check "$N" >"$sb/m3.out" 2>&1; rc_m3=$?
[ "$rc_m3" = 1 ] && grep -q '^BAD  UNREG' "$sb/m3.out"; chk $? "M3 an inventory row names an unregistered mutant -> check fails (rc $rc_m3)"
python3 -I "$H" check 400 >"$sb/m4.out" 2>&1; rc_m4=$?
[ "$rc_m4" = 1 ] && grep -q '^BAD  EMPTY' "$sb/m4.out"; chk $? "M4 more shards than names -> an empty shard, check fails (rc $rc_m4)"
mk 5; sed -i 's/shard = {x: int(bh.get(root(x), .0.)) % n + 1 for x in nm}/shard = {x: (int(bh.get(root(x), "0")) + len(x)) % n + 1 for x in nm}/' "$sb/m5/cm_submodule_pin_not_downgraded_shards.py"
python3 -I "$sb/m5/cm_submodule_pin_not_downgraded_shards.py" check "$N" >"$sb/m5.out" 2>&1; rc_m5=$?
[ "$rc_m5" = 1 ] && grep -q '^BAD  SPLIT' "$sb/m5.out"; chk $? "M5 a name's shard depends on the name, not its group root -> groups split, check fails (rc $rc_m5)"
# U: the un-sharded mode (no MUT_SHARD) counts every name it classifies, so the "classified vs launched" check of the test holds there too (PR 127 R3-2)
unsh() { bash -c '. "$1"; . "$2"; declare -A shroot=(); shtot=0; shown=0; unset MUT_SHARD
    while IFS= read -r nm; do pin_owned "$nm"; done <"$3"; echo "$shown $shtot"' _ "$G/submodule_pin_not_downgraded_shard_lib.sh" "$1" "$sb/names" 2>/dev/null; }
o="$(unsh "$sb/pin_owned.fn")"; nn="$(wc -l <"$sb/names")"
[ "$o" = "$nn $nn" ] && [ "$nn" -ge 500 ]; chk $? "U1 un-sharded pin_owned: shown equals the number of names asked ('$o', names $nn)"
sed 's/^  shtot=\$((shtot+1)); \[ -z "\${MUT_SHARD:-}" \] && { shown=\$((shown+1)); return 0; }$/  shtot=$((shtot+1)); [ -z "${MUT_SHARD:-}" ] \&\& return 0/' "$sb/pin_owned.fn" >"$sb/pin_owned.m6"
! cmp -s "$sb/pin_owned.fn" "$sb/pin_owned.m6"; chk $? "U1m mutant is real: the old un-sharded early return differs from the function"
o="$(unsh "$sb/pin_owned.m6")"; [ "$o" != "$nn $nn" ]; chk $? "U1m mutant: early return before counting -> U1 detects it (got '$o')"
# L: every library the mutation test sources by name exists (a stale name only fails after Part 1, with exit 2) (PR 127 R3-3)
l_ok=0; nl=0
while IFS= read -r ln; do nl=$((nl+1)); [ -f "$G/$ln" ] || { l_ok=1; echo "  missing: $ln"; }; done < <(grep -o '\. "\$here/[^"]*"' "$T" | sed 's|^\. "\$here/||; s|"$||' | grep -v '^\.\./' | sort -u)
[ "$l_ok" = 0 ] && [ "$nl" -ge 1 ]; chk $? "L1 each library sourced next to the mutation test exists ($nl names)"
cp "$T" "$sb/mc.sh"; sed -i 's|submodule_pin_not_downgraded_shard_lib.sh"|submodule_pin_not_downgraded_shard_lib_gone.sh"|' "$sb/mc.sh"
lm=0; while IFS= read -r ln; do [ -f "$G/$ln" ] || lm=1; done < <(grep -o '\. "\$here/[^"]*"' "$sb/mc.sh" | sed 's|^\. "\$here/||; s|"$||' | grep -v '^\.\./' | sort -u)
[ "$lm" = 1 ]; chk $? "L1m mutant: a stale library name is detected"
echo "RESULT: $([ "$fail" = 0 ] && echo PASS || echo FAIL) (pass $pass, fail $fail)"
[ "$fail" = 0 ]
