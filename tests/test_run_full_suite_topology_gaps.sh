#!/usr/bin/env bash
# tests/test_run_full_suite_topology_gaps.sh -- PASS-FULL-WITH-TOPOLOGY-GAPS of scripts/full_suite/run_full_suite.py
# (operator decision 2026-12-24, option D; sections 11.4.135 topology map, 11.4.118 honest gaps, 11.4.201 guard honesty).
# Oracle: SPECIFIED -- the verdict is PASS-FULL-WITH-TOPOLOGY-GAPS (exit 13) only when every SKIP unit's skipped member is a
# row of config/full_suite_topology_skips.tsv and the unit reported that row's reason; any unmapped SKIP, a wrong reason,
# an empty or absent map keeps PARTIAL-SKIPS (exit 6); a FAIL beats the gaps; a stale row is listed, not fatal.
# Cases run the real engine on a synthetic git root under mktemp (tests that exit 77 by design, no mock of the engine).
# Paired mutations (section 1.1) edit a COPY of the engine and the matching case must then fail.
# EVIDENCE CLASS  gate-logic only (section 11.4.289). EXIT 0 all pass, 1 any FAIL line, 2 setup error.
set -u
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd) || exit 2
T=$(mktemp -d) || exit 2
: "${T:?}"
. "$HERE/scripts/lib/safe_rm.sh" || exit 2
cleanup() { TMPDIR="$(dirname "$T")" safe_rm_rf "${T:?}" >/dev/null 2>&1; }
trap cleanup EXIT
pass=0; fail=0
ok(){ pass=$((pass+1)); echo "ok   $1"; }
ko(){ fail=$((fail+1)); echo "FAIL $1"; }
gitc(){ git -C "$1" -c user.email=a@b -c user.name=t "${@:2}"; }
TAB=$(printf '\t')
MAP=config/full_suite_topology_skips.tsv
# mk DIR: a git root with run_all.sh, members x (pass), y (skip topology_unsupported), z (skip hardware_not_present)
mk(){ d=$1; mkdir -p "$d/tests/a" "$d/config"
  printf 'ceiling=2\nadopted_rows=2\n' > "$d/config/full_suite_excluded_ratchet_baseline.txt"
  cp "$HERE/scripts/fastcycle/tests/run_all.sh" "$d/tests/a/run_all.sh"
  printf '#!/bin/sh\nexit 0\n' > "$d/tests/a/test_x.sh"
  printf '#!/bin/sh\necho "SKIP y reason=topology_unsupported"\nexit 77\n' > "$d/tests/a/test_y.sh"
  printf '#!/bin/sh\necho "SKIP z reason=hardware_not_present"\nexit 77\n' > "$d/tests/a/test_z.sh"
  git init -q "$d" && gitc "$d" add -A && gitc "$d" commit -q -m init
  bash "$HERE/scripts/run_full_suite.sh" --root "$d" --generate-manifest --write >/dev/null 2>&1
  gitc "$d" add -A && gitc "$d" commit -q -m manifest; }
# setmap DIR [rows...]: write the map (header comment + the given rows) and commit it
setmap(){ d=$1; shift; { echo "# topology map under test"; for r in "$@"; do printf '%s\n' "$r"; done; } > "$d/$MAP"
  gitc "$d" add -A; gitc "$d" commit -q -m map --allow-empty; }
row(){ printf '%s\t%s\t%s\t%s' "$1" "$2" "consumer tree absent" "CON-PENDING-TOPOLOGY"; }
RY=$(row tests/a/test_y.sh topology_unsupported)
RZ=$(row tests/a/test_z.sh hardware_not_present)
# run RUNNER DIR -> $T/out, RC
runit(){ nice -n 15 env -i PATH=/usr/bin:/bin HOME="$T" bash "$1" --root "$2" --out "$T/o.$$.$RANDOM" >"$T/out" 2>&1; RC=$?; }
want(){ # name runner dir rc pattern [absent-pattern]
  runit "$2" "$3"
  if [ "$RC" = "$4" ] && grep -q -- "$5" "$T/out" && { [ -z "${6:-}" ] || ! grep -q -- "$6" "$T/out"; }; then ok "$1"
  else ko "$1 (rc $RC, want $4; pattern '$5')"; grep -E '^(RESULT|UNMAPPED|TOPOLOGY|STALE|run_full)' "$T/out" | head -5; fi; }
R=$HERE/scripts/run_full_suite.sh
mk "$T/r" || exit 2
want "C1 no map file: PARTIAL-SKIPS (nothing is excused)" "$R" "$T/r" 6 "^RESULT: PARTIAL-SKIPS"
setmap "$T/r"
want "C6 map with no rows: PARTIAL-SKIPS" "$R" "$T/r" 6 "^RESULT: PARTIAL-SKIPS"
setmap "$T/r" "$RY"
want "C3 one of two skips unmapped: PARTIAL-SKIPS and the unmapped unit is named" "$R" "$T/r" 6 "^UNMAPPED-SKIP  tests/a/test_z.sh"
want "C3b the covering run_all unit names the unmapped member" "$R" "$T/r" 6 "^UNMAPPED-SKIP  tests/a/run_all.sh: skipped member(s) not on the map: tests/a/test_z.sh"
setmap "$T/r" "$RY" "$RZ"
want "C2 every skipped member mapped with its reason: PASS-FULL-WITH-TOPOLOGY-GAPS, exit 13" "$R" "$T/r" 13 "^RESULT: PASS-FULL-WITH-TOPOLOGY-GAPS"
grep -q '^TOPOLOGY-SKIP  tests/a/test_y.sh  reason=topology_unsupported  item=CON-PENDING-TOPOLOGY' "$T/out" \
  && grep -q '^TOPOLOGY-SKIP  tests/a/test_z.sh  reason=hardware_not_present' "$T/out" && ok "C2b each gap is a TOPOLOGY-SKIP line (the release changelog enumerates them)" || ko "C2b gap lines"
grep -q '^topology map: .*stale row(s)=0' "$T/out" && ok "C2c summary names the map hash and counts" || ko "C2c map line"
# wrong reason on a mapped row
setmap "$T/r" "$(row tests/a/test_y.sh hardware_not_present)" "$RZ"
want "C4 row with the wrong reason is refused: PARTIAL-SKIPS" "$R" "$T/r" 6 "reported reason 'topology_unsupported' but the map row says 'hardware_not_present'"
# stale row: a member that passes
setmap "$T/r" "$RY" "$RZ" "$(row tests/a/test_x.sh topology_unsupported)"
want "C5 a stale row (member ran and passed) is listed, the verdict stays" "$R" "$T/r" 13 "^STALE topology row .*tests/a/test_x.sh"
# a canon-runnable test that newly skips, not on the map
printf '#!/bin/sh\necho "SKIP x reason=topology_unsupported"\nexit 77\n' > "$T/r/tests/a/test_x.sh"; gitc "$T/r" add -A; gitc "$T/r" commit -q -m xskip
setmap "$T/r" "$RY" "$RZ"
want "C9 a newly skipped, unmapped test keeps PARTIAL-SKIPS" "$R" "$T/r" 6 "^UNMAPPED-SKIP  tests/a/test_x.sh"
printf '#!/bin/sh\nexit 0\n' > "$T/r/tests/a/test_x.sh"; gitc "$T/r" add -A; gitc "$T/r" commit -q -m xpass
# FAIL beats the gaps
printf '#!/bin/sh\nexit 1\n' > "$T/r/tests/a/test_w.sh"; gitc "$T/r" add -A; gitc "$T/r" commit -q -m w
bash "$R" --root "$T/r" --generate-manifest --write >/dev/null 2>&1; gitc "$T/r" add -A; gitc "$T/r" commit -q -m wm
want "C7 an unexplained FAIL beats every mapped gap: RESULT FAIL" "$R" "$T/r" 1 "^RESULT: FAIL"
# no SKIP at all: PASS-FULL, rows are stale
mk "$T/p" || exit 2
printf '#!/bin/sh\nexit 0\n' > "$T/p/tests/a/test_y.sh"; printf '#!/bin/sh\nexit 0\n' > "$T/p/tests/a/test_z.sh"; gitc "$T/p" add -A; gitc "$T/p" commit -q -m allpass
setmap "$T/p" "$RY" "$RZ"
want "C10 nothing skipped: PASS-FULL (not the gaps word), rows reported stale" "$R" "$T/p" 0 "^RESULT: PASS-FULL (every unit run, none skipped" "PASS-FULL-WITH-TOPOLOGY-GAPS"
# malformed map rows: refused with exit 2 before anything runs
setmap "$T/r" "tests/a/test_y.sh${TAB}topology_unsupported${TAB}evidence"
want "C8a a 3-column row is refused (exit 2)" "$R" "$T/r" 2 "want 4 non-empty TAB columns"
setmap "$T/r" "$(row tests/a/test_y.sh consumer_data_absent)"
want "C8b a reason outside the closed 11.4.69 set is refused (exit 2)" "$R" "$T/r" 2 "closed section 11.4.69 set"
setmap "$T/r" "$RY" "$RY"
want "C8c a duplicate path is refused (exit 2)" "$R" "$T/r" 2 "duplicate path"
setmap "$T/r" "$(row ../etc/passwd topology_unsupported)"
want "C8d a path with .. is refused (exit 2)" "$R" "$T/r" 2 "repository-relative"
# --- paired mutations of a COPY of the engine
mkdir -p "$T/m/scripts"; cp -r "$HERE/scripts/run_full_suite.sh" "$HERE/scripts/full_suite" "$HERE/scripts/lib" "$T/m/scripts/"
MPY=$T/m/scripts/full_suite/run_full_suite.py
mutate(){ python3 - "$MPY" "$1" "$2" <<'PY'
import sys
p,a,b=sys.argv[1:4]; s=open(p).read()
if s.count(a)!=1: sys.exit("mutation anchor not found exactly once: "+a[:60])
open(p,"w").write(s.replace(a,b))
PY
}
restore(){ cp "$HERE/scripts/full_suite/run_full_suite.py" "$MPY"; }
mk "$T/q" || exit 2
setmap "$T/q" "$RY"                       # z is unmapped
# M1: unmapped skip units no longer block the gaps verdict
mutate 'topo_gaps = bool(cats["SKIP"]) and not topo_bad and bool(topo_ok)' 'topo_gaps = bool(cats["SKIP"]) and bool(topo_ok)' || exit 2
runit "$T/m/scripts/run_full_suite.sh" "$T/q"
if [ "$RC" = 13 ]; then ok "M1 mutant ignoring unmapped skips yields the gaps verdict (so C3 has teeth)"; else ko "M1 mutant not detected by C3 (rc $RC)"; fi
restore
# M2: the reason is no longer compared
setmap "$T/q" "$(row tests/a/test_y.sh hardware_not_present)" "$RZ"
mutate 'if row[0] != reason:' 'if False:' || exit 2
runit "$T/m/scripts/run_full_suite.sh" "$T/q"
if [ "$RC" = 13 ]; then ok "M2 mutant without the reason check accepts a wrong reason (so C4 has teeth)"; else ko "M2 mutant not detected by C4 (rc $RC)"; fi
restore
# M3: a SKIP of the covering run_all unit is accepted without checking its members against the map
setmap "$T/q" "$RY" "$RZ"
printf '#!/bin/sh\necho "SKIP x reason=topology_unsupported"\nexit 77\n' > "$T/q/tests/a/test_x.sh"; gitc "$T/q" add -A; gitc "$T/q" commit -q -m xs
runit "$T/m/scripts/run_full_suite.sh" "$T/q"
grep -q 'skipped member(s) not on the map: tests/a/test_x.sh' "$T/out" || ko "M3 control: the unmodified engine names the unmapped member"
mutate 'elif mp in rows:' 'elif True:' || exit 2
runit "$T/m/scripts/run_full_suite.sh" "$T/q"
if ! grep -q 'skipped member(s) not on the map' "$T/out"; then ok "M3 mutant trusting member names without the map rows loses the member check (so C3b has teeth)"; else ko "M3 mutant not detected"; fi
restore
# M4: stale rows are no longer reported
setmap "$T/q" "$RY" "$RZ" "$(row tests/a/test_w.sh topology_unsupported)"
printf '#!/bin/sh\nexit 0\n' > "$T/q/tests/a/test_x.sh"; gitc "$T/q" add -A; gitc "$T/q" commit -q -m xp
setmap "$T/q" "$RY" "$RZ" "$(row tests/a/test_x.sh topology_unsupported)"
mutate 'stale_rows = sorted(p_ for p_ in topo_rows if p_ in run_paths and p_ not in topo_ok)' 'stale_rows = []' || exit 2
runit "$T/m/scripts/run_full_suite.sh" "$T/q"
if ! grep -q '^STALE topology row' "$T/out"; then ok "M4 mutant without stale detection prints no STALE line (so C5 has teeth)"; else ko "M4 mutant not detected"; fi
restore
echo "test_run_full_suite_topology_gaps: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
