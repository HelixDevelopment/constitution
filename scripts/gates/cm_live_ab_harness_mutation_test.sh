#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
# cm_live_ab_harness_mutation_test.sh — §1.1 paired mutation test for cm_live_ab_harness.sh.
# Purpose : prove the gate PASSes the real tree and FAILs / goes BLIND on each broken guard value, and that each
#           branch can FAIL (wrapper mutants). Scratch roots are private copies; nothing live is started.
# Usage   : bash scripts/gates/cm_live_ab_harness_mutation_test.sh
# Output  : one ok/FAIL line per case, one KILLED/SURVIVED line per mutant; exit 0 only when all pass.
# Side-effects: writes only inside a mktemp -d directory it removes at the end.
set -uo pipefail
G="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REAL="$(cd "$G/../.." && pwd)"
GATE="$G/cm_live_ab_harness.sh"
export TMPDIR="${TMPDIR:-/mnt/DATA7TB/claude-tmp}"
T="$(mktemp -d)"; : "${T:?}"; trap 'rm -rf -- "${T:?}"' EXIT
pass=0; fail=0
want() { local n="$1" w="$2" g="$3" r="$4"; shift 4
  env "$@" bash "$g" "$r" >"$T/o" 2>&1; local rc=$?
  if [ "$rc" = "$w" ]; then pass=$((pass+1)); printf 'ok   %-46s rc=%s | %s\n' "$n" "$rc" "$(tail -1 "$T/o")"; else fail=$((fail+1)); printf 'FAIL %-46s rc=%s want=%s | %s\n' "$n" "$rc" "$w" "$(tail -2 "$T/o" | tr '\n' ' ')"; fi; }
mkroot() { local d="$T/$1"; mkdir -p "$d/scripts/context" "$d/tests/context"
  cp -r "$REAL/config" "$d/config" 2>/dev/null || { mkdir -p "$d/config"; cp -r "$REAL/config/context" "$d/config/context"; }
  cp "$REAL/scripts/context/live_ab.py" "$REAL/scripts/context/session_usage.py" "$d/scripts/context/"
  mkdir -p "$d/tests/context/fixtures"; cp "$REAL/tests/context/test_live_ab.sh" "$d/tests/context/"; cp "$REAL/tests/context/fixtures/live_ab_cases.py" "$d/tests/context/fixtures/"; }
edit() { python3 -I - "$@" <<'PY'
import sys, json
p, key, val = sys.argv[1:4]
d = json.load(open(p))
d[key] = json.loads(val)
json.dump(d, open(p, "w"), indent=1)
PY
}
for r in good cap261 plan245 fable payg credvar noceil livetest nolimits noengine cap261s fables garbage; do mkroot "$r"; done
L() { echo "$T/$1/config/context/live_run_limits.json"; }
edit "$(L cap261)" hard_cap 261
edit "$(L plan245)" planned_runs 245
edit "$(L fable)" tiers_cheapest_first '[{"name":"fable","model":"claude-fable-5-2","window_tokens":1000000}]'
edit "$(L payg)" alias_class '"payg"'
edit "$(L credvar)" subscription_token_var '"ANTHROPIC_API_KEY"'
sed -i 's/^HARD_CAP_MAX = 260/HARD_CAP_MAX = 999/' "$T/noceil/scripts/context/live_ab.py"
printf 'x --live y\n' > /dev/null; printf 'run --out "$O" "--live"\n' >> "$T/livetest/tests/context/test_live_ab.sh"
# a stub engine (gate-logic fixture) that always "plans" 246 runs, so the gate's OWN checks are what decide
cat > "$T/stub_engine.py" <<'STUB'
# HARD_CAP_MAX = 260 is carried here so the gate's ceiling check sees it
import sys, os, json
HARD_CAP_MAX = 260
out = sys.argv[sys.argv.index("--out") + 1]
os.makedirs(out, exist_ok=True)
open(os.path.join(out, "plan.json"), "w").write('{"total": 246}')
STUB
sed 's/{"total": 246}/not json/' "$T/stub_engine.py" > "$T/stub_engine_bad.py"
edit "$(L cap261s)" hard_cap 261
edit "$(L fables)" tiers_cheapest_first '[{"name":"fable","model":"claude-fable-5-2","window_tokens":1000000}]'
rm "$T/nolimits/config/context/live_run_limits.json"; rm "$T/noengine/scripts/context/live_ab.py"
want "untouched tree -> PASS" 0 "$GATE" "$T/good" X=1
want "hard_cap 261 -> FAIL" 1 "$GATE" "$T/cap261" X=1
want "planned_runs 245 -> FAIL" 1 "$GATE" "$T/plan245" X=1
want "fable tier listed -> FAIL" 1 "$GATE" "$T/fable" X=1
want "alias class payg -> FAIL" 1 "$GATE" "$T/payg" X=1
want "api-key credential variable -> FAIL" 1 "$GATE" "$T/credvar" X=1
want "engine code ceiling removed -> FAIL" 1 "$GATE" "$T/noceil" X=1
want "a test passes the live flag -> FAIL" 1 "$GATE" "$T/livetest" X=1
want "gate-level: hard_cap 261 (stub engine) -> FAIL" 1 "$GATE" "$T/cap261s" CM_LIVE_AB_ENGINE="$T/stub_engine.py"
want "gate-level: fable tier (stub engine) -> FAIL" 1 "$GATE" "$T/fables" CM_LIVE_AB_ENGINE="$T/stub_engine.py"
want "unreadable plan record -> BLIND" 2 "$GATE" "$T/good" CM_LIVE_AB_ENGINE="$T/stub_engine_bad.py"
want "limits file missing -> BLIND" 2 "$GATE" "$T/nolimits" X=1
want "engine missing -> BLIND" 2 "$GATE" "$T/noengine" X=1
mutant() { local n="$1"; mkdir -p "$T/m/$n"; cp "$GATE" "$T/m/$n/cm_live_ab_harness.sh"
  python3 -I - "$T/m/$n/cm_live_ab_harness.sh" "$2" "$3" <<'PY' || { echo "BROKEN   $n"; fail=$((fail+1)); return; }
import sys
p,o,n=sys.argv[1:4]; s=open(p).read()
if s.count(o)!=1: sys.exit(3)
open(p,"w").write(s.replace(o,n))
PY
  local g="$T/m/$n/cm_live_ab_harness.sh" bad=0 rc
  bash "$g" "$T/good" >/dev/null 2>&1; rc=$?; [ "$rc" = 0 ] || bad=1
  bash "$g" "$T/cap261" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  bash "$g" "$T/noceil" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  bash "$g" "$T/livetest" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  bash "$g" "$T/fable" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  bash "$g" "$T/noengine" >/dev/null 2>&1; rc=$?; [ "$rc" = 2 ] || bad=1
  CM_LIVE_AB_ENGINE="$T/stub_engine.py" bash "$g" "$T/cap261s" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  CM_LIVE_AB_ENGINE="$T/stub_engine.py" bash "$g" "$T/fables" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  CM_LIVE_AB_ENGINE="$T/stub_engine_bad.py" bash "$g" "$T/good" >/dev/null 2>&1; rc=$?; [ "$rc" = 2 ] || bad=1
  if [ "$bad" = 1 ]; then echo "KILLED   $n"; else echo "SURVIVED $n"; fail=$((fail+1)); fi; }
mutant fail-mapped-to-pass "1) printf 'VERDICT\\tFAIL\\n'; exit 1 ;;" "1) printf 'VERDICT\\tPASS\\n'; exit 0 ;;"
mutant blind-mapped-to-pass "*) printf 'VERDICT\\tBLIND\\n'; exit 2 ;;" "*) printf 'VERDICT\\tPASS\\n'; exit 0 ;;"
mutant ceiling-check-dropped 'if not re.search(r"^HARD_CAP_MAX = 260\b", src, re.M): bad.append' 'if False: bad.append'
mutant cap-range-widened 'hc > 260 or hc < 246' 'hc > 9999 or hc < 0'
mutant fable-check-dropped 'if re.search("fable", json.dumps(t), re.I): bad.append' 'if False: bad.append'
mutant live-flag-check-dropped 'if re.search(r"""['"'"'"]--live['"'"'"]""", open(os.path.join(tdir, f)).read()): bad.append' 'if False: bad.append'
mutant engine-check-dropped '[ -r "$f" ] || blind' 'false || blind'
mutant plan-step-ignored '[ "$prc" -eq 0 ] ||' 'true ||'
printf '\n%s passed/killed, %s failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
