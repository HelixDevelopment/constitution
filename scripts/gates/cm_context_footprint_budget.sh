#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
# cm_context_footprint_budget.sh — CM-CONTEXT-FOOTPRINT-BUDGET (context-efficiency plan, WP2; retires OWED-GATE-144 for the generated layers).
#
# Purpose : the GENERATED always-loaded layers (L0 core, L1 index, cards) have declared, mechanically enforced byte
#           budgets and a measuring instrument that is control-needled (section 11.4.141 M2, section 11.4.273). The
#           measurement (bytes and a bytes/4 token proxy per layer and per carrier form) is machine-written to a JSON
#           file. The gate FAILs when L0, L1, the core form (L0 + L1) or the cards form is over its limit, when a rule
#           named in the independent oracle config/context/core_required.json has no line in core.md or no longer says
#           its required phrases, when core.md holds a date or host path, or when a layer is stale versus canon, and is
#           BLIND (never a pass) when the measurement cannot be taken or the instrument crashes. NOT judged: the four
#           root carriers. They are measured and printed only; a per-carrier ceiling and a FAIL on a missing carrier
#           (the carrier half of M2) are owed as CM-CONTEXT-CARRIER-FOOTPRINT-CEILING (OWED-GATE-213) until WP9.
#           One engine: scripts/context/footprint.py.
#             0 PASS   1 FAIL   2 BLIND
# Usage   : cm_context_footprint_budget.sh [PROJECT_ROOT] [--out FILE]
# Env     : CM_CONTEXT_FOOTPRINT_ENGINE overrides the engine path; CM_CONTEXT_FOOTPRINT_BUILDER the builder path
#           (the paired test uses both).
# Output  : the engine's report, then one `VERDICT<TAB><word>` line.
# Side-effects: writes --out only; none otherwise.
# See also: docs/scripts/cm_context_footprint_budget.md, cm_context_footprint_budget_mutation_test.sh, scripts/context/footprint.py
set -uo pipefail
G="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
_ge_lib="$G/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi
cm_gate_env_set ENGINE CM_CONTEXT_FOOTPRINT_ENGINE "$G/../context/footprint.py" path
cm_gate_env_set BUILDER CM_CONTEXT_FOOTPRINT_BUILDER "" path --trusted "$(readlink -m "$G/../context/build_layers.py")"
ROOT="$(cd "$G/../.." && pwd)"; OUT=""
while [ $# -gt 0 ]; do
  case "$1" in
    --out) OUT="${2:-}"; shift 2 || { printf 'VERDICT\tBLIND\n'; exit 2; } ;;
    *) ROOT="$1"; shift ;;
  esac
done
[ -r "$ENGINE" ] || { echo "CM-CONTEXT-FOOTPRINT-BUDGET: engine not readable: $ENGINE" >&2; printf 'VERDICT\tBLIND\n'; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "CM-CONTEXT-FOOTPRINT-BUDGET: python3 not found" >&2; printf 'VERDICT\tBLIND\n'; exit 2; }
args=(--root "$ROOT"); [ -n "$OUT" ] && args+=(--out "$OUT")
[ -n "${BUILDER:-}" ] && args+=(--builder "$BUILDER")
nice -n 15 python3 -I "$ENGINE" "${args[@]}"; rc=$?
case "$rc" in
  0) printf 'VERDICT\tPASS\n'; exit 0 ;;
  1) printf 'VERDICT\tFAIL\n'; exit 1 ;;
  *) printf 'VERDICT\tBLIND\n'; exit 2 ;;
esac
