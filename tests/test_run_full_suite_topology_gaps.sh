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
# --- review round 1 (PR 133) F4/F7/F6: precedence, integrity and map-row guards
# C11 a dirty tree beats the gaps (exit 10, never 13)
mk "$T/d"; echo a > "$T/d/notes.txt"; gitc "$T/d" add -A; gitc "$T/d" commit -q -m notes
setmap "$T/d" "$RY" "$RZ"; echo b >> "$T/d/notes.txt"
want "C11 dirty tracked file + every skip mapped: PARTIAL-DIRTY-TREE (exit 10), not the gaps verdict" "$R" "$T/d" 10 "^RESULT: PARTIAL-DIRTY-TREE" "^RESULT: PASS-FULL-WITH-TOPOLOGY-GAPS"
# C12 KNOWN beats the gaps (exit 7)
mk "$T/k"; printf '#!/bin/sh\necho boom\nexit 1\n' > "$T/k/tests/a/test_k.sh"; gitc "$T/k" add -A; gitc "$T/k" commit -q -m k
bash "$R" --root "$T/k" --generate-manifest --write >/dev/null 2>&1; gitc "$T/k" add -A; gitc "$T/k" commit -q -m km
setmap "$T/k" "$RY" "$RZ"
printf '# path\tsignature\ttracked_id\tnote\ntests/a/test_k.sh\treason:rc_1\tATM-1\topen\ntests/a/run_all.sh\treason:rc_1\tATM-2\topen\n' > "$T/known.tsv"
runx(){ nice -n 15 env -i PATH=/usr/bin:/bin HOME="$T" bash "$R" --root "$1" --out "$T/o.$$.$RANDOM" "${@:2}" >"$T/out" 2>&1; RC=$?; }
runx "$T/k" --known "$T/known.tsv"
if [ "$RC" = 7 ] && grep -q '^RESULT: PASS-FULL-WITH-KNOWN' "$T/out" && ! grep -q 'RESULT: PASS-FULL-WITH-TOPOLOGY-GAPS' "$T/out"; then ok "C12 a KNOWN failure + every skip mapped: PASS-FULL-WITH-KNOWN (exit 7) beats the gaps verdict"; else ko "C12 known+gaps (rc $RC, want 7)"; grep -E '^(RESULT|UNMAPPED|FAIL)' "$T/out" | head -5; fi
# C13 default set with a heavy unit not run beats the gaps (exit 5)
mk "$T/h"; mkdir -p "$T/h/tests/b"; printf '#!/bin/sh\nexit 0\n' > "$T/h/tests/b/test_chaos_h.sh"; gitc "$T/h" add -A; gitc "$T/h" commit -q -m h
bash "$R" --root "$T/h" --generate-manifest --write >/dev/null 2>&1; gitc "$T/h" add -A; gitc "$T/h" commit -q -m hm
setmap "$T/h" "$RY" "$RZ"
want "C13 a heavy unit not run + every skip mapped: PARTIAL-DEFAULT-SET (exit 5), not the gaps verdict" "$R" "$T/h" 5 "^RESULT: PARTIAL-DEFAULT-SET" "^RESULT: PASS-FULL-WITH-TOPOLOGY-GAPS"
# C14 a mapped row for a heavy unit that was not run is not STALE
setmap "$T/h" "$RY" "$RZ" "$(row tests/b/test_chaos_h.sh topology_unsupported)"
runit "$R" "$T/h"
if ! grep -q '^STALE topology row' "$T/out" && grep -q 'stale row(s)=0' "$T/out"; then ok "C14 a row of a unit that was not run is not reported stale"; else ko "C14 stale for an unrun unit"; fi
# C15/C16 the unit's own log is the evidence: a log altered or removed after the run (resume, same --out) is refused by the results-integrity check at load
# (so the sha256 compare inside the summary, and its None-body branch, cannot be reached from outside: reviewer mutants E2/E8 are equivalent behind this guard; C16b tests the function branch directly)
OUTD="$T/o_alt"; mk "$T/a"; setmap "$T/a" "$RY" "$RZ"
nice -n 15 env -i PATH=/usr/bin:/bin HOME="$T" bash "$R" --root "$T/a" --out "$OUTD" >"$T/out" 2>&1; rc0=$?
YL=$(python3 -I - "$OUTD" <<'PY'
import json,sys
for l in open(sys.argv[1]+"/results.jsonl"):
    r=json.loads(l)
    s=json.dumps(r)
    if r.get("verdict")=="SKIP" and "test_y" in s and "run_all" not in s:
        print(r["log"]); break
PY
)
if [ "$rc0" = 13 ] && [ -n "$YL" ] && [ -f "$OUTD/$YL" ]; then
  echo "tampered" >> "$OUTD/$YL"
  nice -n 15 env -i PATH=/usr/bin:/bin HOME="$T" bash "$R" --root "$T/a" --out "$OUTD" >"$T/out" 2>&1; RC=$?
  if [ "$RC" = 2 ] && grep -q 'results integrity: .*does not hash to its recorded log_sha256' "$T/out"; then ok "C15 a unit log altered after the run is refused at load (exit 2, results integrity), never read as mapped"; else ko "C15 altered log (rc $RC, want 2)"; head -3 "$T/out"; fi
  rm -f "$OUTD/$YL"
  nice -n 15 env -i PATH=/usr/bin:/bin HOME="$T" bash "$R" --root "$T/a" --out "$OUTD" >"$T/out" 2>&1; RC=$?
  if [ "$RC" = 2 ] && grep -q 'results integrity' "$T/out"; then ok "C16 a unit log removed after the run is refused at load (exit 2, results integrity), never read as mapped"; else ko "C16 removed log (rc $RC, want 2)"; head -3 "$T/out"; fi
else ko "C15/C16 setup (rc0 $rc0, log '$YL')"; fi
mk "$T/e"
# C16b the function branch: a missing unit log (body None) is never "mapped", even for a unit that has a row
if python3 -I - "$HERE/scripts/full_suite/run_full_suite.py" <<'PY'
import importlib.util,sys
sp=importlib.util.spec_from_file_location("rfs",sys.argv[1]); m=importlib.util.module_from_spec(sp); sp.loader.exec_module(m)
rows={"tests/a/test_y.sh":("topology_unsupported","e","CON-X")}
mem,why=m.topo_classify({"path":"tests/a/test_y.sh"},"topology_unsupported",None,rows)
assert mem==[] and why, (mem,why)
mem,why=m.topo_classify({"path":"tests/a/test_y.sh"},"topology_unsupported","",rows)
assert mem==["tests/a/test_y.sh"] and not why, (mem,why)
PY
then ok "C16b topo_classify: body None is unmapped, an empty body of a row-covered unit is mapped (the None branch has teeth)"; else ko "C16b topo_classify function branch"; fi
# C17 an absolute map path and a row for a file that does not exist are refused (exit 2)
setmap "$T/e" "$(row /etc/passwd topology_unsupported)"
want "C17 an absolute path row is refused (exit 2)" "$R" "$T/e" 2 "repository-relative"
setmap "$T/e" "$RY" "$(row tests/a/test_nowhere.sh topology_unsupported)"
want "C18 a row whose file does not exist is refused (exit 2)" "$R" "$T/e" 2 "does not exist"
# C19 an external --topology-map is never called the reviewed map
printf '# external\n%s\n%s\n' "$RY" "$RZ" > "$T/ext.tsv"
setmap "$T/e" "$RY" "$RZ"
runx "$T/e" --topology-map "$T/ext.tsv"
if [ "$RC" = 13 ] && grep -q '^RESULT: PASS-FULL-WITH-TOPOLOGY-GAPS .*external topology map' "$T/out" && ! grep -q 'on the reviewed topology map' "$T/out"; then ok "C19 an external --topology-map is labelled external, never the reviewed map"; else ko "C19 external map wording (rc $RC)"; grep '^RESULT' "$T/out" | cut -c1-260; fi
# C20 the covering run_all unit's own skip count must equal the names it prints
mk "$T/s"; printf '#!/bin/sh\necho "SKIP test_y.sh"\necho "SKIP y reason=topology_unsupported"\nexit 77\n' > "$T/s/tests/a/test_y.sh"; gitc "$T/s" add -A; gitc "$T/s" commit -q -m dupname
bash "$R" --root "$T/s" --generate-manifest --write >/dev/null 2>&1; gitc "$T/s" add -A; gitc "$T/s" commit -q -m dupm
setmap "$T/s" "$RY" "$RZ"
want "C20 run_all lists 3 SKIP names (a member printed a fake one) but says 2 skipped: unmapped (exit 6)" "$R" "$T/s" 6 "^UNMAPPED-SKIP  tests/a/run_all.sh: .*count"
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
# --- paired mutations for the review round 1 cases (each mutant must flip the matching case; mut_case NAME ROOT WANT_RC ANCHOR REPLACEMENT)
mut_case(){ restore; mutate "$4" "$5" || { ko "$1 mutation anchor"; return; }
  runit "$T/m/scripts/run_full_suite.sh" "$2"
  if [ "$RC" != "$3" ]; then ok "$1 (mutant rc $RC, the real engine gives $3)"; else ko "$1 mutant NOT detected (rc $RC)"; fi; restore; }
mut_move(){ # NAME ROOT WANT_RC BEFORE-ANCHOR: move the gaps verdict block (and, for E6, its flag) in front of BEFORE-ANCHOR
  restore; python3 - "$MPY" "$4" <<'PY' || { ko "$1 move anchor"; return; }
import sys
p,anchor=sys.argv[1:3]; s=open(p).read()
i=s.index('    if topo_gaps:\n'); j=s.index('        return 13\n',i)+len('        return 13\n')
blk=s[i:j]; s=s[:i]+s[j:]
flag='    topo_gaps = bool(cats["SKIP"]) and not topo_bad and bool(topo_ok)\n'
assert s.count(flag)==1 and s.count(anchor)==1,(s.count(flag),s.count(anchor))
s=s.replace(flag,''); s=s.replace(anchor,flag+blk+anchor)
open(p,'w').write(s)
PY
  runit "$T/m/scripts/run_full_suite.sh" "$2"
  if [ "$RC" != "$3" ]; then ok "$1 (mutant rc $RC, the real engine gives $3)"; else ko "$1 mutant NOT detected (rc $RC)"; fi; restore; }
mut_case "M5 mutant without the run_all count check loses C20" "$T/s" 6 'if len(cm_) != 1 or int(cm_[0]) != len(names):' 'if False:'
mut_case "M6 mutant without the row-file-exists check loses C18" "$T/e" 2 'if not os.path.isfile(os.path.join(root, p_)):' 'if False:'
setmap "$T/e" "$(row /etc/passwd topology_unsupported)"
mut_case "M7 mutant accepting an absolute path loses C17" "$T/e" 2 'p_.startswith("/") or ".." in p_.split("/")' '".." in p_.split("/")'
mut_case "M8 mutant calling an external map the reviewed one loses C19" "$T/r" 13 '            else "external"' '            else "reviewed"'
mut_move "M9 mutant with the gaps verdict before the dirty-tree verdict loses C11" "$T/d" 10 '    if dirty:
        out(
            f"RESULT: PARTIAL-DIRTY-TREE'
mut_move "M10 mutant with the gaps verdict before KNOWN loses C12" "$T/k" 7 '    if known_n:
        out(
            f"RESULT: PASS-FULL-WITH-KNOWN'
mut_move "M11 mutant with the gaps verdict before the default-set verdict loses C13" "$T/h" 5 '    if cats["SKIPPED-heavy"]:
        out('
setmap "$T/h" "$RY" "$RZ" "$(row tests/b/test_chaos_h.sh topology_unsupported)"
restore; mutate 'if p_ in run_paths and p_ not in topo_ok' 'if p_ not in topo_ok' && runit "$T/m/scripts/run_full_suite.sh" "$T/h"
if grep -q '^STALE topology row' "$T/out"; then ok "M12b the stale-row mutant prints the STALE line C14 forbids"; else ko "M12b stale mutant not visible"; fi; restore
restore; mutate 'return [], "log missing or does not match its recorded sha256"' 'body = ""'
if ! python3 -I - "$MPY" 2>/dev/null <<'PY'
import importlib.util,sys
sp=importlib.util.spec_from_file_location("rfsm",sys.argv[1]); m=importlib.util.module_from_spec(sp); sp.loader.exec_module(m)
rows={"tests/a/test_y.sh":("topology_unsupported","e","CON-X")}
mem,why=m.topo_classify({"path":"tests/a/test_y.sh"},"topology_unsupported",None,rows)
assert mem==[] and why
PY
then ok "M13 mutant reading a missing log as empty text maps the unit and loses C16b"; else ko "M13 mutant not detected by C16b"; fi
restore
# Reviewer mutant E1 (a flipping SKIP counted as mapped) is EQUIVALENT behind an existing guard: a flipping unit also adds to
# `bad` (RESULT: FAIL, exit 1) before the gaps verdict is reached.
# E2 (unit-log sha not compared in the summary) is NOT equivalent: the load-time results-integrity check runs only when a run
# is RESUMED, so a log altered DURING a fresh run (here by a later unit) reaches the summary and only the sha compare stops it
# (PR 133 round 2, N5; the C15/C16 cases above are the resume path and do not cover this).
mk "$T/n5"; mkdir -p "$T/n5/tests/z"; setmap "$T/n5" "$RY" "$RZ"
printf '#!/bin/sh\nfor f in $(grep -rl "SKIP y reason" "%s"/o_n5*/logs 2>/dev/null); do echo tampered >>"$f"; done\nexit 0\n' "$T" > "$T/n5/tests/z/test_zz.sh"
chmod +x "$T/n5/tests/z/test_zz.sh"; gitc "$T/n5" add -A; gitc "$T/n5" commit -q -m late-unit
bash "$R" --root "$T/n5" --generate-manifest --write >/dev/null 2>&1; gitc "$T/n5" add -A; gitc "$T/n5" commit -q -m late-manifest
nice -n 15 env -i PATH=/usr/bin:/bin HOME="$T" bash "$R" --root "$T/n5" --out "$T/o_n5" >"$T/out" 2>&1; rc=$?
if [ "$rc" = 6 ] && grep -q 'log missing or does not match its recorded sha256' "$T/out" && ! grep -q '^RESULT: PASS-FULL-WITH-TOPOLOGY-GAPS' "$T/out"; then ok "N5 a unit log altered by a later unit of the SAME run is refused (exit 6), not excused as a mapped gap"
else ko "N5 later-unit log tamper (rc $rc)"; grep -E '^(RESULT|UNMAPPED|run_full)' "$T/out" | head -5; fi
# N5 mutant: the summary no longer compares the unit-log sha256 (reviewer mutant E2), so the tampered log is read as it is
restore; mutate 'and hashlib.sha256(body_).hexdigest() == o["log_sha256"]' 'and True' || exit 2
nice -n 15 env -i PATH=/usr/bin:/bin HOME="$T" bash "$T/m/scripts/run_full_suite.sh" --root "$T/n5" --out "$T/o_n5m" >"$T/out" 2>&1; rc=$?
mkdir -p "$T/o_n5m"
if [ "$rc" = 13 ]; then ok "N5 mutant without the unit-log sha compare excuses the tampered unit as a gap (so the N5 case has teeth)"; else ko "N5 mutant not detected (rc $rc)"; fi
restore
echo "test_run_full_suite_topology_gaps: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
