#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
# cm_context_delivery_mutation_test.sh — §1.1 paired mutation test for cm_context_delivery.sh.
# Purpose : prove the gate PASSes the real tree and FAILs / goes BLIND on a hook that lets a card satisfy a high-risk
#           check, a blocking table with a missing row, a non-deterministic suite, a missing suite, a crashing or missing
#           hook, a hook that never blocks and a hook that blocks everything; and that each verdict mapping in the
#           wrapper can fail (wrapper mutants).
# Usage   : bash scripts/gates/cm_context_delivery_mutation_test.sh      (one gate run takes about 7 s with one suite run)
# Output  : one ok/FAIL line per case, one KILLED/SURVIVED line per mutant; exit 0 only when all pass.
# Side-effects: writes only inside a mktemp -d directory it removes at the end.
set -uo pipefail
G="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REAL="$(cd "$G/../.." && pwd)"
GATE="$G/cm_context_delivery.sh"
T="$(mktemp -d)"; : "${T:?}"; trap 'rm -rf -- "${T:?}"' EXIT
export HOME="$T/home"; mkdir -p "$HOME"
export HELIX_TEST_MODE=1  # opens the (gate, override) seams of scripts/lib/gate_env_override.sh CM_GATE_TM_SEAMS; the ENGINE/RUNS overrides are ignored without it
export CM_CONTEXT_DELIVERY_RUNS=1
pass=0; fail=0
want() { # name want-rc gate root [env...]
  local n="$1" w="$2" g="$3" r="$4"; shift 4
  env "$@" bash "$g" "$r" >"$T/o" 2>&1; local rc=$?
  if [ "$rc" = "$w" ]; then pass=$((pass+1)); printf 'ok   %-50s rc=%s | %s\n' "$n" "$rc" "$(tail -1 "$T/o")"; else fail=$((fail+1)); printf 'FAIL %-50s rc=%s want=%s\n' "$n" "$rc" "$w"; tail -4 "$T/o"; fi; }
mkroot() { local d="${T:?}/${1:?}"; mkdir -p "$d/config" "$d/scripts" "$d/tests/context"
  cp -r "$REAL/config/context" "$d/config/context"; cp -r "$REAL/scripts/context" "$d/scripts/context"
  cp -r "$REAL/scripts/skill_activation" "$d/scripts/skill_activation"; cp "$REAL/.mcp.json" "$d/.mcp.json"
  cp "$REAL/tests/context/hook_cases.py" "$d/tests/context/"
  ln -s "$REAL/progressive" "$d/progressive"; ln -s "$REAL/Constitution.md" "$d/Constitution.md"; }
edit() { python3 -I - "$1" "$2" "$3" <<'PY'
import sys
p,o,n=sys.argv[1:4]; s=open(p).read()
if s.count(o)!=1: sys.exit(3)
open(p,"w").write(s.replace(o,n))
PY
}
mkroot good; mkroot cardok; mkroot norow; mkroot flaky; mkroot nosuite; mkroot badtype; mkroot crashsuite
edit "$T/cardok/scripts/context/context_hook.py" '                elif lv != "full":' '                elif lv == "listed":' || exit 3
python3 -I - "$T/norow/config/context/blocking_table.json" <<'PY'
import json,sys;p=sys.argv[1];d=json.load(open(p));del d["classes"]["push"];json.dump(d,open(p,"w"))
PY
edit "$T/flaky/tests/context/hook_cases.py" 'import argparse' 'import os; print("pid", os.getpid()); import argparse' 2>/dev/null || python3 -I - "$T/flaky/tests/context/hook_cases.py" <<'PY'
import sys
p=sys.argv[1]; s=open(p).read().split("\n")
i=next(k for k,l in enumerate(s) if l.startswith("import "))
s.insert(i,"import os as _o; print('pid', _o.getpid())"); open(p,"w").write("\n".join(s))
PY
rm -f -- "${T:?}/nosuite/tests/context/hook_cases.py"
# only --check-data can see this one: the suite does not read agent-type anchors
python3 -I - "$T/badtype/config/context/agent_types.json" <<'PY'
import json,sys;p=sys.argv[1];d=json.load(open(p));d["default"]["anchors"].append("11.4.7777");json.dump(d,open(p,"w"))
PY
printf 'raise SystemExit(3)\n' > "$T/crashsuite/tests/context/hook_cases.py"
want "real tree -> PASS" 0 "$GATE" "$REAL" X=1
want "hook where a card satisfies a high-risk check -> FAIL" 1 "$GATE" "$T/cardok" X=1
want "class without a blocking row -> FAIL" 1 "$GATE" "$T/norow" X=1
want "suite missing -> BLIND" 2 "$GATE" "$T/nosuite" X=1
want "agent type naming an unknown anchor -> FAIL" 1 "$GATE" "$T/badtype" X=1
want "suite that crashes before its summary -> BLIND" 2 "$GATE" "$T/crashsuite" X=1
want "non-deterministic suite output (2 runs) -> FAIL" 1 "$GATE" "$T/flaky" CM_CONTEXT_DELIVERY_RUNS=2
want "same non-deterministic suite with 1 run -> PASS (the RUNS seam is honoured; no comparison possible)" 0 "$GATE" "$T/flaky" CM_CONTEXT_DELIVERY_RUNS=1
want "hook missing -> BLIND" 2 "$GATE" "$T/good" CM_CONTEXT_DELIVERY_ENGINE="$T/absent.py"
printf 'raise SystemExit(7)\n' > "$T/crash.py"
want "hook crash (exit 7) -> BLIND" 2 "$GATE" "$T/good" CM_CONTEXT_DELIVERY_ENGINE="$T/crash.py"
printf 'import sys\nsys.exit(0)\n' > "$T/allow.py"
want "hook that never blocks (blind instrument) -> not PASS" 2 "$GATE" "$T/good" CM_CONTEXT_DELIVERY_ENGINE="$T/allow.py"
printf 'import sys\nsys.stderr.write("no")\nsys.stdout.write("x")\nsys.exit(2 if "--check-data" not in sys.argv else 0)\n' > "$T/all.py"
want "hook that blocks everything -> FAIL" 1 "$GATE" "$T/good" CM_CONTEXT_DELIVERY_ENGINE="$T/all.py"
mutant() { # name old new [expect killed|survived] [lib: edit the library copy instead of the gate]
  [ -z "${MUTANT_ONLY:-}" ] || [[ "$1" == *"$MUTANT_ONLY"* ]] || return 0  # MUTANT_ONLY=<substring> runs only matching mutants (debug aid)
  local n="${1:?}" exp="${4:-killed}" tgt="scripts/gates/cm_context_delivery.sh";
  [ "${5:-}" = lib ] && tgt="scripts/lib/gate_env_override.sh"; mkdir -p "$T/m/$n/scripts/gates" "$T/m/$n/scripts/lib"; cp "$G/../lib/gate_env_override.sh" "$T/m/$n/scripts/lib/"; cp "$GATE" "$T/m/$n/scripts/gates/cm_context_delivery.sh"
  python3 -I - "$T/m/$n/$tgt" "$2" "$3" <<'PY' || { echo "BROKEN   $n"; fail=$((fail+1)); return; }
import sys
p,o,n=sys.argv[1:4]; s=open(p).read()
if s.count(o)!=1: sys.exit(3)
open(p,"w").write(s.replace(o,n))
PY
  local g="$T/m/$n/scripts/gates/cm_context_delivery.sh" bad=0 rc
  bash "$g" "$T/cardok" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  bash "$g" "$T/norow" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  bash "$g" "$T/nosuite" >/dev/null 2>&1; rc=$?; [ "$rc" = 2 ] || bad=1
  bash "$g" "$T/badtype" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  bash "$g" "$T/crashsuite" >/dev/null 2>&1; rc=$?; [ "$rc" = 2 ] || bad=1
  CM_CONTEXT_DELIVERY_ENGINE="$T/crash.py" bash "$g" "$T/good" >/dev/null 2>&1; rc=$?; [ "$rc" = 2 ] || bad=1
  CM_CONTEXT_DELIVERY_ENGINE="$T/allow.py" bash "$g" "$T/good" >/dev/null 2>&1; rc=$?; [ "$rc" = 2 ] || bad=1
  CM_CONTEXT_DELIVERY_ENGINE="$T/all.py" bash "$g" "$T/good" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  CM_CONTEXT_DELIVERY_RUNS=2 bash "$g" "$T/flaky" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  CM_CONTEXT_DELIVERY_RUNS=1 bash "$g" "$T/flaky" >/dev/null 2>&1; rc=$?; [ "$rc" = 0 ] || bad=1
  local res=SURVIVED; [ "$bad" = 1 ] && res=KILLED
  if [ "$exp" = "${res,,}" ]; then echo "$res $n (expected $exp)"; else echo "$res $n (expected $exp)"; fail=$((fail+1)); fi; }
# (check-data-fail-ignored was tried and survives: hook_cases.py runs --check-data on the same root, so a table disagreement also fails the suite; the gate's own check-data is redundant with it, not load-bearing, and stays as the named report of the cause)
# permanent controls (F1): the unmutated copy in the mutant layout must behave like the shipped gate (an identity edit SURVIVES).
# Before the layout fix every mutant was KILLED because CM_GATE_SELF could not resolve outside */scripts/gates/ and every seam was denied.
mutant control-unmutated 'set -uo pipefail' 'set -uo pipefail' survived
mutant suite-failure-ignored '*" 0 failed") ;; *) bad=1;' '*" 0 failed") ;; *) bad=0;'
mutant unfinished-suite-not-blind 'case "$last" in *" passed, "*" failed") ;; *) blind' 'case "$last" in *" passed, "*" failed") ;; *) true'
mutant determinism-not-compared 'if [ -n "$prev" ] && ! cmp -s' 'if false && ! cmp -s'
mutant runs-forced-to-one 'cm_gate_env_set RUNS CM_CONTEXT_DELIVERY_RUNS 3 value' 'RUNS=1'
mutant positive-needle-dropped '[ "$pos" = 2 ] ||' 'true ||'
mutant negative-needle-dropped 'if [ "$neg" != 0 ] || [ -s "$T/n.out" ]; then' 'if false; then'
# F4: the library rows this gate's two seams depend on. Dropping one makes the seam denied, so the case that needs it fails.
mutant seam-row-ENGINE-dropped $'cm_context_delivery.sh\tCM_CONTEXT_DELIVERY_ENGINE\n' '' killed lib
mutant seam-row-RUNS-dropped $'cm_context_delivery.sh\tCM_CONTEXT_DELIVERY_RUNS\n' '' killed lib
printf '\n%s passed/killed, %s failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
