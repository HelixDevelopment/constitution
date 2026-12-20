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
GVM="$src/tests/gates/gate_verdict_mutants.sh"
RC="$src/docs/host_limits/evidence/r2_2026-12-18/final_runs/mutant_check_RC.sh"
sb="$(mktemp -d)"; : "${sb:?}"; trap 'rm -rf -- "${sb:?}"' EXIT
pass=0; fail=0
chk() { if [ "$1" = 0 ]; then pass=$((pass+1)); echo "PASS $2"; else fail=$((fail+1)); echo "FAIL $2"; fi; }
# run <name> <cmd...>: captures stdout, stderr, rc in a clean cwd; reports whether the cwd and TMPDIR stayed empty
run() { local n="$1"; shift; mkdir -p "$sb/$n/cwd" "$sb/$n/tmp"; (cd "$sb/$n/cwd" && TMPDIR="$sb/$n/tmp" "$@" >"$sb/$n/out" 2>"$sb/$n/err"); echo $? >"$sb/$n/rc"; }
rc() { cat "$sb/$1/rc"; }
clean() { [ -z "$(find "$sb/$1/cwd" "$sb/$1/tmp" -mindepth 1)" ]; }
run B1 bash "$GVM"
[ "$(rc B1)" = 64 ] && grep -q '^usage:' "$sb/B1/out" && clean B1; chk $? "B1 gate_verdict_mutants bare: usage on stdout, rc 64, nothing created"
run B2 bash "$GVM" --bogus
[ "$(rc B2)" = 2 ]; chk $? "B2 unknown option: rc 2"
run B3 bash "$GVM" --file "$sb/none.sh" --env X -- true
[ "$(rc B3)" = 2 ] && grep -q '^SETUP' "$sb/B3/err" && clean B3; chk $? "B3 missing file: rc 2 naming SETUP, nothing created"
run B4 bash "$GVM" --file "$GVM" --env X
[ "$(rc B4)" = 2 ] && grep -q '^SETUP' "$sb/B4/err"; chk $? "B4 no test command: rc 2 naming SETUP"
run C1 bash "$RC"
[ "$(rc C1)" = 64 ] && grep -q '^usage:' "$sb/C1/out" && clean C1; chk $? "C1 mutant_check_RC bare: usage on stdout, rc 64, nothing created"
run C2 bash "$RC" "$sb"
[ "$(rc C2)" = 64 ] && grep -q '^usage:' "$sb/C2/out" && clean C2; chk $? "C2 worktree only (no mutant index): usage, rc 64"
run C3 bash "$RC" "$sb/missing" 0
[ "$(rc C3)" = 2 ] && grep -q '^SETUP' "$sb/C3/err" && clean C3; chk $? "C3 worktree missing: rc 2 naming SETUP, nothing created"
: >"$sb/afile"
run C4 bash "$RC" "$sb/afile" 0
[ "$(rc C4)" = 2 ] && grep -q '^SETUP' "$sb/C4/err" && clean C4; chk $? "C4 worktree not a directory: rc 2 naming SETUP"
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
run M1 bash "$sb/gvm_mut.sh"
[ "$(rc M1)" != 64 ]; chk $? "M1 paired mutant (bare guard removed): bare run no longer rc 64"
echo "SUMMARY pass=$pass fail=$fail"
[ "$fail" = 0 ]
