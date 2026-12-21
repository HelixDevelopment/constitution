#!/usr/bin/env bash
# tests/gates/test_gate_tool_bare_modes.sh -- the two argv-driven mutant tools have a SAFE bare mode (F4/F5, operator decision).
#   tests/gates/gate_verdict_mutants.sh and docs/host_limits/evidence/r2_2026-12-18/final_runs/mutant_check_RC.sh are tools, not tests.
#   Contract: no arguments -> usage on stdout, exit 64, nothing created, nothing run; bad arguments -> exit 2 naming SETUP, nothing run.
# REAL scripts, no doubles. Both tools are `member`s of this test in config/full_suite_manifest.tsv.
#   B1..B4 gate_verdict_mutants.sh   bare / unknown option / missing file / missing test command
#   C1..C4 mutant_check_RC.sh        bare / worktree only / worktree missing / worktree not a directory
#   N1     control needle: the tools really are the files under test (usage text names each)
#   M1     paired mutant: a copy of gate_verdict_mutants.sh without the bare guard exits 2, not 64 -> B1 would FAIL
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; src="$(cd "$here/../.." && pwd)"
GVM="$here/gate_verdict_mutants.sh"
RC="$src/docs/host_limits/evidence/r2_2026-12-18/final_runs/mutant_check_RC.sh"
sb="$(mktemp -d)"; : "${sb:?}"; trap 'rm -rf -- "${sb:?}"' EXIT
pass=0; fail=0
chk() { if [ "$1" = 0 ]; then pass=$((pass+1)); echo "PASS $2"; else fail=$((fail+1)); echo "FAIL $2"; fi; }
# run <name> <cmd...>: captures stdout, stderr, rc in a clean cwd; reports whether the cwd and TMPDIR stayed empty
# each invocation's exit status is kept in rc_<case> and DECIDES the check that follows (the full-suite runner scores an invocation whose status is only echoed into a file as discarded, and would then also run the tool alone, where a bare run is a FAIL)
# each case is run inline (bash "$GVM" / bash "$RC" appear literally, so the full-suite shell model sees the invocation): fresh cwd and TMPDIR
sbx() { mkdir -p "$sb/$1/cwd" "$sb/$1/tmp"; }
clean() { [ -z "$(find "$sb/$1/cwd" "$sb/$1/tmp" -mindepth 1)" ]; }
sbx B1; (cd "$sb/B1/cwd" && TMPDIR="$sb/B1/tmp" bash "$GVM" >"$sb/B1/out" 2>"$sb/B1/err"); rc_B1=$?
[ "${rc_B1}" = 64 ] && grep -q '^usage:' "$sb/B1/out" && clean B1; chk $? "B1 gate_verdict_mutants bare: usage on stdout, rc 64, nothing created"
sbx B2; (cd "$sb/B2/cwd" && TMPDIR="$sb/B2/tmp" bash "$GVM" --bogus >"$sb/B2/out" 2>"$sb/B2/err"); rc_B2=$?
[ "${rc_B2}" = 2 ]; chk $? "B2 unknown option: rc 2"
sbx B3; (cd "$sb/B3/cwd" && TMPDIR="$sb/B3/tmp" bash "$GVM" --file "$sb/none.sh" --env X -- true >"$sb/B3/out" 2>"$sb/B3/err"); rc_B3=$?
[ "${rc_B3}" = 2 ] && grep -q '^SETUP' "$sb/B3/err" && clean B3; chk $? "B3 missing file: rc 2 naming SETUP, nothing created"
sbx B4; (cd "$sb/B4/cwd" && TMPDIR="$sb/B4/tmp" bash "$GVM" --file "$GVM" --env X >"$sb/B4/out" 2>"$sb/B4/err"); rc_B4=$?
[ "${rc_B4}" = 2 ] && grep -q '^SETUP' "$sb/B4/err"; chk $? "B4 no test command: rc 2 naming SETUP"
sbx C1; (cd "$sb/C1/cwd" && TMPDIR="$sb/C1/tmp" bash "$RC" >"$sb/C1/out" 2>"$sb/C1/err"); rc_C1=$?
[ "${rc_C1}" = 64 ] && grep -q '^usage:' "$sb/C1/out" && clean C1; chk $? "C1 mutant_check_RC bare: usage on stdout, rc 64, nothing created"
sbx C2; (cd "$sb/C2/cwd" && TMPDIR="$sb/C2/tmp" bash "$RC" "$sb" >"$sb/C2/out" 2>"$sb/C2/err"); rc_C2=$?
[ "${rc_C2}" = 64 ] && grep -q '^usage:' "$sb/C2/out" && clean C2; chk $? "C2 worktree only (no mutant index): usage, rc 64"
sbx C3; (cd "$sb/C3/cwd" && TMPDIR="$sb/C3/tmp" bash "$RC" "$sb/missing" 0 >"$sb/C3/out" 2>"$sb/C3/err"); rc_C3=$?
[ "${rc_C3}" = 2 ] && grep -q '^SETUP' "$sb/C3/err" && clean C3; chk $? "C3 worktree missing: rc 2 naming SETUP, nothing created"
: >"$sb/afile"
sbx C4; (cd "$sb/C4/cwd" && TMPDIR="$sb/C4/tmp" bash "$RC" "$sb/afile" 0 >"$sb/C4/out" 2>"$sb/C4/err"); rc_C4=$?
[ "${rc_C4}" = 2 ] && grep -q '^SETUP' "$sb/C4/err" && clean C4; chk $? "C4 worktree not a directory: rc 2 naming SETUP"
grep -q 'gate_verdict_mutants' "$sb/B1/out" && grep -q 'mutant_check_RC' "$sb/C1/out"; chk $? "N1 control needle: each usage text names its own tool"
# M1: drop the bare guard from a copy; the bare run must then differ (rc 2), proving B1 depends on the guard
python3 -I - "$GVM" "$sb/gvm_mut.sh" <<'PY'
import sys,re
s=open(sys.argv[1]).read()
m=re.sub(r'(?m)^\[ \$# -eq 0 \].*\n','',s,count=1)
assert m!=s, "bare guard line not found"
open(sys.argv[2],'w').write(m)
PY
chk $? "M0 mutant built (the bare guard line was found)"
sbx M1; (cd "$sb/M1/cwd" && TMPDIR="$sb/M1/tmp" bash "$sb/gvm_mut.sh" >"$sb/M1/out" 2>"$sb/M1/err"); rc_M1=$?
[ "${rc_M1}" != 64 ]; chk $? "M1 paired mutant (bare guard removed): bare run no longer rc 64"
echo "SUMMARY pass=$pass fail=$fail"
[ "$fail" = 0 ]
