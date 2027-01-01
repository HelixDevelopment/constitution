#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
# cm_context_layers.sh — CM-CONTEXT-LAYERS-GENERATED (context-efficiency plan, WP1).
#
# Purpose : the named gate site of the generated delivery layers. The tracked progressive/index.md (L1),
#           progressive/cards.json (L2 cards), progressive/catalog.json, progressive/rules_manifest.json and
#           progressive/rules/*.md must be exactly what scripts/context/build_layers.py generates from
#           Constitution.md and config/context/group_triggers.json, every anchor must have a card, every id must
#           appear literally in one L1 row, and the sizes must be inside their budgets and the derived
#           config/context/layer_limits.json. The measuring engine is build_layers.py --check (one
#           implementation, §11.4.227); this wrapper adds the verdict mapping the gate ledger and the sweep read:
#             0 PASS   1 FAIL (drift, an anchor without a card, a budget breach, a stale limits file)
#             2 BLIND  (canon or an input unreadable, the engine missing or crashed: the layers were NOT checked)
# Usage   : cm_context_layers.sh [PROJECT_ROOT]      (default: the repository root)
# Env     : CM_CONTEXT_LAYERS_ENGINE overrides the engine path (the paired test uses it).
# Output  : the engine's report, then one `VERDICT<TAB><word>` line.
# Side-effects: none (the engine's --check writes only to a temporary directory it removes).
# See also: docs/scripts/cm_context_layers.md, cm_context_layers_mutation_test.sh, scripts/context/build_layers.py
set -uo pipefail
G="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
_ge_lib="$G/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi
cm_gate_env_set ENGINE CM_CONTEXT_LAYERS_ENGINE "$G/../context/build_layers.py" path
ROOT="${1:-$(cd "$G/../.." && pwd)}"
[ -r "$ENGINE" ] || { echo "CM-CONTEXT-LAYERS-GENERATED: engine not readable: $ENGINE" >&2; printf 'VERDICT\tBLIND\n'; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "CM-CONTEXT-LAYERS-GENERATED: python3 not found" >&2; printf 'VERDICT\tBLIND\n'; exit 2; }
nice -n 15 python3 -I "$ENGINE" --check --source "$ROOT/Constitution.md" --out "$ROOT/progressive" --config "$ROOT/config/context"; rc=$?
case "$rc" in
  0) printf 'VERDICT\tPASS\n'; exit 0 ;;
  1) printf 'VERDICT\tFAIL\n'; exit 1 ;;
  *) printf 'VERDICT\tBLIND\n'; exit 2 ;;
esac
