#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
# cm_skill_surface_budget.sh — CM-SKILL-SURFACE-BUDGET (§11.4.272(F)).
#
# Purpose : the named gate site of the skill-surface budget. The measuring engine is
#           scripts/skill_activation/skill_budget_gate.sh (one implementation, §11.4.227); this
#           wrapper adds the verdict mapping the gate ledger and the sweep read:
#             0 PASS  1 FAIL (budget exceeded)  2 BLIND (cannot read / counter failed its needle)
#             3 SKIP  (the project has no .claude/skills at all: nothing is wired, so there is no
#                      surface to budget; NEVER a PASS)
#           With HELIX_SKILL_SURFACE_REQUIRED=1 the absent directory is BLIND (2) instead of SKIP.
# Usage   : cm_skill_surface_budget.sh [PROJECT_ROOT]      (default: the repository root)
# Env     : HELIX_SKILL_BUDGET_NAME_BYTES, HELIX_SKILL_BUDGET_DESC_BYTES, HELIX_SKILL_SURFACE_REQUIRED
# Output  : the engine's report, then one `VERDICT<TAB><word>` line.
# Side-effects: none beyond the engine's own scratch directory.
# See also: docs/scripts/cm_skill_surface_budget.md, cm_skill_surface_budget_mutation_test.sh
set -uo pipefail
G="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
_ge_lib="$G/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi
cm_gate_env_set ENGINE CM_SKILL_SURFACE_ENGINE "$G/../skill_activation/skill_budget_gate.sh" path
ROOT="${1:-$(cd "$G/../.." && pwd)}"
[ -r "$ENGINE" ] || { echo "CM-SKILL-SURFACE-BUDGET: engine not readable: $ENGINE" >&2; printf 'VERDICT\tBLIND\n'; exit 2; }
if [ -d "$ROOT" ] && [ -e "$ROOT/.claude" ] && { [ ! -r "$ROOT/.claude" ] || [ ! -x "$ROOT/.claude" ]; }; then
  echo "CM-SKILL-SURFACE-BUDGET: cannot search $ROOT/.claude — the skill surface cannot be seen (BLIND, not SKIP)" >&2
  printf 'VERDICT\tBLIND\n'; exit 2
fi
if [ -d "$ROOT" ] && [ ! -e "$ROOT/.claude/skills" ] && [ ! -L "$ROOT/.claude/skills" ] && [ "${HELIX_SKILL_SURFACE_REQUIRED:-0}" != "1" ]; then
  echo "CM-SKILL-SURFACE-BUDGET: no $ROOT/.claude/skills — no project skill surface is wired, nothing to budget (SKIP, not PASS)"
  printf 'VERDICT\tSKIP\n'; exit 3
fi
bash "$ENGINE" "$ROOT"; rc=$?
case "$rc" in
  0) printf 'VERDICT\tPASS\n'; exit 0 ;;
  1) printf 'VERDICT\tFAIL\n'; exit 1 ;;
  *) printf 'VERDICT\tBLIND\n'; exit 2 ;;
esac
