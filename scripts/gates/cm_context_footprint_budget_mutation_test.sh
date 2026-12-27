#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
# cm_context_footprint_budget_mutation_test.sh — §1.1 paired mutation test for cm_context_footprint_budget.sh and
#   scripts/context/footprint.py (WP2).
# Purpose : prove the gate can FAIL and can go BLIND, on a real tree and on each mutation of the core layer the plan
#           names (remove one core rule, remove the status check, add a timestamp, exceed the budget, point the gate
#           at an empty file), plus a stale layer, an absent limits file, an unreadable canon, a missing or crashing
#           builder and a failing control needle; then mutate the wrapper and the engine and require each mutant to
#           be caught.
# Usage   : bash scripts/gates/cm_context_footprint_budget_mutation_test.sh
# Output  : one ok/FAIL line per case, one KILLED/SURVIVED line per mutant; exit 0 only when all pass.
# Side-effects: writes only inside a mktemp -d directory it removes at the end.
set -uo pipefail
G="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REAL="$(cd "$G/../.." && pwd)"
GATE="${GATE:-$G/cm_context_footprint_budget.sh}"
export HELIX_TEST_MODE=1  # opens the (gate, override) seams listed in scripts/lib/gate_env_override.sh CM_GATE_TM_SEAMS; the engine/builder overrides below are ignored without it
T="$(mktemp -d)"; : "${T:?}"; trap 'chmod -R u+rwx "${T:?}" 2>/dev/null; rm -rf -- "${T:?}"' EXIT
pass=0; fail=0
want() { # name want-rc gate root [grep-pattern-in-output] [env...]
  local n="$1" w="$2" g="$3" r="$4" pat="$5"; shift 5
  env "$@" bash "$g" "$r" >"$T/o" 2>&1; local rc=$?
  if [ "$rc" = "$w" ] && { [ -z "$pat" ] || grep -q -- "$pat" "$T/o"; }; then pass=$((pass+1)); printf 'ok   %-52s rc=%s\n' "$n" "$rc"
  else fail=$((fail+1)); printf 'FAIL %-52s rc=%s want=%s pattern=%s | %s\n' "$n" "$rc" "$w" "$pat" "$(tail -2 "$T/o" | tr '\n' ' ')"; fi; }
mkroot() { local d="$T/$1"; mkdir -p "$d/progressive" "$d/config"
  ln -s "$REAL/Constitution.md" "$d/Constitution.md"; cp -r "$REAL/config/context" "$d/config/context"
  local f; for f in catalog.json rules_manifest.json index.md cards.json core.md; do cp "$REAL/progressive/$f" "$d/progressive/$f"; done
  cp -r "$REAL/progressive/rules" "$d/progressive/rules"; }
# the builder is the real one (the staleness check is its --check); scratch roots keep private copies of the layers
# the builder is reached through a shim under $T: the override is honoured only for a path under the temp root (or the
# gate'"'"'s own trusted builder), and the mutant copies below do not sit next to the real builder
printf 'import runpy,sys\nsys.path.insert(0,"%s")\nsys.argv[0]="%s/build_layers.py"\nrunpy.run_path(sys.argv[0],run_name="__main__")\n' "$REAL/scripts/context" "$REAL/scripts/context" > "$T/builder_shim.py"
export CM_CONTEXT_FOOTPRINT_BUILDER="$T/builder_shim.py"
for r in good norule nostatus stamp stamp2 hostp big cards l1big empty nocore nolimits nodata noreq limarr stale nocanon dropdata trunc trunc12 nostat; do mkroot "$r"; done
python3 -I - "$T" <<'PY'
import sys,re,json
T=sys.argv[1]
def rw(root,f):
    p=f"{T}/{root}/progressive/core.md"; return p
p=rw("norule","core.md"); s=open(p,encoding="utf-8").read()
s="\n".join(l for l in s.split("\n") if not l.startswith("- **No force-push**"))+"\n"; open(p,"w",encoding="utf-8").write(s)
p=rw("nostatus","core.md"); s=open(p,encoding="utf-8").read()
s=s.replace("HELIX-CTX ACTIVE","HELIX-CTX-OK"); open(p,"w",encoding="utf-8").write(s)
p=rw("stamp","core.md"); open(p,"a",encoding="utf-8").write("Generated 2026-12-25.\n")
p=rw("stamp2","core.md"); open(p,"a",encoding="utf-8").write("Checked on 25 December 2026 and 2026/12/25 and December 2026 and 25/12/2026 and 20261225.\n")
p=rw("hostp","core.md"); open(p,"a",encoding="utf-8").write("See ~/scripts and /opt/x and /srv/y.\n")
p=rw("big","core.md"); open(p,"a",encoding="utf-8").write("padding "*1000+"\n")
open(rw("empty","core.md"),"w").close()
PY
python3 -I - "$T/cards/config/context/layer_limits.json" <<'PY'
import json,sys
p=sys.argv[1]; d=json.load(open(p)); d["cards_form_limit_bytes"]=1000; json.dump(d,open(p,"w"),indent=1,sort_keys=True)
PY
python3 -I - "$T/l1big/config/context/layer_limits.json" <<'PY'
import json,sys
p=sys.argv[1]; d=json.load(open(p)); d["l1_max_bytes"]=1000; json.dump(d,open(p,"w"),indent=1,sort_keys=True)
PY
printf '[]' > "$T/limarr/config/context/layer_limits.json"
python3 -I - "$T/nostat/config/context/core_required.json" <<'PY'
import json,sys
p=sys.argv[1]; d=json.load(open(p)); d["status_phrases"]=[]; json.dump(d,open(p,"w"),indent=1)
PY
rm "$T/nocore/progressive/core.md" "$T/nolimits/config/context/layer_limits.json" "$T/nodata/config/context/core_anchors.json" "$T/noreq/config/context/core_required.json"
# F14/F7: the core data and the core are regenerated CONSISTENTLY (the builder's own --check passes), so only the
# independent oracle config/context/core_required.json can notice a rule that is gone or cut short
python3 -I - "$T/dropdata/config/context/core_anchors.json" "$T/trunc/config/context/core_anchors.json" "$T/trunc12/config/context/core_anchors.json" <<'PY'
import json,sys
p=sys.argv[1]; d=json.load(open(p)); d["rules"]=[r for r in d["rules"] if r["anchor"]!="§11.4.113"]; json.dump(d,open(p,"w"),ensure_ascii=False,indent=1)
p=sys.argv[2]; d=json.load(open(p))
for r in d["rules"]:
    if r["anchor"]=="§11.4.287": r["spans"]=["no agent"]
json.dump(d,open(p,"w"),ensure_ascii=False,indent=1)
# R3 F-1: items 5 and 6 of section 12.1 cut to their first name, and the "Forbidden operations" head dropped, each regenerated consistently
p=sys.argv[3]; d=json.load(open(p))
for r in d["rules"]:
    if r["anchor"]=="§12.1":
        r["spans"]=["**Suspending the host**","**Hibernating / hybrid-sleeping**","**Logging out the user**: `loginctl terminate-session`,\n   `pkill -u <user>`, `systemctl --user --kill`, anything that\n   signals `user@<uid>.service`.","**Unbounded-memory operations** inside `user@<uid>.service`\n   cgroup.","**Programmatic rfkill toggles","**Disabling systemd-logind"]
json.dump(d,open(p,"w"),ensure_ascii=False,indent=1)
PY
for r in dropdata trunc trunc12; do python3 -I "$REAL/scripts/context/build_layers.py" --write --source "$T/$r/Constitution.md" --out "$T/$r/progressive" --config "$T/$r/config/context" >"$T/regen_$r.out" 2>&1 || echo "regen $r failed: $(tail -1 "$T/regen_$r.out")"; done
# stale: a root whose canon is a private copy with one core rule's text changed; its layers still match the OLD canon
rm "$T/stale/Constitution.md"; cp "$REAL/Constitution.md" "$T/stale/Constitution.md"
python3 -I - "$T/stale/Constitution.md" <<'PY'
import sys
p=sys.argv[1]; s=open(p,encoding="utf-8").read(); k="force-push is STRICTLY FORBIDDEN"
i=s.index(k); open(p,"w",encoding="utf-8").write(s[:i]+k+" (changed)"+s[i+len(k):])
PY
rm "$T/nocanon/Constitution.md"
want "untouched layers -> PASS" 0 "$GATE" "$T/good" "VERDICT.PASS" X=1
want "one core rule removed -> FAIL" 1 "$GATE" "$T/norule" "core anchor §11.4.113 has no rule line" X=1
want "status check removed -> FAIL" 1 "$GATE" "$T/nostatus" "lacks the required text 'HELIX-CTX ACTIVE'" X=1
want "a timestamp added to the core -> FAIL" 1 "$GATE" "$T/stamp" "holds a date" X=1
want "core over its budget -> FAIL" 1 "$GATE" "$T/big" "over its budget" X=1
want "core form over its limit -> FAIL" 1 "$GATE" "$T/big" "core form (L0 + L1)" X=1
want "empty core.md (gate pointed at an empty file) -> BLIND" 2 "$GATE" "$T/empty" "is empty" X=1
want "core.md missing -> BLIND" 2 "$GATE" "$T/nocore" "missing or unreadable" X=1
want "limits file missing -> BLIND" 2 "$GATE" "$T/nolimits" "layer_limits.json unreadable" X=1
want "core data missing -> BLIND (the builder cannot judge)" 2 "$GATE" "$T/nodata" "could not complete" X=1
want "core oracle config missing -> BLIND" 2 "$GATE" "$T/noreq" "core_required.json unreadable" X=1
want "empty status_phrases in the oracle -> BLIND" 2 "$GATE" "$T/nostat" "core_required.json unreadable" X=1
want "layer_limits.json is a JSON array -> BLIND, no traceback" 2 "$GATE" "$T/limarr" "layer_limits.json unreadable" X=1
want "a rule dropped from the core data and the core regenerated -> FAIL (F14)" 1 "$GATE" "$T/dropdata" "core anchor §11.4.113 has no rule line" X=1
want "a rule cut to two words, core regenerated -> FAIL (F7)" 1 "$GATE" "$T/trunc" "core rule §11.4.287 no longer says" X=1
want "section 12.1 items 5, 6 and the head cut, core regenerated -> FAIL (R3 F-1)" 1 "$GATE" "$T/trunc12" "core rule §12.1 no longer says" X=1
want "a long-form date in the core -> FAIL" 1 "$GATE" "$T/stamp2" "holds a date" X=1
want "~/, /opt/ and /srv/ in the core -> FAIL" 1 "$GATE" "$T/hostp" "host path" X=1
want "L1 over its limit -> FAIL" 1 "$GATE" "$T/l1big" "L1 index is" X=1
want "cards form over its limit -> FAIL" 1 "$GATE" "$T/cards" "cards form is" X=1
want "layer stale versus canon -> FAIL" 1 "$GATE" "$T/stale" "stale versus canon" X=1
want "canon missing -> BLIND (not checked is not clean)" 2 "$GATE" "$T/nocanon" "Constitution.md unreadable" X=1
want "engine missing -> BLIND" 2 "$GATE" "$T/good" "" CM_CONTEXT_FOOTPRINT_ENGINE="$T/absent.py"
printf 'raise SystemExit(7)\n' > "$T/crash.py"
want "engine crash (exit 7) -> BLIND" 2 "$GATE" "$T/good" "" CM_CONTEXT_FOOTPRINT_ENGINE="$T/crash.py"
want "builder missing -> BLIND" 2 "$GATE" "$T/good" "builder not readable" CM_CONTEXT_FOOTPRINT_BUILDER="$T/absent_builder.py"
printf 'raise SystemExit(2)\n' > "$T/crash2.py"
want "builder exit 2 (canon unreadable) -> BLIND" 2 "$GATE" "$T/good" "could not complete" CM_CONTEXT_FOOTPRINT_BUILDER="$T/crash2.py"
printf 'import sys\nsys.stderr.write("Traceback (most recent call last):\\n")\nsys.exit(1)\n' > "$T/tb.py"
want "builder traceback (exit 1) -> BLIND, never 'stale'" 2 "$GATE" "$T/good" "could not complete" CM_CONTEXT_FOOTPRINT_BUILDER="$T/tb.py"
bash "$GATE" "$T/good" --out /proc/absent_dir/x.json >"$T/o" 2>&1; rc=$?
if [ "$rc" = 2 ] && ! grep -q Traceback "$T/o"; then pass=$((pass+1)); echo "ok   unwritable --out -> BLIND, no traceback            rc=2"; else fail=$((fail+1)); echo "FAIL unwritable --out rc=$rc"; fi
want "builder crash (exit 7) -> BLIND" 2 "$GATE" "$T/good" "could not complete" CM_CONTEXT_FOOTPRINT_BUILDER="$T/crash.py"
# a failing control needle makes the engine BLIND: run the engine with the byte counter off by one
ctlcase() { python3 -I - "$1" "$T/good" "$REAL/scripts/context/build_layers.py" "${2:-pos}" <<'PY'
import importlib.util,sys
sp=importlib.util.spec_from_file_location("fp",sys.argv[1]); m=importlib.util.module_from_spec(sp); sp.loader.exec_module(m)
orig=m.measure_file
def bent(p):
    r=orig(p)
    if sys.argv[4]=="pos" and r.get("status")=="present" and r["bytes"]==4000: r["bytes"]=3999
    if sys.argv[4]=="neg" and r.get("status")=="absent": return {"status":"present","bytes":0,"est_tokens":0,"sha256":""}
    return r
m.measure_file=bent
sys.exit(m.main(["--root",sys.argv[2],"--builder",sys.argv[3]]))
PY
}
ctlcase "$REAL/scripts/context/footprint.py" >/dev/null 2>&1; rc=$?
if [ "$rc" = 2 ]; then pass=$((pass+1)); echo "ok   a failing positive control -> BLIND                  rc=2"; else fail=$((fail+1)); echo "FAIL failing control gave rc=$rc"; fi
ctlcase "$REAL/scripts/context/footprint.py" neg >/dev/null 2>&1; rc=$?
if [ "$rc" = 2 ]; then pass=$((pass+1)); echo "ok   a failing negative control -> BLIND                  rc=2"; else fail=$((fail+1)); echo "FAIL failing negative control gave rc=$rc"; fi
# the real tree passes and writes the measurement
bash "$GATE" "$REAL" --out "$T/real.json" >"$T/real.out" 2>&1; rc=$?
if [ "$rc" = 0 ] && python3 -I -c 'import json,sys;d=json.load(open(sys.argv[1]));assert all(c["as_shipped"]["status"]=="present" for c in d["carriers"])' "$T/real.json"; then pass=$((pass+1)); echo "ok   real tree -> PASS, four carriers measured"; else fail=$((fail+1)); echo "FAIL real tree rc=$rc"; fi
# the machine-written measurement: written, parseable, has every layer and form, and the controls
bash "$GATE" "$T/good" --out "$T/m.json" >/dev/null 2>&1
python3 -I - "$T/m.json" <<'PY' && { pass=$((pass+1)); echo "ok   measurement JSON: layers, forms, carriers, controls"; } || { fail=$((fail+1)); echo "FAIL measurement JSON incomplete"; }
import json,sys
d=json.load(open(sys.argv[1]))
assert d["verdict"]=="PASS" and d["token_proxy"].startswith("ceil(bytes/4)")
for k in ("l0","l1","l2"): assert d["layers"][k]["bytes"]>0 and d["layers"][k]["est_tokens"]==-(-d["layers"][k]["bytes"]//4) and len(d["layers"][k]["sha256"])==64
for k in ("core","cards"): assert d["forms"][k]["bytes"]>0
assert d["forms"]["core"]["bytes"]==d["layers"]["l0"]["bytes"]+d["layers"]["l1"]["bytes"]
assert {c["name"] for c in d["carriers"]}=={"CLAUDE.md","AGENTS.md","GEMINI.md","QWEN.md"}
assert all(c["as_shipped"]["status"] in ("present","absent") for c in d["carriers"])
assert d["controls"]["positive"]["ok"] and d["controls"]["negative"]["ok"]
PY
cmp -s <(bash "$GATE" "$T/good" --out "$T/m1.json" >/dev/null 2>&1; cat "$T/m1.json") <(bash "$GATE" "$T/good" --out "$T/m2.json" >/dev/null 2>&1; cat "$T/m2.json") && { pass=$((pass+1)); echo "ok   two runs write identical measurement bytes"; } || { fail=$((fail+1)); echo "FAIL measurement is not deterministic"; }
# --- mutants of the engine and the wrapper: each must be caught by the discriminating cases below
mutant() { # name file old new [killed|survived]
  local n="$1" f="$2" exp="${5:-killed}"; mkdir -p "$T/m/$n/scripts/context" "$T/m/$n/scripts/gates" "$T/m/$n/scripts/lib"
  # the guard library beside the copy: without it the wrapper falls back to a stub that ignores every override and every
  # mutant is vacuously killed (review F1 of PR 155)
  cp "$REAL/scripts/lib/gate_env_override.sh" "$T/m/$n/scripts/lib/"
  cp "$REAL/scripts/context/footprint.py" "$T/m/$n/scripts/context/"; cp "$GATE" "$T/m/$n/scripts/gates/cm_context_footprint_budget.sh"
  python3 -I - "$T/m/$n/$f" "$3" "$4" <<'PY' || { echo "BROKEN   $n"; fail=$((fail+1)); return; }
import sys
p,o,n=sys.argv[1:4]; s=open(p).read()
if s.count(o)!=1: sys.exit(3)
open(p,"w").write(s.replace(o,n))
PY
  local g="$T/m/$n/scripts/gates/cm_context_footprint_budget.sh" bad=0 rc
  export CM_CONTEXT_FOOTPRINT_ENGINE="$T/m/$n/scripts/context/footprint.py"
  bash "$g" "$T/good" >/dev/null 2>&1; rc=$?; [ "$rc" = 0 ] || bad=1
  local c root wrc pat
  for c in "norule|1|core anchor §11.4.113 has no rule line" "nostatus|1|lacks the required text" "stamp|1|holds a date" \
           "big|1|over its budget" "big|1|core form (L0 + L1)" "cards|1|cards form is" "stale|1|stale versus canon" \
           "empty|2|is empty" "nocore|2|missing or unreadable" "nolimits|2|layer_limits.json unreadable" \
           "nodata|2|could not complete" "noreq|2|core_required.json unreadable" "limarr|2|layer_limits.json unreadable" "dropdata|1|has no rule line" "trunc|1|no longer says" "trunc12|1|no longer says" "stamp2|1|holds a date" "hostp|1|host path" "l1big|1|L1 index is" "nocanon|2|Constitution.md unreadable" "nostat|2|core_required.json unreadable"; do
    root="${c%%|*}"; wrc="${c#*|}"; pat="${wrc#*|}"; wrc="${wrc%%|*}"
    bash "$g" "$T/$root" >"$T/mo" 2>&1; rc=$?; { [ "$rc" = "$wrc" ] && grep -q -- "$pat" "$T/mo"; } || bad=1
  done
  CM_CONTEXT_FOOTPRINT_BUILDER="$T/tb.py" bash "$g" "$T/good" >/dev/null 2>&1; rc=$?; [ "$rc" = 2 ] || bad=1
  bash "$g" "$T/good" --out /proc/absent_dir/x.json >/dev/null 2>&1; rc=$?; [ "$rc" = 2 ] || bad=1
  ctlcase "$T/m/$n/scripts/context/footprint.py" neg >/dev/null 2>&1; rc=$?; [ "$rc" = 2 ] || bad=1
  CM_CONTEXT_FOOTPRINT_BUILDER="$T/crash.py" bash "$g" "$T/good" >/dev/null 2>&1; rc=$?; [ "$rc" = 2 ] || bad=1
  CM_CONTEXT_FOOTPRINT_BUILDER="$T/crash2.py" bash "$g" "$T/good" >/dev/null 2>&1; rc=$?; [ "$rc" = 2 ] || bad=1
  ctlcase "$T/m/$n/scripts/context/footprint.py" >/dev/null 2>&1; rc=$?; [ "$rc" = 2 ] || bad=1
  unset CM_CONTEXT_FOOTPRINT_ENGINE
  local res=SURVIVED; [ "$bad" = 1 ] && res=KILLED
  if [ "$exp" = killed ] && [ "$res" = KILLED ]; then echo "KILLED   $n"
  elif [ "$exp" = survived ] && [ "$res" = SURVIVED ]; then echo "SURVIVED $n (expected: a comment-only edit changes no behaviour)"
  else echo "$res $n (expected $exp)"; fail=$((fail+1)); fi; }
# (the two controls below, control-unmutated and control-comment-only, are the permanent positive controls of this section)

E=scripts/context/footprint.py; W=scripts/gates/cm_context_footprint_budget.sh
mutant control-unmutated $W 'set -uo pipefail' 'set -uo pipefail' survived
mutant control-comment-only $W '# See also:' '# See also (no-op edit):' survived
mutant fail-mapped-to-pass $W "1) printf 'VERDICT\\tFAIL\\n'; exit 1 ;;" "1) printf 'VERDICT\\tPASS\\n'; exit 0 ;;"
mutant blind-mapped-to-pass $W "*) printf 'VERDICT\\tBLIND\\n'; exit 2 ;;" "*) printf 'VERDICT\\tPASS\\n'; exit 0 ;;"
mutant blind-mapped-to-fail $W "*) printf 'VERDICT\\tBLIND\\n'; exit 2 ;;" "*) printf 'VERDICT\\tFAIL\\n'; exit 1 ;;"
mutant engine-check-dropped $W '[ -r "$ENGINE" ] || {' 'false || {'
mutant l0-budget-ignored $E 'if b0 > limits["l0_budget_bytes"]:' 'if False:'
mutant core-form-limit-ignored $E 'if forms["core"]["bytes"] > limits["core_form_limit_bytes"]:' 'if False:'
mutant cards-form-limit-ignored $E 'if forms["cards"]["bytes"] > limits["cards_form_limit_bytes"]:' 'if False:'
mutant core-anchor-check-dropped $E 'if seg is None:' 'if False:'
mutant phrase-check-dropped $E 'if " ".join(ph.split()) not in seg:' 'if False:'
mutant l1-limit-ignored $E 'if b1 > limits["l1_max_bytes"]:' 'if False:'
mutant host-path-check-dropped $E 'if HOST_PATH_RE.search(text) or "docs/accesses" in text:' 'if False:'
mutant neg-control-ignored $E 'pos_ok and neg_ok' 'pos_ok'
mutant traceback-as-stale $E 'if "Traceback (most recent call last)" in (r.stderr or ""):' 'if False:'
mutant crash-guard-dropped $E 'except Exception as e:  # noqa' 'except ZeroDivisionError as e:  # noqa'
mutant limits-array-crashes $E 'except (OSError, ValueError, AttributeError, TypeError) as e:' 'except (OSError, ValueError) as e:'
mutant status-check-dropped $E 'for need in req["status_phrases"]:' 'for need in ():'
mutant date-check-dropped $E 'if DATE_RE.search(text):' 'if False:'
mutant stale-as-pass $E 'elif rc != 0:' 'elif rc not in (0, 1, 2):'
mutant stale-ignored $E 'if rc == 1:' 'if False:'
mutant empty-file-ok $E 'elif m["bytes"] == 0:' 'elif False:'
mutant absent-as-zero-bytes $E 'return {"status": "absent"}' 'return {"status": "present", "bytes": 0, "est_tokens": 0, "sha256": ""}'
mutant control-failure-ignored $E 'if not ctl_ok:' 'if False:'
printf '\n%s passed/killed, %s failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
