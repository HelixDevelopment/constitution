#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
# cm_context_router_mutation_test.sh — §1.1 paired mutation test for cm_context_router.sh.
# Purpose : prove the gate PASSes the real tree and FAILs / goes BLIND on a broken table, a fixture the router cannot
#           meet, a missing fixture directory, a crashing or missing router, and that each verdict mapping in the
#           wrapper can fail (wrapper mutants).
# Usage   : bash scripts/gates/cm_context_router_mutation_test.sh      (one gate run takes about 10 s)
# Output  : one ok/FAIL line per case, one KILLED/SURVIVED line per mutant; exit 0 only when all pass.
# Side-effects: writes only inside a mktemp -d directory it removes at the end.
set -uo pipefail
G="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REAL="$(cd "$G/../.." && pwd)"
GATE="$G/cm_context_router.sh"
T="$(mktemp -d)"; : "${T:?}"; trap 'rm -rf -- "${T:?}"' EXIT
export HELIX_TEST_MODE=1  # opens the (gate, override) seams of scripts/lib/gate_env_override.sh CM_GATE_TM_SEAMS; the ENGINE/RUNS overrides are ignored without it
export CM_CONTEXT_ROUTER_RUNS=1
pass=0; fail=0
want() { # name want-rc gate root [env...]
  local n="$1" w="$2" g="$3" r="$4"; shift 4
  env "$@" bash "$g" "$r" >"$T/o" 2>&1; local rc=$?
  if [ "$rc" = "$w" ]; then pass=$((pass+1)); printf 'ok   %-50s rc=%s | %s\n' "$n" "$rc" "$(tail -1 "$T/o")"; else fail=$((fail+1)); printf 'FAIL %-50s rc=%s want=%s\n' "$n" "$rc" "$w"; tail -4 "$T/o"; fi; }
mkroot() { local d="${T:?}/${1:?}"; mkdir -p "$d/config" "$d/scripts/context" "$d/tests/context"
  cp -r "$REAL/config/context" "$d/config/context"; ln -s "$REAL/progressive" "$d/progressive"
  cp "$REAL/scripts/context/router.py" "$REAL/scripts/context/shell_allow.py" "$d/scripts/context/"; cp "$REAL/tests/context/router_golden.py" "$d/tests/context/"
  cp -r "$REAL/tests/context/golden" "$REAL/tests/context/golden_independent" "$d/tests/context/"; }
mkroot good; mkroot badtable; mkroot badlabel; mkroot badind; mkroot nofix; mkroot fewfix
python3 -I - "$T/badtable/config/context/governance_rules.json" <<'PY'
import json,sys;p=sys.argv[1];d=json.load(open(p));d["pins"][0]["should"].append("11.4.7777");json.dump(d,open(p,"w"))
PY
python3 -I - "$T/badlabel/tests/context/golden/01_bug_fix.json" <<'PY'
import json,sys;p=sys.argv[1];d=json.load(open(p));d["required"].append("11.4.8");json.dump(d,open(p,"w"))
PY
python3 -I - "$T"/badind/tests/context/golden_independent/01_*.json <<'PY'
import json,sys;p=sys.argv[1];d=json.load(open(p));d["required"].append("11.4.8");json.dump(d,open(p,"w"))
PY
rm -rf -- "${T:?}/nofix/tests/context/golden_independent"
# fewfix keeps 20 + 10 = 30 fixtures: below the minimum of 40 but above a weakened minimum of 25
ls "$T"/fewfix/tests/context/golden/*.json | tail -n +21 | while read -r f; do rm -f -- "${f:?}"; done
ls "$T"/fewfix/tests/context/golden_independent/*.json | tail -n +11 | while read -r f; do rm -f -- "${f:?}"; done
want "real tree -> PASS" 0 "$GATE" "$REAL" X=1
want "pin naming a missing anchor -> FAIL" 1 "$GATE" "$T/badtable" X=1
want "fixture the router cannot meet -> FAIL" 1 "$GATE" "$T/badlabel" X=1
want "fixture directory missing -> BLIND" 2 "$GATE" "$T/nofix" X=1
want "independent fixture the router cannot meet -> FAIL" 1 "$GATE" "$T/badind" X=1
want "fewer than 40 fixtures (30) -> FAIL" 1 "$GATE" "$T/fewfix" X=1
# an engine whose output differs between two runs of the same input (determinism is only checked with RUNS >= 2)
cat > "$T/flaky.py" <<FLAKY
import json, os, subprocess, sys
r = subprocess.run([sys.executable, "-I", "$REAL/scripts/context/router.py"] + sys.argv[1:], capture_output=True, text=True)
c = "$T/flaky.count"
n = int(open(c).read()) + 1 if os.path.exists(c) else 1
open(c, "w").write(str(n))
try:
    d = json.loads(r.stdout); d["jitter"] = n; out = json.dumps(d, sort_keys=True) + "\\n"
except ValueError:
    out = r.stdout
sys.stdout.write(out); sys.stderr.write(r.stderr); sys.exit(r.returncode)
FLAKY
want "non-deterministic engine with 3 runs -> FAIL" 1 "$GATE" "$T/good" CM_CONTEXT_ROUTER_ENGINE="$T/flaky.py" CM_CONTEXT_ROUTER_RUNS=3
want "same non-deterministic engine with 1 run -> PASS (the RUNS seam is honoured)" 0 "$GATE" "$T/good" CM_CONTEXT_ROUTER_ENGINE="$T/flaky.py" CM_CONTEXT_ROUTER_RUNS=1
want "router missing -> BLIND" 2 "$GATE" "$T/good" CM_CONTEXT_ROUTER_ENGINE="$T/absent.py"
printf 'raise SystemExit(7)\n' > "$T/crash.py"
want "router crash (exit 7) -> BLIND" 2 "$GATE" "$T/good" CM_CONTEXT_ROUTER_ENGINE="$T/crash.py"
printf 'import sys\nsys.stdout.write(\x27{"should":[],"pending":[],"must":[]}\x27)\n' > "$T/mute.py"
# an engine that behaves like the real router except that it selects an anchor for the fabricated needle word
cat > "$T/wrap.py" <<WRAP
import json, subprocess, sys
a = sys.argv[1:]
r = subprocess.run([sys.executable, "-I", "$REAL/scripts/context/router.py"] + a, capture_output=True, text=True)
out = r.stdout
if "--payload" in a:
    try:
        pl = open(a[a.index("--payload") + 1]).read()
    except OSError:
        pl = ""
    if "zzqxv" in pl:
        d = json.loads(out); d["should"] = ["11.4.113"]; out = json.dumps(d, sort_keys=True)
sys.stdout.write(out); sys.stderr.write(r.stderr); sys.exit(r.returncode)
WRAP
want "engine that matches the fabricated needle -> FAIL" 1 "$GATE" "$T/good" CM_CONTEXT_ROUTER_ENGINE="$T/wrap.py"
want "router that selects nothing (blind instrument) -> not PASS" 2 "$GATE" "$T/good" CM_CONTEXT_ROUTER_ENGINE="$T/mute.py"
mutant() { # name old new [expect killed|survived] [lib: edit the library copy instead of the gate]
  [ -z "${MUTANT_ONLY:-}" ] || [[ "$1" == *"$MUTANT_ONLY"* ]] || return 0  # MUTANT_ONLY=<substring> runs only matching mutants (debug aid)
  local n="${1:?}" exp="${4:-killed}" tgt="scripts/gates/cm_context_router.sh";
  [ "${5:-}" = lib ] && tgt="scripts/lib/gate_env_override.sh"; mkdir -p "$T/m/$n/scripts/gates" "$T/m/$n/scripts/lib"; cp "$G/../lib/gate_env_override.sh" "$T/m/$n/scripts/lib/"; cp "$GATE" "$T/m/$n/scripts/gates/cm_context_router.sh"
  python3 -I - "$T/m/$n/$tgt" "$2" "$3" <<'PY' || { echo "BROKEN   $n"; fail=$((fail+1)); return; }
import sys
p,o,n=sys.argv[1:4]; s=open(p).read()
if s.count(o)!=1: sys.exit(3)
open(p,"w").write(s.replace(o,n))
PY
  local g="$T/m/$n/scripts/gates/cm_context_router.sh" bad=0 rc
  # the mutated copy lives outside the tree: pass the real root explicitly
  bash "$g" "$T/badtable" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  bash "$g" "$T/badlabel" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  bash "$g" "$T/nofix" >/dev/null 2>&1; rc=$?; [ "$rc" = 2 ] || bad=1
  CM_CONTEXT_ROUTER_ENGINE="$T/crash.py" bash "$g" "$T/good" >/dev/null 2>&1; rc=$?; [ "$rc" = 2 ] || bad=1
  bash "$g" "$T/fewfix" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  bash "$g" "$T/badind" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  CM_CONTEXT_ROUTER_ENGINE="$T/flaky.py" CM_CONTEXT_ROUTER_RUNS=3 bash "$g" "$T/good" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  CM_CONTEXT_ROUTER_ENGINE="$T/flaky.py" CM_CONTEXT_ROUTER_RUNS=1 bash "$g" "$T/good" >/dev/null 2>&1; rc=$?; [ "$rc" = 0 ] || bad=1
  CM_CONTEXT_ROUTER_ENGINE="$T/wrap.py" bash "$g" "$T/good" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  local res=SURVIVED; [ "$bad" = 1 ] && res=KILLED
  if [ "$exp" = "${res,,}" ]; then echo "$res $n (expected $exp)"; else echo "$res $n (expected $exp)"; fail=$((fail+1)); fi; }
# permanent controls (F1): the unmutated copy in the mutant layout must behave like the shipped gate (an identity edit SURVIVES).
# Before the layout fix every mutant was KILLED because CM_GATE_SELF could not resolve outside */scripts/gates/ and every seam was denied.
mutant control-unmutated 'set -uo pipefail' 'set -uo pipefail' survived
mutant check-data-fail-ignored 'case "$rc" in 0) ;; 1) bad=1 ;; *) blind "router tables' 'case "$rc" in 0|1) ;; *) blind "router tables'
mutant golden-fail-ignored 'case "$rc" in 0) ;; 1) bad=1 ;; *) blind "golden runner' 'case "$rc" in 0|1) ;; *) blind "golden runner'
mutant fixture-minimum-dropped '[ "$total" -ge 40 ] ||' 'true ||'
# (a mutant that ignores an unreadable check-data was tried and survives: the golden runner independently goes BLIND on a crashing engine, so that branch is redundant, not load-bearing)
mutant blind-mapped-to-pass 'case "$rc" in 0) ;; 1) bad=1 ;; *) blind "golden runner' 'case "$rc" in 0|1|2) ;; *) blind "golden runner'
mutant independent-failure-ignored 'case "$rc" in 0) ;; 1) bad=1 ;; *) blind "golden runner' 'case "$rc" in 0) ;; 1) [ "$d" = golden_independent ] || bad=1 ;; *) blind "golden runner'
mutant runs-forced-to-one 'cm_gate_env_set RUNS CM_CONTEXT_ROUTER_RUNS 3 value' 'RUNS=1'
mutant fixture-minimum-weakened '[ "$total" -ge 40 ] ||' '[ "$total" -ge 25 ] ||'
mutant negative-needle-dropped '[ "$neg" = 0 ] ||' 'true ||'
# F4: the library rows this gate's two seams depend on (see the delivery test).
mutant seam-row-ENGINE-dropped $'cm_context_router.sh\tCM_CONTEXT_ROUTER_ENGINE\n' '' killed lib
mutant seam-row-RUNS-dropped $'cm_context_router.sh\tCM_CONTEXT_ROUTER_RUNS\n' '' killed lib
printf '\n%s passed/killed, %s failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
