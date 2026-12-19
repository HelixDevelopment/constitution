#!/usr/bin/env bash
# Test suite for scripts/review/pre_review_checklist.sh: real git repos in a mktemp dir, no git mocks.
# Part 1 scenarios (good PASS / bad FAIL / BLIND). Part 2 paired mutants: tests/review/mutants/M*.sed are
# replayable sed scripts applied to a copy of the script; every mutant must be killed by part 1 or by the needle.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
ROOT="$(cd "$HERE/../.." && pwd -P)"
SUT="$ROOT/scripts/review/pre_review_checklist.sh"
. "$ROOT/scripts/lib/safe_rm.sh"
T=$(mktemp -d "${TMPDIR:-/tmp}/prechk-test.XXXXXX") || exit 2
trap 'SAFE_RM_ALLOWED_ROOTS="${TMPDIR:-/tmp}" safe_rm_rf "$T"' EXIT
U=$(id -un)
PASS=0; FAILN=0
ok() { PASS=$((PASS+1)); }
ko() { FAILN=$((FAILN+1)); echo "TEST-FAIL: $*"; }
UNF="UNFI""LED"; MO="<<<""<<<<"; MC=">>>"">>>>"; MM="==""====="
TR=$'\n\nRoadmap-Item: CON-PENDING-REVIEW-CHECKLIST\nCo-Authored-By: T <t@example.invalid>'
G() { git -C "$R" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false -c core.hooksPath=/dev/null "$@"; }
mk() { # mk <name>: new repo $R with a base commit holding docs/old.md (rev 3) and base tag
  R="$T/$1"; mkdir -p "$R/docs"; git -C "$R" init -q; printf '# O\n\n**Revision:** 3\n**Last modified:** 2026-01-01T00:00:00Z\n' >"$R/docs/old.md"
  echo x >"$R/f.txt"; G add -A; G commit -q -m base; G tag base; }
cm() { G add -A; G commit -q --allow-empty-message -m "$1" "${@:2}"; }
run() { # run <script> [args]: sets OUT, RC
  OUT=$(bash "${S:-$SUT}" --repo "$R" --base base --no-needle "$@" 2>&1); RC=$?; }
expect() { # expect <label> <rc> <check-line>
  run "${@:4}"; if [ "$RC" -eq "$2" ] && grep -qx "$3" <<<"$OUT"; then ok; else ko "$1 (rc=$RC, want $2, line '$3')"; fi; }
scen() { # scen <script-under-test-name>: all scenarios
  mk g; echo y >"$R/n.txt"; cm "chore: ok$TR"; expect good-all 0 "CHECK b-trailer PASS"
  grep -qx "VERDICT: PASS" <<<"$OUT" && ok || ko "good verdict"
  mk a; echo y >"$R/n.txt"; G add -A; G -c user.email= commit -q -m "x$TR" 2>/dev/null; expect a-email 1 "CHECK a-email FAIL"
  mk b1; echo y >"$R/n.txt"; cm "x"$'\n\nRoadmap-Item: nonsense\nCo-Authored-By: T <t@example.invalid>'; expect b-badvalue 1 "CHECK b-trailer FAIL"
  mk b2; echo y >"$R/n.txt"; cm "x"$'\n\nRoadmap-Item: CON-PENDING-X\n\nCo-Authored-By: T <t@example.invalid>'; expect b-blank-between 1 "CHECK b-trailer FAIL"
  mk b3; echo y >"$R/n.txt"; cm "x"$'\nRoadmap-Item: CON-PENDING-X\nCo-Authored-By: T <t@example.invalid>'; expect b-no-blank-before 1 "CHECK b-trailer FAIL"
  mk b4; echo y >"$R/n.txt"; cm "x"$'\n\nCo-Authored-By: T <t@example.invalid>\nRoadmap-Item: CON-PENDING-X'; expect b-wrong-order 1 "CHECK b-trailer FAIL"
  mk b5; echo y >"$R/n.txt"; cm "x"$'\n\nRoadmap-Item: CON-123\nCo-Authored-By: T <t@example.invalid>'; expect b-real-id 0 "CHECK b-trailer PASS"
  mk c1; echo "$UNF" >"$R/n.txt"; cm "x$TR"; expect c-added 1 "CHECK c-unfiled FAIL"
  mk c2; echo y >"$R/n.txt"; cm "x $UNF$TR"; expect c-message 1 "CHECK c-unfiled FAIL"
  mk d1; printf '# O\n\n**Revision:** 3\n**Last modified:** 2026-02-01T00:00:00Z\n\nz\n' >"$R/docs/old.md"; cm "x$TR"; expect d-notbumped 1 "CHECK d-docrev FAIL"
  mk d2; printf '# O\n\n**Revision:** 4\n**Last modified:** 2026-02-01T00:00:00Z\n\nz\n' >"$R/docs/old.md"; cm "x$TR"; expect d-bumped 0 "CHECK d-docrev PASS"
  mk d3; printf '# New\n\nno header\n' >"$R/docs/new.md"; cm "x$TR"; expect d-newnoheader 1 "CHECK d-docrev FAIL"
  mk e1; echo "/home/$U/p" >"$R/n.txt"; cm "x$TR"; expect e-home 1 "CHECK e-userpath FAIL"
  grep -q "$U" <<<"$OUT" && ko "e leaked the username in output" || ok
  mk e2; echo "/home/${U}2/p" >"$R/n.txt"; cm "x$TR"; expect e-boundary 0 "CHECK e-userpath PASS"
  mk e3; echo "${HOME}/p" >"$R/n.txt"; cm "x$TR"; expect e-homevalue 1 "CHECK e-userpath FAIL"
  mk f1; printf '%s a\n' "$MO" >"$R/n.txt"; cm "x$TR"; expect f-open-only 1 "CHECK f-conflict FAIL"
  mk f2; printf '%s\nx\n%s\n' "$MM" "$MC" >"$R/n.txt"; cm "x$TR"; expect f-close 1 "CHECK f-conflict FAIL"
  mk f3; printf 'Title\n%s\n' "$MM" >"$R/n.md"; cm "x$TR"; expect f-setext-sep-only-ok 0 "CHECK f-conflict PASS"
  mk g1; echo y >"$R/n.txt"; cm "x$TR"; printf 'docs/\n' >"$T/man1"; expect g-outside 1 "CHECK g-manifest FAIL" --manifest "$T/man1"
  printf 'n.txt\n# c\n' >"$T/man2"; expect g-inside 0 "CHECK g-manifest PASS" --manifest "$T/man2"
  expect g-unreadable 2 "CHECK g-manifest BLIND" --manifest "$T/nope"
  mk z; expect empty-range-blind 2 "VERDICT: BLIND"
  run --head nonexistent; [ "$RC" -eq 2 ] && ok || ko "bad head ref must be BLIND (rc=$RC)"
  R="$T/notrepo"; mkdir -p "$R"; run; [ "$RC" -eq 2 ] && ok || ko "non repo must be BLIND (rc=$RC)"
}
S="$SUT"; scen
# needle on, real run on a good repo: must print NEEDLE line and exit 0
mk ng; echo y >"$R/n.txt"; cm "x$TR"
OUT=$(bash "$SUT" --repo "$R" --base base 2>&1); RC=$?
{ [ $RC -eq 0 ] && grep -q '^NEEDLE all checks discriminate' <<<"$OUT"; } && ok || ko "needle run (rc=$RC)"
# paired mutants
KILLED=0; TOTAL=0
for m in "$HERE"/mutants/M*.sed; do
  [ -e "$m" ] || continue; TOTAL=$((TOTAL+1)); name=$(basename "$m" .sed)
  MT="$T/mut_$name"; mkdir -p "$MT/scripts/review"; ln -s "$ROOT/scripts/lib" "$MT/scripts/lib"; ln -s "$ROOT/scripts/testing" "$MT/scripts/testing"
  sed -f "$m" "$SUT" >"$MT/scripts/review/pre_review_checklist.sh"
  if cmp -s "$SUT" "$MT/scripts/review/pre_review_checklist.sh"; then ko "mutant $name does not change the script"; continue; fi
  bash -n "$MT/scripts/review/pre_review_checklist.sh" 2>/dev/null || { ko "mutant $name is not valid bash"; continue; }
  before=$FAILN; S="$MT/scripts/review/pre_review_checklist.sh"; scen >"$T/mut_$name.log" 2>&1
  nf=$(grep -c '^TEST-FAIL' "$T/mut_$name.log")
  # also the needle: a mutant that the needle turns BLIND counts as killed
  nrc=0; bash "$S" --repo "$R" --base base >/dev/null 2>&1 || nrc=$?
  if [ "$nf" -gt 0 ] || [ "$nrc" -eq 2 ]; then KILLED=$((KILLED+1)); echo "mutant $name killed (scenario failures $nf, needle rc $nrc)"; else ko "mutant $name SURVIVED"; fi
  FAILN=$before
done
[ "$KILLED" -eq "$TOTAL" ] || FAILN=$((FAILN+1))
echo "scenarios passed: $PASS ; failed: $FAILN ; mutants killed: $KILLED/$TOTAL"
[ "$FAILN" -eq 0 ] && { echo "RESULT: PASS"; exit 0; } || { echo "RESULT: FAIL"; exit 1; }
