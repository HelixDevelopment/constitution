#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
# cm_skill_surface_budget_mutation_test.sh — §1.1 paired mutation test for cm_skill_surface_budget.sh.
# Purpose : prove the wrapper maps the engine's verdicts correctly and that each mapping can FAIL.
# Usage   : bash scripts/gates/cm_skill_surface_budget_mutation_test.sh
# Output  : one ok/FAIL line per case, one KILLED/SURVIVED line per mutant; exit 0 only when all pass.
# Side-effects: writes only inside a mktemp -d directory it removes at the end.
set -uo pipefail
G="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REAL="$(cd "$G/../.." && pwd)"
GATE="$G/cm_skill_surface_budget.sh"
export HELIX_TEST_MODE=1  # opens the (gate, override) seams listed in scripts/lib/gate_env_override.sh CM_GATE_TM_SEAMS; the engine/builder overrides below are ignored without it
T="$(mktemp -d)"; : "${T:?}"; trap 'chmod -R u+rwx "${T:?}" 2>/dev/null; rm -rf -- "${T:?}"' EXIT
pass=0; fail=0
want() { # name want-rc gate root [env...]
  local n="$1" w="$2" g="$3" r="$4"; shift 4
  env "$@" bash "$g" "$r" >"$T/o" 2>&1; local rc=$?
  if [ "$rc" = "$w" ]; then pass=$((pass+1)); printf 'ok   %-44s rc=%s | %s\n' "$n" "$rc" "$(tail -1 "$T/o")"; else fail=$((fail+1)); printf 'FAIL %-44s rc=%s want=%s\n' "$n" "$rc" "$w"; fi; }
mk() { mkdir -p "$1/.claude/skills"; for s in a b c; do mkdir -p "$1/.claude/skills/$s"; printf -- '---\nname: %s\ndescription: d\n---\n' "$s" > "$1/.claude/skills/$s/SKILL.md"; done; }
mk "$T/good"; mkdir -p "$T/none"; mk "$T/over"
# the engine is reached through a shim under $T (the override is honoured only for a path under the temp root); the
# mutant copies below sit at scripts/gates/ with the guard library beside them, so the wrapper runs the SAME override
# code as the shipped one (review F1 of PR 155: without the library every mutant was vacuously killed)
printf '#!/usr/bin/env bash\nexec bash "%s/scripts/skill_activation/skill_budget_gate.sh" "$@"\n' "$REAL" > "$T/engine_shim.sh"
export CM_SKILL_SURFACE_ENGINE="$T/engine_shim.sh"
want "3 skills within budget -> PASS" 0 "$GATE" "$T/good" X=1
want "budget exceeded -> FAIL" 1 "$GATE" "$T/over" HELIX_SKILL_BUDGET_NAME_BYTES=1
want "no .claude/skills -> SKIP (never PASS)" 3 "$GATE" "$T/none" X=1
want "no .claude/skills, required -> BLIND" 2 "$GATE" "$T/none" HELIX_SKILL_SURFACE_REQUIRED=1
printf 'x' > "$T/filepath.f"; mkdir -p "$T/isfile/.claude"; : > "$T/isfile/.claude/skills"
want "skills path is a file -> BLIND" 2 "$GATE" "$T/isfile" X=1
if [ "$(id -u)" != 0 ]; then
  mkdir -p "$T/noaccess/.claude/skills"; chmod 000 "$T/noaccess/.claude"
  want "unsearchable .claude -> BLIND (cannot see is not absent)" 2 "$GATE" "$T/noaccess" X=1
fi
want "engine missing -> BLIND" 2 "$GATE" "$T/good" CM_SKILL_SURFACE_ENGINE="$T/absent.sh"
# mutants of the wrapper
cases() { # gate-copy -> 0 when every discriminating case gives the shipped rc (unmutated behaviour), 1 otherwise
  local g="$1" bad=0 rc
  env HELIX_SKILL_BUDGET_NAME_BYTES=1 bash "$g" "$T/over" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  bash "$g" "$T/none" >/dev/null 2>&1; rc=$?; [ "$rc" = 3 ] || bad=1
  env HELIX_SKILL_SURFACE_REQUIRED=1 bash "$g" "$T/none" >/dev/null 2>&1; rc=$?; [ "$rc" = 2 ] || bad=1
  bash "$g" "$T/isfile" >/dev/null 2>&1; rc=$?; [ "$rc" = 2 ] || bad=1
  if [ "$(id -u)" != 0 ]; then bash "$g" "$T/noaccess" >/dev/null 2>&1; rc=$?; [ "$rc" = 2 ] || bad=1; fi
  env CM_SKILL_SURFACE_ENGINE="$T/absent.sh" bash "$g" "$T/good" >/dev/null 2>&1; rc=$?; [ "$rc" = 2 ] || bad=1
  return "$bad"; }
mutant() { # name old new [killed|survived] -> applies the edit to a copy in the mutant layout, runs the cases
  local n="$1" exp="${4:-killed}"; mkdir -p "$T/m/$n/scripts/gates" "$T/m/$n/scripts/lib"
  cp "$REAL/scripts/lib/gate_env_override.sh" "$T/m/$n/scripts/lib/"; cp "$GATE" "$T/m/$n/scripts/gates/cm_skill_surface_budget.sh"
  python3 -I - "$T/m/$n/scripts/gates/cm_skill_surface_budget.sh" "$2" "$3" <<'PY' || { echo "BROKEN   $n"; fail=$((fail+1)); return; }
import sys
p,o,n=sys.argv[1:4]; s=open(p).read()
if s.count(o)!=1: sys.exit(3)
open(p,"w").write(s.replace(o,n))
PY
  local res=SURVIVED; cases "$T/m/$n/scripts/gates/cm_skill_surface_budget.sh" || res=KILLED
  if [ "$exp" = killed ] && [ "$res" = KILLED ]; then echo "KILLED   $n"
  elif [ "$exp" = survived ] && [ "$res" = SURVIVED ]; then echo "SURVIVED $n (expected: a comment-only edit changes no behaviour)"
  else echo "$res $n (expected $exp)"; fail=$((fail+1)); fi; }
# permanent controls: the unmutated copy in the mutant layout passes every case, a no-op edit survives
mutant control-unmutated 'set -uo pipefail' 'set -uo pipefail' survived
mutant control-comment-only '# See also:' '# See also (no-op edit):' survived
mutant fail-mapped-to-pass "1) printf 'VERDICT\\tFAIL\\n'; exit 1 ;;" "1) printf 'VERDICT\\tPASS\\n'; exit 0 ;;"
mutant absent-dir-is-pass "printf 'VERDICT\\tSKIP\\n'; exit 3" "printf 'VERDICT\\tPASS\\n'; exit 0"
mutant required-flag-ignored '[ "${HELIX_SKILL_SURFACE_REQUIRED:-0}" != "1" ]' 'true'
mutant unsearchable-claude-treated-as-absent '[ ! -r "$ROOT/.claude" ] || [ ! -x "$ROOT/.claude" ]' 'false'
mutant blind-mapped-to-pass "*) printf 'VERDICT\\tBLIND\\n'; exit 2 ;;" "*) printf 'VERDICT\\tPASS\\n'; exit 0 ;;"
printf '\n%s passed/killed, %s failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
