#!/usr/bin/env bash
# tests/test_run_full_suite_unit_timeouts.sh -- the declared per-unit timeout table of scripts/run_full_suite.sh
# (config/full_suite_unit_timeouts.tsv; CON-PENDING-MANIFEST-PER-ROW-TIMEOUT).
#
# Oracle strategy: SPECIFIED + DERIVED. Specification: the runner guide paragraph on the table -- a unit with a row
# gets max(default, row), a unit without a row keeps the default, a malformed / duplicate / non-entry row is refused
# (exit 3). Derived oracle: the unit's own wall clock (sleep N) against the timer; a unit that sleeps 4 s passes a
# 30 s timer and is TIMEOUT at a 2 s timer, so the verdict itself shows which timer applied, and the recorded
# `timeout` field of results.jsonl shows the effective timer. Every case builds a synthetic git root under mktemp and
# runs the real runner against it. Paired mutations: tests/test_run_full_suite_unit_timeouts_mutations.sh
# (FSR_RUNNER selects the runner under test). Every failing check prints a line that starts with `FAIL `.
set -u
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
R=${FSR_RUNNER:-$HERE/scripts/run_full_suite.sh}
T=$(mktemp -d "${TMPDIR:-/tmp}/rfs_unit_tmo.XXXXXX") || exit 2
: "${T:?}"
export FULL_SUITE_TMPDIR="$T"
. "$HERE/scripts/lib/safe_rm.sh" || exit 2
cleanup() { TMPDIR="$(dirname "$T")" safe_rm_rf "${T:?}" >/dev/null 2>&1; }
trap cleanup EXIT
pass=0; fail=0
ok(){ pass=$((pass+1)); echo "ok   $1"; }
ko(){ fail=$((fail+1)); echo "FAIL $1"; }
chk(){ if [ "$2" = "$3" ]; then ok "$1"; else ko "$1 (want '$3' got '$2')"; fi; }
has(){ if grep -qE -- "$2" "$3" 2>/dev/null; then ok "$1"; else ko "$1 (no /$2/ in $3)"; fi; }
gitc(){ git -C "$1" -c user.email=a@b -c user.name=t "${@:2}"; }
mkroot(){ # $1 dir: git repo with the declared excluded-set ceiling every scratch root needs
  mkdir -p "$1/tests/a" "$1/config"
  printf 'ceiling=2\nadopted_rows=2\n' > "$1/config/full_suite_excluded_ratchet_baseline.txt"
  git init -q "$1" && gitc "$1" add -A && gitc "$1" commit -q -m init
}
sut(){ local f="$1/$2"; mkdir -p "$(dirname "$f")"; shift 2; { echo '#!/usr/bin/env bash'; printf '%s\n' "$@"; } > "$f"; }
gen(){ bash "$R" --root "$1" --generate-manifest --write >/dev/null 2>&1; }
commit(){ gitc "$1" add -A && gitc "$1" commit -q -m "$2"; }
run(){ local r=$1 o=$2; shift 2; bash "$R" --root "$r" --out "$o" "$@" >"$o.log" 2>&1; RC=$?; }
vfy(){ bash "$R" --root "$1" --verify-manifest >"$2" 2>&1; RC=$?; }
field(){ python3 -I -c 'import json,sys
v=""
for l in open(sys.argv[1]+"/results.jsonl"):
    o=json.loads(l)
    if o.get("path")==sys.argv[2]: v=str(o.get(sys.argv[3]))
print(v)' "$1" "$2" "$3" 2>/dev/null; }
# tab(): write the table from "path|seconds|evidence" lines given as arguments
tab(){ local f="$1/config/full_suite_unit_timeouts.tsv"; shift; : > "$f"; local l; for l in "$@"; do printf '%s\n' "${l//|/$'\t'}" >> "$f"; done; }

# fixture: slow (4 s, healthy), hang (60 s, no row), fast (instant)
B="$T/b"; mkroot "$B"
sut "$B" tests/a/test_slow.sh 'sleep 4' 'echo "passed=1 failed=0"'
sut "$B" tests/a/test_hang.sh 'sleep 60'
sut "$B" tests/a/test_fast.sh 'echo "passed=1 failed=0"'
sut "$B" tests/c/test_slow.sh 'echo "passed=1 failed=0"'   # same basename as tests/a/test_slow.sh, other directory
sut "$B" tests/b/run_all.sh 'echo "passed=1 failed=0"'      # a run_all unit: 2x default
gen "$B"; commit "$B" manifest

# 1 control: no table file -> the global timer applies to every unit
run "$B" "$T/o_none" --include-heavy --timeout 2
chk "no table: a healthy 4 s unit is TIMEOUT at --timeout 2" "$(field "$T/o_none" tests/a/test_slow.sh verdict)" "TIMEOUT"
chk "no table: recorded timer is the default" "$(field "$T/o_none" tests/a/test_slow.sh timeout)" "2"

# 2 a row raises its unit's timer; a unit without a row keeps the default
tab "$B" 'tests/a/test_slow.sh|30|measured 4 s in this fixture (x1.5 rounded up for load)'; commit "$B" table
vfy "$B" "$T/v_ok.log"; chk "valid table: --verify-manifest rc 0" "$RC" "0"
tab "$B" 'tests/a/test_slow.sh|14400|the cap itself is accepted' 'tests/a/test_fast.sh|30|a second, smaller row'; commit "$B" capedge
vfy "$B" "$T/v_cap.log"; chk "a row of exactly 14400 is accepted (rc 0)" "$RC" "0"
has "the NOTE names the maximum of two differing rows (14400, not 30) and the count 2" 'NOTE: 2 declared per-unit timer\(s\).*maximum 14400 s' "$T/v_cap.log"
tab "$B" 'tests/a/test_slow.sh|30|measured 4 s in this fixture (x1.5 rounded up for load)'; commit "$B" table
run "$B" "$T/o_row" --include-heavy --timeout 2
chk "row: the healthy 4 s unit PASSES under its 30 s row" "$(field "$T/o_row" tests/a/test_slow.sh verdict)" "PASS"
chk "row: recorded timer is the row value" "$(field "$T/o_row" tests/a/test_slow.sh timeout)" "30"
chk "no row: the hanging unit is still TIMEOUT at the default" "$(field "$T/o_row" tests/a/test_hang.sh verdict)" "TIMEOUT"
chk "no row: its recorded timer is the default, not another unit's row" "$(field "$T/o_row" tests/a/test_hang.sh timeout)" "2"
chk "no row: an unrelated fast unit keeps the default timer" "$(field "$T/o_row" tests/a/test_fast.sh timeout)" "2"
chk "same basename in another directory does not get the row" "$(field "$T/o_row" tests/c/test_slow.sh timeout)" "2"
chk "a run_all.sh unit keeps its 2x default (4 s at --timeout 2)" "$(field "$T/o_row" tests/b/run_all.sh timeout)" "4"
has "the console states the count and maximum of declared timers" 'NOTE: 1 declared per-unit timer\(s\).*maximum 30 s' "$T/o_row.log"
has "--verify-manifest states them too" 'NOTE: 1 declared per-unit timer' "$T/v_ok.log"

# 3 the table only raises: a row below the default does not shorten the timer
tab "$B" 'tests/a/test_slow.sh|1|a deliberately low row'; commit "$B" lowrow
run "$B" "$T/o_low" --include-heavy --timeout 20
chk "row below the default: the unit keeps --timeout (PASS at 20 s)" "$(field "$T/o_low" tests/a/test_slow.sh verdict)" "PASS"
chk "row below the default: recorded timer is the default" "$(field "$T/o_low" tests/a/test_slow.sh timeout)" "20"
tab "$B" 'tests/b/run_all.sh|3|a row below the 2x default'; commit "$B" lowrow2
run "$B" "$T/o_low2" --include-heavy --timeout 2
chk "run_all.sh row 3 below its 2x default 4: the timer stays 4" "$(field "$T/o_low2" tests/b/run_all.sh timeout)" "4"

# 4 refusals (exit 3, nothing run): every malformed row is named
bad(){ # $1 name, $2 expected message regex, rest: table lines
  local n=$1 m=$2; shift 2; tab "$B" "$@"; commit "$B" "$n"
  vfy "$B" "$T/v_$n.log"; chk "$n: --verify-manifest refuses (rc 3)" "$RC" "3"; has "$n: the problem is named" "$m" "$T/v_$n.log"
  run "$B" "$T/o_$n" --include-heavy --timeout 2; chk "$n: a run refuses too (rc 3)" "$RC" "3"
}
bad unknownpath 'tests/a/test_gone.sh is not a manifest row of class entry' 'tests/a/test_gone.sh|30|a row for a file that is not in the manifest'
bad dup 'duplicate path tests/a/test_slow.sh' 'tests/a/test_slow.sh|30|first' 'tests/a/test_slow.sh|40|second'
bad zero 'bad seconds' 'tests/a/test_slow.sh|0|zero seconds'
bad text 'bad seconds' 'tests/a/test_slow.sh|soon|not a number'
bad huge 'bad seconds' 'tests/a/test_slow.sh|14401|above the cap'
bad noevidence 'want 3 TAB columns' 'tests/a/test_slow.sh|30|'
bad twocols 'want 3 TAB columns' 'tests/a/test_slow.sh|30'
bad nel 'unit-timeouts' "tests/a/test_slow.sh|30|evidence with a NEL byte"$'\xc2\x85'"here"
# a table path that exists but is not a regular file (dangling symlink, directory) is a defect, not "absent"
rm -f "$B/config/full_suite_unit_timeouts.tsv"; ln -s /nonexistent/table.tsv "$B/config/full_suite_unit_timeouts.tsv"; commit "$B" dangling
vfy "$B" "$T/v_dangling.log"; chk "dangling symlink: --verify-manifest refuses (rc 3)" "$RC" "3"; has "dangling symlink: named" 'not a readable regular file' "$T/v_dangling.log"
rm -f "$B/config/full_suite_unit_timeouts.tsv"; mkdir "$B/config/full_suite_unit_timeouts.tsv"; : > "$B/config/full_suite_unit_timeouts.tsv/x"; commit "$B" dirtable
vfy "$B" "$T/v_dir.log"; chk "directory at the table path: --verify-manifest refuses (rc 3)" "$RC" "3"
safe_rm_rf "${B:?}/config/full_suite_unit_timeouts.tsv"
# an unreadable table (no permission) is a table defect (rc 3), not an uncaught PermissionError
tab "$B" 'tests/a/test_slow.sh|30|valid row, then made unreadable'; commit "$B" unreadable
chmod 000 "$B/config/full_suite_unit_timeouts.tsv"
vfy "$B" "$T/v_perm.log"; chk "unreadable table: --verify-manifest refuses cleanly (rc 3)" "$RC" "3"; has "unreadable table: named, no traceback" 'unit-timeouts' "$T/v_perm.log"
chmod 600 "$B/config/full_suite_unit_timeouts.tsv"

# 5 a table that is absent entirely is the default (no override); removing it restores the default timer
rm -f "$B/config/full_suite_unit_timeouts.tsv"; commit "$B" notable
run "$B" "$T/o_gone" --include-heavy --timeout 2
chk "table removed: the unit is TIMEOUT at the default again" "$(field "$T/o_gone" tests/a/test_slow.sh verdict)" "TIMEOUT"

# 5c (B8) a default-tier member of a runall-members entry runs ALONE in a default run, so its row applies; a member that is
# only run through a plain (runall-whole) entry stays refused
M="$T/m"; mkroot "$M"; mkdir -p "$M/tests/m" "$M/tests/w"
sut "$M" tests/m/test_def.sh 'sleep 4' 'echo "passed=1 failed=0"'
sut "$M" tests/m/test_mutation_h.sh 'echo "passed=1 failed=0"'
sut "$M" tests/m/run_all.sh 'bash "$(dirname "$0")/test_def.sh"' 'bash "$(dirname "$0")/test_mutation_h.sh"'
sut "$M" tests/w/test_wm.sh 'echo "passed=1 failed=0"'
sut "$M" tests/w/run_all.sh 'bash "$(dirname "$0")/test_wm.sh"'
gen "$M"; commit "$M" manifest
has "fixture: tests/m/run_all.sh is generated runall-members" 'tests/m/run_all.sh.*runall-members' "$M/config/full_suite_manifest.tsv"
has "fixture: tests/m/test_def.sh is a default member" 'tests/m/test_def.sh.*member.*default' "$M/config/full_suite_manifest.tsv"
run "$M" "$T/om_none" --timeout 2
chk "no row: the 4 s default member run alone is TIMEOUT at 2 s" "$(field "$T/om_none" tests/m/test_def.sh verdict)" "TIMEOUT"
tab "$M" 'tests/m/test_def.sh|30|measured 4 s in this fixture'; commit "$M" mrow
vfy "$M" "$T/vm_ok.log"; chk "a row for a default runall-members member passes --verify-manifest" "$RC" "0"
run "$M" "$T/om_row" --timeout 2
chk "row: the member run alone PASSES under its 30 s row" "$(field "$T/om_row" tests/m/test_def.sh verdict)" "PASS"
chk "row: recorded timer of the member is the row value" "$(field "$T/om_row" tests/m/test_def.sh timeout)" "30"
tab "$M" 'tests/w/test_wm.sh|30|member of a plain entry'; commit "$M" wrow
vfy "$M" "$T/vm_bad.log"; chk "a member run only through a plain run_all is still refused (rc 3)" "$RC" "3"
has "that refusal names the path" 'tests/w/test_wm.sh is not a manifest row of class entry' "$T/vm_bad.log"

# 5b the timer function itself: the Go unit and run_all.sh units get 2x the default; a row only raises
ENG="$(dirname "$R")/full_suite/run_full_suite.py"
gv=$(python3 -I - "$ENG" <<'PY'
import importlib.util, sys
sp = importlib.util.spec_from_file_location("rfs", sys.argv[1]); m = importlib.util.module_from_spec(sp); sp.loader.exec_module(m)
u = lambda r, p: {"runner": r, "path": p}
print(m.unit_timeout(u("go-test", "x/y"), 2, {}), m.unit_timeout(u("go-test", "x/y"), 2, {"x/y": 3}), m.unit_timeout(u("go-test", "x/y"), 2, {"x/y": 9}),
      m.unit_timeout(u("bash", "a/run_all.sh"), 2, {}), m.unit_timeout(u("bash", "a/t.sh"), 2, {"a/t.sh": 9}), m.unit_timeout(u("bash", "a/t.sh"), 2, {}))
PY
)
chk "unit_timeout: Go 2x default, row 3 below it keeps 4, row 9 raises, run_all 2x, plain row raises, plain default" "$gv" "4 4 9 4 9 2"

# 6 the shipped table is valid against the shipped manifest
mkdir -p "$T/h" && env -i HOME="$T/h" PATH="$PATH" bash "$R" --root "$HERE" --verify-manifest >"$T/v_real.log" 2>&1; RC=$?
chk "the shipped config/full_suite_unit_timeouts.tsv passes --verify-manifest on this repository" "$RC" "0"
echo "passed=$pass failed=$fail"
[ "$fail" -eq 0 ]
