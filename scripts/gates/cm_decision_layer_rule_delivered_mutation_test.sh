#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
# cm_decision_layer_rule_delivered_mutation_test.sh — §1.1 paired mutation test for cm_decision_layer_rule_delivered.sh.
# Purpose : prove the gate PASSes on the real delivery data, FAILs when the always-loaded core loses the decision-layer
#           rule, when a routed probe prompt no longer finds its anchor (pin removed, path class removed), is BLIND on an
#           unreadable core or router, and that each of its own branches can fail (wrapper mutants).
# Usage   : bash scripts/gates/cm_decision_layer_rule_delivered_mutation_test.sh
# Output  : one ok/FAIL line per case, one KILLED/SURVIVED line per mutant; exit 0 only when all pass.
# Side-effects: writes only inside a mktemp -d directory it removes at the end; fake HOME; no network.
set -uo pipefail
G="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REAL="$(cd "$G/../.." && pwd)"
GATE="$G/cm_decision_layer_rule_delivered.sh"
T="$(mktemp -d)"; : "${T:?}"; trap 'chmod -R u+rwx "${T:?}" 2>/dev/null; rm -rf -- "${T:?}"' EXIT
export HOME="$T/home"; mkdir -p "$HOME"
pass=0; fail=0
want() { # name want-rc root
  bash "$GATE" "$3" >"$T/o" 2>&1; local rc=$?
  if [ "$rc" = "$2" ]; then pass=$((pass+1)); printf 'ok   %-52s rc=%s | %s\n' "$1" "$rc" "$(tail -1 "$T/o")"; else fail=$((fail+1)); printf 'FAIL %-52s rc=%s want=%s\n' "$1" "$rc" "$2"; sed 's/^/     /' "$T/o" | head -6; fi; }
mkroot() { local d="$T/$1"; mkdir -p "$d/progressive" "$d/scripts/context" "$d/config"
  cp -r "$REAL/config/context" "$d/config/context"; cp "$REAL/progressive/core.md" "$REAL/progressive/index.md" "$REAL/progressive/cards.json" "$REAL/progressive/catalog.json" "$d/progressive/"
  cp "$REAL"/scripts/context/*.py "$d/scripts/context/"; }
mkroot good; mkroot nocore; mkroot nopin; mkroot nopath; mkroot nocorefile; mkroot norouter; mkroot noneedle
for r in noescal nomodel no279 no285 pendingonly no291pin no284pin no285pin crashrouter flipok flipbad flipnoesc; do mkroot $r; done
python3 -I - "$T" <<'PY'
import json,sys,re
t=sys.argv[1]
p=t+"/nocore/progressive/core.md"; L=open(p,encoding="utf-8").read().split("\n")
open(p,"w",encoding="utf-8").write("\n".join(l for l in L if "§11.4.284" not in l))
p=t+"/nopin/config/context/governance_rules.json"; d=json.load(open(p)); d["pins"]=[x for x in d["pins"] if x["id"]!="decision-layer"]; json.dump(d,open(p,"w"))
p=t+"/nopath/config/context/path_classes.json"; d=json.load(open(p)); d["classes"]=[x for x in d["classes"] if x["name"]!="decision-layer"]; json.dump(d,open(p,"w"))
PY
python3 -I -c 'import sys;p=sys.argv[1];L=open(p,encoding="utf-8").read().split("\n");open(p,"w",encoding="utf-8").write("\n".join(l for l in L if "(§11.4.113)" not in l))' "$T/noneedle/progressive/core.md"
python3 -I - "$T" "$REAL" <<'PY2'
import json,sys,shutil
t,real=sys.argv[1:3]
def edit_core(r,old,new):
    p=t+"/"+r+"/progressive/core.md"; s=open(p,encoding="utf-8").read(); assert s.count(old)==1,(r,old); open(p,"w",encoding="utf-8").write(s.replace(old,new))
edit_core("noescal","escalates","raises")
edit_core("nomodel","by a decision model","by a model")
edit_core("no279","§11.4.279","§11.4.2")
edit_core("no285","§11.4.285 threshold","§11.4.2 threshold")
def pins(r,fn):
    p=t+"/"+r+"/config/context/governance_rules.json"; d=json.load(open(p)); fn(d); json.dump(d,open(p,"w"))
def setmax(d): d["limits"]["max_should"]=1
pins("pendingonly",setmax)
def drop(i):
    def f(d):
        for x in d["pins"]:
            if x["id"]=="decision-layer": x["should"]=[y for y in x["should"] if y!=i]
    return f
pins("no291pin",drop("11.4.291")); pins("no285pin",drop("11.4.285")); pins("no284pin",drop("11.4.284"))
open(t+"/crashrouter/scripts/context/router.py","w").write("raise SystemExit(7)\n")
core=open(real+"/progressive/core.md",encoding="utf-8").read()
for r in ("flipok","flipbad","flipnoesc"):
    body=core
    if r=="flipbad": body="\n".join(l for l in core.split("\n") if "(§11.4.284)" not in l)
    if r=="flipnoesc": body=core.replace("escalates","raises")
    open(t+"/"+r+"/CLAUDE.md","w",encoding="utf-8").write(body)
PY2
rm "$T/nocorefile/progressive/core.md"; rm "$T/norouter/scripts/context/router.py"
want "real delivery data -> PASS" 0 "$REAL"
want "scratch copy of the real data -> PASS" 0 "$T/good"
want "core without the decision-layer rule -> FAIL" 1 "$T/nocore"
want "decision-layer pin removed -> FAIL (routed text empty)" 1 "$T/nopin"
want "decision-layer path class removed -> FAIL" 1 "$T/nopath"
want "core file missing -> BLIND" 2 "$T/nocorefile"
want "router missing -> BLIND" 2 "$T/norouter"
want "control needle absent from the core -> BLIND" 2 "$T/noneedle"
want "core without the escalation verb -> FAIL" 1 "$T/noescal"
want "core line without 'decision model' -> FAIL" 1 "$T/nomodel"
want "core line without the §11.4.279 pointer -> FAIL" 1 "$T/no279"
want "core line without the §11.4.285 pointer -> FAIL" 1 "$T/no285"
want "id only in pending is not delivered -> FAIL" 1 "$T/pendingonly"
want "llmctl probe not delivered (pin lacks 291) -> FAIL" 1 "$T/no291pin"
want "typed-decision probe not delivered (pin lacks 284) -> FAIL" 1 "$T/no284pin"
want "recalibrate probe not delivered (pin lacks 285) -> FAIL" 1 "$T/no285pin"
want "router crash -> BLIND" 2 "$T/crashrouter"
want "no carrier flipped -> no-op (covered by the good roots)" 0 "$T/good"
want "flipped carriers with the rule -> PASS" 0 "$T/flipok"
want "flipped carrier without the §11.4.284 line -> FAIL" 1 "$T/flipbad"
want "flipped carrier without the escalation verb -> FAIL" 1 "$T/flipnoesc"
cases() { # gate-copy -> 0 when every discriminating case gives the shipped rc
  local g="$1" bad=0 rc
  bash "$g" "$T/good" >/dev/null 2>&1; rc=$?; [ "$rc" = 0 ] || bad=1
  bash "$g" "$T/nocore" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  bash "$g" "$T/nopin" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  bash "$g" "$T/nopath" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  bash "$g" "$T/nocorefile" >/dev/null 2>&1; rc=$?; [ "$rc" = 2 ] || bad=1
  bash "$g" "$T/norouter" >/dev/null 2>&1; rc=$?; [ "$rc" = 2 ] || bad=1
  bash "$g" "$T/noneedle" >/dev/null 2>&1; rc=$?; [ "$rc" = 2 ] || bad=1
  bash "$g" "$T/noescal" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  bash "$g" "$T/nomodel" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  bash "$g" "$T/no279" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  bash "$g" "$T/no285" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  bash "$g" "$T/pendingonly" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  bash "$g" "$T/no291pin" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  bash "$g" "$T/no284pin" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  bash "$g" "$T/no285pin" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  bash "$g" "$T/crashrouter" >/dev/null 2>&1; rc=$?; [ "$rc" = 2 ] || bad=1
  bash "$g" "$T/flipok" >/dev/null 2>&1; rc=$?; [ "$rc" = 0 ] || bad=1
  bash "$g" "$T/flipbad" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  bash "$g" "$T/flipnoesc" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  return "$bad"; }
mutant() { # name old new expect
  local n="$1" exp="${4:-killed}"; mkdir -p "$T/m/$n"; cp "$GATE" "$T/m/$n/g.sh"
  python3 -I - "$T/m/$n/g.sh" "$2" "$3" <<'PY' || { echo "BROKEN   $n"; fail=$((fail+1)); return; }
import sys
p,o,n=sys.argv[1:4]; s=open(p).read()
if s.count(o)!=1: sys.exit(3)
open(p,"w").write(s.replace(o,n))
PY
  local res=SURVIVED; cases "$T/m/$n/g.sh" || res=KILLED
  if [ "$exp" = killed ] && [ "$res" = KILLED ]; then echo "KILLED   $n"
  elif [ "$exp" = survived ] && [ "$res" = SURVIVED ]; then echo "SURVIVED $n (expected: a comment-only edit changes no behaviour)"
  else echo "$res $n (expected $exp)"; fail=$((fail+1)); fi; }
mutant control-unmutated 'set -uo pipefail' 'set -uo pipefail' survived
mutant control-comment-only '# See also:' '# See also (no-op edit):' survived
mutant core-check-dropped 'rule_ok "$CORE" && L0_OK=1' 'L0_OK=1'
mutant decision-model-check-dropped "printf '%s' \"\$ln\" | grep -qF 'decision model' || return 1" ':'
mutant s279-check-dropped "printf '%s' \"\$ln\" | grep -qF '§11.4.279' || return 1" ':'
mutant s285-check-dropped "printf '%s' \"\$ln\" | grep -qF '§11.4.285' || return 1" ':'
mutant escalates-check-dropped "printf '%s' \"\$ln\" | grep -qF 'escalates' || return 1" ':'
mutant carrier-check-dropped 'rule_ok "$ROOT/$c" || {' 'false || {'
mutant pending-counted-as-delivered 'd["must"]+d["should"]' 'd["must"]+d["should"]+d["pending"]'
mutant router-crash-not-blind '|| blind "router failed on probe' '|| : "router failed on probe'
mutant probe-291-removed 'probe "llmctl placement" 11.4.291' ': "llmctl placement" 11.4.291'
mutant probe-284-removed 'probe "typed decision" 11.4.284' ': "typed decision" 11.4.284'
mutant probe-285-removed 'probe "recalibrate thresholds" 11.4.285' ': "recalibrate thresholds" 11.4.285'
mutant probe-279-removed 'probe "edit of a Jev script" 11.4.279' ': "edit of a Jev script" 11.4.279'
mutant core-missing-not-blind '[ -r "$CORE" ] || { echo' 'false || { echo'
mutant router-missing-not-blind '[ -r "$ROUTER" ] || { echo' 'false || { echo'
mutant routed-check-dropped 'ROUTED_BAD=$((ROUTED_BAD+1))' ':'
mutant fail-mapped-to-pass 'if [ "$L0_OK" != 1 ] || [ "$ROUTED_BAD" != 0 ]; then' 'if false; then'
mutant control-needle-dropped "grep -q '(§11.4.113)' \"\$CORE\" && NEEDLE_OK=1" 'NEEDLE_OK=1'
printf '\n%s passed/killed, %s failed\n' "$pass" "$fail"
[ "$fail" = 0 ]
