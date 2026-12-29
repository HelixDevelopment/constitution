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
python3 -I - "$T" <<'PY'
import json,sys,re
t=sys.argv[1]
p=t+"/nocore/progressive/core.md"; L=open(p,encoding="utf-8").read().split("\n")
open(p,"w",encoding="utf-8").write("\n".join(l for l in L if "§11.4.284" not in l))
p=t+"/nopin/config/context/governance_rules.json"; d=json.load(open(p)); d["pins"]=[x for x in d["pins"] if x["id"]!="decision-layer"]; json.dump(d,open(p,"w"))
p=t+"/nopath/config/context/path_classes.json"; d=json.load(open(p)); d["classes"]=[x for x in d["classes"] if x["name"]!="decision-layer"]; json.dump(d,open(p,"w"))
PY
python3 -I -c 'import sys;p=sys.argv[1];L=open(p,encoding="utf-8").read().split("\n");open(p,"w",encoding="utf-8").write("\n".join(l for l in L if "(§11.4.113)" not in l))' "$T/noneedle/progressive/core.md"
rm "$T/nocorefile/progressive/core.md"; rm "$T/norouter/scripts/context/router.py"
want "real delivery data -> PASS" 0 "$REAL"
want "scratch copy of the real data -> PASS" 0 "$T/good"
want "core without the decision-layer rule -> FAIL" 1 "$T/nocore"
want "decision-layer pin removed -> FAIL (routed text empty)" 1 "$T/nopin"
want "decision-layer path class removed -> FAIL" 1 "$T/nopath"
want "core file missing -> BLIND" 2 "$T/nocorefile"
want "router missing -> BLIND" 2 "$T/norouter"
want "control needle absent from the core -> BLIND" 2 "$T/noneedle"
cases() { # gate-copy -> 0 when every discriminating case gives the shipped rc
  local g="$1" bad=0 rc
  bash "$g" "$T/good" >/dev/null 2>&1; rc=$?; [ "$rc" = 0 ] || bad=1
  bash "$g" "$T/nocore" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  bash "$g" "$T/nopin" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  bash "$g" "$T/nopath" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  bash "$g" "$T/nocorefile" >/dev/null 2>&1; rc=$?; [ "$rc" = 2 ] || bad=1
  bash "$g" "$T/norouter" >/dev/null 2>&1; rc=$?; [ "$rc" = 2 ] || bad=1
  bash "$g" "$T/noneedle" >/dev/null 2>&1; rc=$?; [ "$rc" = 2 ] || bad=1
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
mutant core-check-dropped 'L0_OK=0' 'L0_OK=1'
mutant core-missing-not-blind '[ -r "$CORE" ] || { echo' 'false || { echo'
mutant router-missing-not-blind '[ -r "$ROUTER" ] || { echo' 'false || { echo'
mutant routed-check-dropped 'ROUTED_BAD=$((ROUTED_BAD+1))' ':'
mutant fail-mapped-to-pass 'if [ "$L0_OK" != 1 ] || [ "$ROUTED_BAD" != 0 ]; then' 'if false; then'
mutant control-needle-dropped "grep -q '(§11.4.113)' \"\$CORE\" && NEEDLE_OK=1" 'NEEDLE_OK=1'
printf '\n%s passed/killed, %s failed\n' "$pass" "$fail"
[ "$fail" = 0 ]
