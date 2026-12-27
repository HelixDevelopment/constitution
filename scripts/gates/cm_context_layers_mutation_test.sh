#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
# cm_context_layers_mutation_test.sh — §1.1 paired mutation test for cm_context_layers.sh.
# Purpose : prove the wrapper maps the engine's verdicts correctly (PASS / FAIL / BLIND) on a real tree, a drifted
#           copy, an unreadable canon and a missing engine, and that each mapping can FAIL (wrapper mutants).
# Usage   : bash scripts/gates/cm_context_layers_mutation_test.sh
# Output  : one ok/FAIL line per case, one KILLED/SURVIVED line per mutant; exit 0 only when all pass.
# Side-effects: writes only inside a mktemp -d directory it removes at the end.
set -uo pipefail
G="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REAL="$(cd "$G/../.." && pwd)"
GATE="$G/cm_context_layers.sh"
export HELIX_TEST_MODE=1  # opens the (gate, override) seams listed in scripts/lib/gate_env_override.sh CM_GATE_TM_SEAMS; the engine/builder overrides below are ignored without it
T="$(mktemp -d)"; : "${T:?}"; trap 'chmod -R u+rwx "${T:?}" 2>/dev/null; rm -rf -- "${T:?}"' EXIT
pass=0; fail=0
want() { # name want-rc gate root [env...]
  local n="$1" w="$2" g="$3" r="$4"; shift 4
  env "$@" bash "$g" "$r" >"$T/o" 2>&1; local rc=$?
  if [ "$rc" = "$w" ]; then pass=$((pass+1)); printf 'ok   %-46s rc=%s | %s\n' "$n" "$rc" "$(tail -1 "$T/o")"; else fail=$((fail+1)); printf 'FAIL %-46s rc=%s want=%s\n' "$n" "$rc" "$w"; fi; }
# scratch roots: the canon and the data are links to the real files, the generated layers are private copies
mkroot() { local d="$T/$1"; mkdir -p "$d/progressive" "$d/config"
  ln -s "$REAL/Constitution.md" "$d/Constitution.md"; cp -r "$REAL/config/context" "$d/config/context"
  local f; for f in catalog.json rules_manifest.json index.md cards.json core.md; do cp "$REAL/progressive/$f" "$d/progressive/$f"; done
  cp -r "$REAL/progressive/rules" "$d/progressive/rules"; }
mkroot good; mkroot drift; mkroot nocard; mkroot nolimits
printf 'tampered\n' >> "$T/drift/progressive/index.md"
python3 -I - "$T/nocard/progressive/cards.json" <<'PY'
import sys
p=sys.argv[1]; L=open(p,encoding="utf-8").read().split("\n")
i=next(k for k,l in enumerate(L) if l.startswith('{"id"')); del L[i]
open(p,"w",encoding="utf-8").write("\n".join(L))
PY
rm "$T/nolimits/config/context/layer_limits.json"
mkdir -p "$T/nocanon/progressive" "$T/nocanon/config"; cp -r "$REAL/config/context" "$T/nocanon/config/context"
# the engine is reached through a shim under $T (the override is honoured only for a path under the temp root);
# the mutant copies below live at scripts/gates/ with the guard library beside them (scripts/lib/), so the wrapper
# under test runs the SAME override code as the shipped one (without the library the stub ignores every override and
# every mutant is vacuously killed -- review F1 of PR 155)
printf 'import runpy,sys\nsys.path.insert(0,"%s")\nsys.argv[0]="%s/build_layers.py"\nrunpy.run_path(sys.argv[0],run_name="__main__")\n' "$REAL/scripts/context" "$REAL/scripts/context" > "$T/engine_shim.py"
export CM_CONTEXT_LAYERS_ENGINE="$T/engine_shim.py"
want "untouched layers -> PASS" 0 "$GATE" "$T/good" X=1
want "edited index.md -> FAIL" 1 "$GATE" "$T/drift" X=1
want "a card removed -> FAIL" 1 "$GATE" "$T/nocard" X=1
want "limits file removed -> FAIL" 1 "$GATE" "$T/nolimits" X=1
want "canon missing -> BLIND (not checked is not clean)" 2 "$GATE" "$T/nocanon" X=1
want "engine missing -> BLIND" 2 "$GATE" "$T/good" CM_CONTEXT_LAYERS_ENGINE="$T/absent.py"
printf 'raise SystemExit(7)\n' > "$T/crash.py"
want "engine crash (exit 7) -> BLIND" 2 "$GATE" "$T/good" CM_CONTEXT_LAYERS_ENGINE="$T/crash.py"
# mutants of the wrapper
cases() { # gate-copy -> 0 when every discriminating case gives the shipped rc (unmutated behaviour), 1 otherwise
  local g="$1" bad=0 rc
  bash "$g" "$T/good" >/dev/null 2>&1; rc=$?; [ "$rc" = 0 ] || bad=1
  bash "$g" "$T/drift" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  bash "$g" "$T/nocanon" >/dev/null 2>&1; rc=$?; [ "$rc" = 2 ] || bad=1
  CM_CONTEXT_LAYERS_ENGINE="$T/crash.py" bash "$g" "$T/good" >/dev/null 2>&1; rc=$?; [ "$rc" = 2 ] || bad=1
  CM_CONTEXT_LAYERS_ENGINE="$T/absent.py" bash "$g" "$T/good" >/dev/null 2>&1; rc=$?; [ "$rc" = 2 ] || bad=1
  return "$bad"; }
mutant() { # name old new expect(killed|survived) -> applies the edit to a copy in the mutant layout, runs the cases
  local n="$1" exp="${4:-killed}"; mkdir -p "$T/m/$n/scripts/gates" "$T/m/$n/scripts/lib"
  cp "$REAL/scripts/lib/gate_env_override.sh" "$T/m/$n/scripts/lib/"; cp "$GATE" "$T/m/$n/scripts/gates/cm_context_layers.sh"
  python3 -I - "$T/m/$n/scripts/gates/cm_context_layers.sh" "$2" "$3" <<'PY' || { echo "BROKEN   $n"; fail=$((fail+1)); return; }
import sys
p,o,n=sys.argv[1:4]; s=open(p).read()
if s.count(o)!=1: sys.exit(3)
open(p,"w").write(s.replace(o,n))
PY
  local res=SURVIVED; cases "$T/m/$n/scripts/gates/cm_context_layers.sh" || res=KILLED
  if [ "$exp" = killed ] && [ "$res" = KILLED ]; then echo "KILLED   $n"
  elif [ "$exp" = survived ] && [ "$res" = SURVIVED ]; then echo "SURVIVED $n (expected: a comment-only edit changes no behaviour)"
  else echo "$res $n (expected $exp)"; fail=$((fail+1)); fi; }
# permanent controls: the unmutated copy in the mutant layout passes every case, a no-op edit survives
mutant control-unmutated 'set -uo pipefail' 'set -uo pipefail' survived
mutant control-comment-only '# See also:' '# See also (no-op edit):' survived
mutant fail-mapped-to-pass "1) printf 'VERDICT\\tFAIL\\n'; exit 1 ;;" "1) printf 'VERDICT\\tPASS\\n'; exit 0 ;;"
mutant blind-mapped-to-pass "*) printf 'VERDICT\\tBLIND\\n'; exit 2 ;;" "*) printf 'VERDICT\\tPASS\\n'; exit 0 ;;"
mutant blind-mapped-to-fail "*) printf 'VERDICT\\tBLIND\\n'; exit 2 ;;" "*) printf 'VERDICT\\tFAIL\\n'; exit 1 ;;"
mutant engine-check-dropped '[ -r "$ENGINE" ] || {' 'false || {'
mutant check-mode-dropped '"$ENGINE" --check --source' '"$ENGINE" --source'
mutant source-path-wrong '--source "$ROOT/Constitution.md"' '--source "$ROOT/Constitution.md.none"'
printf '\n%s passed/killed, %s failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
