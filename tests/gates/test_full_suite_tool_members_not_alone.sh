#!/usr/bin/env bash
# tests/gates/test_full_suite_tool_members_not_alone.sh -- the argv-driven tool members must never be planned as their own unit.
#   Why: the full-suite runner (P5, scripts/full_suite/run_full_suite.py discarded_members()) plans a member ALONE when its covering
#   script throws the member's exit status away; under --include-heavy that is a bare run of an argv-driven tool, which is a FAIL
#   (rc 64 / 64 / 1). Review m1m2 round 2, R2-1. The covering scripts therefore must CONSUME each invocation's status.
#   Contract: for the members covered by tests/gates/test_gate_tool_bare_modes.sh and scripts/lib/test_host_capacity_mutation.sh,
#   discarded_members() is empty in default and in --include-heavy mode, using the REAL runner code and the REAL manifest.
#   R1 real tree, default mode     R2 real tree, heavy mode     N1 control needle: the three members ARE manifest members of those covers
#   M1 paired mutant: bare-modes cover echoes the status into a file -> its members are discarded again (R1 would FAIL)
#   M2 paired mutant: host-capacity cover uses `if ! apply || cmp` -> xmuts discarded again (R1 would FAIL)
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; src="$(cd "$here/../.." && pwd)"
sb="$(mktemp -d)"; : "${sb:?}"; trap 'rm -rf -- "${sb:?}"' EXIT
pass=0; fail=0
chk() { if [ "$1" = 0 ]; then pass=$((pass+1)); echo "PASS $2"; else fail=$((fail+1)); echo "FAIL $2"; fi; }
COVERS="tests/gates/test_gate_tool_bare_modes.sh scripts/lib/test_host_capacity_mutation.sh"
cat >"$sb/probe.py" <<'PY'
import sys, importlib.util
root, mani, covers, modes = sys.argv[1], sys.argv[2], sys.argv[3].split(), sys.argv[4].split(",")
spec = importlib.util.spec_from_file_location("rfs", root + "/scripts/full_suite/run_full_suite.py")
m = importlib.util.module_from_spec(spec); sys.modules["rfs"] = m; spec.loader.exec_module(m)
rows = m.read_manifest(mani)
rows = rows[0] if isinstance(rows, tuple) else rows
mine = [r for r in rows if r[2] == "member" and r[5] in covers]
print("MEMBERS", " ".join(sorted(r[0] for r in mine)))
for mode in modes:
    d = m.discarded_members(root, rows, mode == "heavy")
    print("DISCARDED", mode, " ".join(sorted(r[0] for r in mine if r[0] in d)) or "-")
PY
run() { env -i PATH=/usr/bin:/bin HOME="$sb" python3 -I "$sb/probe.py" "$1" "$2" "$COVERS" default,heavy; }
out="$(run "$src" "$src/config/full_suite_manifest.tsv")"; prc=$?
echo "$out" | sed 's/^/  | /'
[ "$prc" = 0 ] && [ "$(echo "$out" | grep -c '^DISCARDED default -$')" = 1 ]; chk $? "R1 real tree, default mode: no tool member is planned alone"
[ "$(echo "$out" | grep -c '^DISCARDED heavy -$')" = 1 ]; chk $? "R2 real tree, --include-heavy mode: no tool member is planned alone"
n="$(echo "$out" | sed -n 's/^MEMBERS //p' | wc -w)"
echo "$out" | grep '^MEMBERS' | grep -q 'gate_verdict_mutants.sh' && echo "$out" | grep '^MEMBERS' | grep -q 'mutant_check_RC.sh' && echo "$out" | grep '^MEMBERS' | grep -q 'test_host_capacity_xmuts.py'; chk $? "N1 control needle: the three tool members are manifest members of the two covers (found $n)"
# mutant roots: a copy of the runner, the manifest, the two covers and their members, with ONE edit to a cover
mkroot() { local r="$sb/$1"; mkdir -p "$r"; (cd "$src" && cp --parents -r scripts/full_suite config/full_suite_manifest.tsv $COVERS \
  tests/gates/gate_verdict_mutants.sh docs/host_limits/evidence/r2_2026-12-18/final_runs/mutant_check_RC.sh \
  scripts/lib/test_host_capacity_xmuts.py scripts/lib/host_capacity.sh scripts/lib/test_host_capacity.sh "$r"); }
mkroot M1; python3 -I - "$sb/M1/tests/gates/test_gate_tool_bare_modes.sh" <<'PY'
import sys; p = sys.argv[1]; s = open(p).read()
t = s.replace('rc_B1=$?', 'echo $? >"$sb/B1/rc"', 1).replace('rc_C1=$?', 'echo $? >"$sb/C1/rc"', 1)
assert t != s; open(p, "w").write(t)
PY
chk $? "M0a mutant M1 built (status echoed into a file)"
out1="$(run "$sb/M1" "$sb/M1/config/full_suite_manifest.tsv")"
echo "$out1" | grep -q '^DISCARDED default .*gate_verdict_mutants.sh' && echo "$out1" | grep -q '^DISCARDED default .*mutant_check_RC.sh'; chk $? "M1 paired mutant (status echoed): both bare-mode tool members are discarded again, so R1 would FAIL"
mkroot M2; python3 -I - "$sb/M2/scripts/lib/test_host_capacity_mutation.sh" <<'PY'
import sys; p = sys.argv[1]; s = open(p).read()
o = '  python3 "$xm" apply "$xi" "$sb/lib.sh" || { echo "BROKEN  $name"; broken=$((broken+1)); continue; }'
i = s.index(o); j = s.index('\n', s.index('\n', i) + 1)
t = s[:i] + '  if ! python3 "$xm" apply "$xi" "$sb/lib.sh" || cmp -s "$lib" "$sb/lib.sh"; then echo "BROKEN  $name"; broken=$((broken+1)); continue; fi' + s[j:]
assert t != s; open(p, "w").write(t)
PY
chk $? "M0b mutant M2 built (if ! apply || cmp)"
out2="$(run "$sb/M2" "$sb/M2/config/full_suite_manifest.tsv")"
echo "$out2" | grep -q '^DISCARDED default .*test_host_capacity_xmuts.py'; chk $? "M2 paired mutant (if ! apply || cmp): xmuts is discarded again, so R1 would FAIL"
echo "SUMMARY pass=$pass fail=$fail"
[ "$fail" = 0 ]
