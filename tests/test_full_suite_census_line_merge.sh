#!/usr/bin/env bash
# tests/test_full_suite_census_line_merge.sh -- SPEED WAVE S6 (CON-PENDING-SPEED-S6): the numeric census line is
# not stored in the tracked full-suite guide, so two branches that each add a suite no longer conflict there.
# Oracle strategy: SPECIFIED (exit-code contract of scripts/run_full_suite.sh: a census file without a manifest
# row exits 3) + INVARIANT (git's own merge result: zero conflicted files). Every case builds a throwaway git root
# under mktemp; the operator checkout, the tracker DB and Jev state are never touched. FSR_RUNNER selects the runner
# under test (the paired mutation / the RED run points it at the pre-S6 runner). Failing checks print `FAIL `.
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
R=${FSR_RUNNER:-$HERE/scripts/run_full_suite.sh}
T=$(mktemp -d "${TMPDIR:-/tmp}/s6_census.XXXXXX") || exit 2
: "${T:?}"
. "$HERE/scripts/lib/safe_rm.sh" || exit 2
trap 'TMPDIR="$(dirname "$T")" safe_rm_rf "${T:?}" >/dev/null 2>&1' EXIT
pass=0; fail=0
ok(){ pass=$((pass+1)); echo "ok   $1"; }
ko(){ fail=$((fail+1)); echo "FAIL $1"; }
chk(){ if [ "$2" = "$3" ]; then ok "$1"; else ko "$1 (want '$3' got '$2')"; fi; }
g(){ git -C "$1" -c user.email=a@b -c user.name=t "${@:2}"; }
gen(){ bash "$R" --root "$1" --generate-manifest --write >/dev/null 2>&1; }
vfy(){ bash "$R" --root "$1" --verify-manifest >"$2" 2>&1; RC=$?; }
sut(){ mkdir -p "$(dirname "$1/$2")"; printf '#!/usr/bin/env bash\nexit 0\n' > "$1/$2"; }

# fixture: a root with several suites, a manifest and a guide with the census block
F="$T/root"; mkdir -p "$F/tests/a" "$F/config" "$F/docs/guides"
printf 'ceiling=2\nadopted_rows=2\n' > "$F/config/full_suite_excluded_ratchet_baseline.txt"
for n in test_b1 test_b2 test_m1 test_m2 test_y1; do sut "$F" "tests/$n.sh"; done
printf 'x\n<!-- census:begin -->\ncensus: placeholder\n<!-- census:end -->\ny\n' > "$F/docs/guides/full_suite_runner_guide.md"
git init -q "$F" && g "$F" add -A && g "$F" commit -q -m init
gen "$F"; bash "$R" --root "$F" --sync-guide >/dev/null 2>&1
g "$F" add -A && g "$F" commit -q -m base
vfy "$F" "$T/v0.log"; chk "golden: clean fixture verifies" "$RC" "0"
BASE=$(g "$F" rev-parse --abbrev-ref HEAD)

# 1. a suite file without a manifest row still exits 3 (the rule is not relaxed)
sut "$F" tests/test_norow.sh
vfy "$F" "$T/v1.log"; chk "adding a suite without a row exits 3" "$RC" "3"
grep -q 'census file without manifest row: tests/test_norow.sh' "$T/v1.log" && ok "...and names the file" || ko "...and names the file"
rm -f "$F/tests/test_norow.sh"

# 2. negative control: a hand-edited guide block is still refused
cp "$F/docs/guides/full_suite_runner_guide.md" "$T/guide.keep"
sed -i 's/^census .*$/census: hand edited/' "$F/docs/guides/full_suite_runner_guide.md"
vfy "$F" "$T/v2.log"; chk "negative control: hand-edited block exits 3" "$RC" "3"
cp "$T/guide.keep" "$F/docs/guides/full_suite_runner_guide.md"

# 3. two branches each add a suite of a different class: they must merge with no conflict
mkdir -p "$F/tests/zz/fixtures"
branch(){ # $1 name, $2 file to add
  g "$F" checkout -q -b "$1" "$BASE"; sut "$F" "$2"; gen "$F"; bash "$R" --root "$F" --sync-guide >/dev/null 2>&1
  g "$F" add -A; g "$F" commit -q -m "$1"; }
branch ba tests/test_a1.sh
branch bz tests/zz/fixtures/test_z1.sh
g "$F" checkout -q ba; RCC=$?
chk "checkout ba rc 0" "$RCC" "0"
g "$F" merge -q --no-edit bz >"$T/merge.log" 2>&1; RCM=$?
chk "merge rc 0" "$RCM" "0"
[ -f "$F/tests/test_a1.sh" ] && [ -f "$F/tests/zz/fixtures/test_z1.sh" ]; chk "both added suites exist after merge" "$?" "0"
CONF=$(g "$F" diff --name-only --diff-filter=U | wc -l)
chk "two suite-adding branches merge with 0 conflicted files" "$CONF" "0"
g "$F" diff --name-only --diff-filter=U | sed 's/^/  conflicted: /'
if [ "$CONF" = 0 ]; then vfy "$F" "$T/v3.log"; chk "merged tree still verifies" "$RC" "0"; fi

# 4. the tracked guide of this repository holds no numeric census
BLK=$(awk '/^<!-- census:begin -->$/{f=1;next}/^<!-- census:end -->$/{f=0}f' "$HERE/docs/guides/full_suite_runner_guide.md")
if printf '%s' "$BLK" | grep -Eq 'total=|[a-z]+/[a-z]+=[0-9]'; then ko "tracked guide block has no census numbers"; else ok "tracked guide block has no census numbers"; fi
echo "RESULT: pass=$pass fail=$fail"; [ "$fail" = 0 ]
