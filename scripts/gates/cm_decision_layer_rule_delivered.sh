#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
# cm_decision_layer_rule_delivered.sh — CM-DECISION-LAYER-RULE-DELIVERED (Jev regression audit, scope C).
#
# Purpose : the decision-layer rules (§11.4.279-286, 291) must reach an agent through the text it LOADS, not only through
#           the full carrier that the covenant gates read. Two checks on the delivery data of the repository:
#             (1) the always-loaded L0 core (progressive/core.md) holds a rule line for §11.4.284 that names the decision
#                 model, points to §11.4.279 and §11.4.285 and keeps the escalation verb; every root carrier that is
#                 already flipped (holds `HELIX-CTX ACTIVE`) must hold the same line, an unflipped one is not checked;
#             (2) the shadow router, run on probe prompts and a probe path of a Jev edit, selects the anchors that
#                 the audit found missing (§11.4.285, §11.4.284, §11.4.291, and §11.4.279 for the path), in `must` or
#                 `should` (the text a hook would inject; `pending` is not delivered).
#           A control needle (a rule line known to be present in the core) proves the core reader sees before an absent
#           rule is reported (§11.4.273). Exit 0 PASS / 1 FAIL / 2 BLIND (core or router unreadable, needle not found,
#           router crashed: the delivery was NOT checked).
# Usage   : cm_decision_layer_rule_delivered.sh [PROJECT_ROOT]      (default: the repository root)
# Output  : one line per failed check, then one `VERDICT<TAB><word>` line.
# Side-effects: a mktemp -d directory it removes; the router runs with --shadow-log inside it; no network, no writes elsewhere.
# See also: docs/scripts/cm_decision_layer_rule_delivered.md, cm_decision_layer_rule_delivered_mutation_test.sh, scripts/context/router.py
set -uo pipefail
G="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="${1:-$(cd "$G/../.." && pwd)}"
CORE="$ROOT/progressive/core.md"; ROUTER="$ROOT/scripts/context/router.py"
N=CM-DECISION-LAYER-RULE-DELIVERED
blind() { echo "$N: $1" >&2; printf 'VERDICT\tBLIND\n'; exit 2; }
[ -r "$CORE" ] || { echo "$N: core not readable: $CORE" >&2; printf 'VERDICT\tBLIND\n'; exit 2; }
[ -r "$ROUTER" ] || { echo "$N: router not readable: $ROUTER" >&2; printf 'VERDICT\tBLIND\n'; exit 2; }
command -v python3 >/dev/null 2>&1 || blind "python3 not found"
# control needle: a rule line that must be in the core (the force-push rule); not found means the reader is blind
NEEDLE_OK=0
grep -q '(§11.4.113)' "$CORE" && NEEDLE_OK=1
[ "$NEEDLE_OK" = 1 ] || blind "control needle (§11.4.113 rule line) not found in the core: the core reader is blind, absence of the Jev rule proves nothing"
rule_line() { grep -F '(§11.4.284)' "$1" | head -1; }
rule_ok() { # file -> 0 when its §11.4.284 line names the decision model, both pointers and the escalation verb
  local ln; ln="$(rule_line "$1")"; [ -n "$ln" ] || return 1
  printf '%s' "$ln" | grep -qF 'decision model' || return 1
  printf '%s' "$ln" | grep -qF '§11.4.279' || return 1
  printf '%s' "$ln" | grep -qF '§11.4.285' || return 1
  printf '%s' "$ln" | grep -qF 'escalates' || return 1
  return 0; }
L0_OK=0
rule_ok "$CORE" && L0_OK=1
[ "$L0_OK" = 1 ] || echo "$N: the always-loaded core has no complete §11.4.284 rule line (decision model, §11.4.279, §11.4.285, escalates)" >&2
# carriers: a flipped root carrier (it holds the core status check) must carry the same line; an unflipped one is not checked
for c in CLAUDE.md AGENTS.md GEMINI.md QWEN.md; do
  [ -r "$ROOT/$c" ] || continue
  grep -qF 'HELIX-CTX ACTIVE' "$ROOT/$c" || continue
  rule_ok "$ROOT/$c" || { echo "$N: flipped carrier $c has no complete §11.4.284 rule line" >&2; L0_OK=0; }
done
T="$(mktemp -d)"; : "${T:?}"; trap 'rm -rf -- "${T:?}"' EXIT
ROUTED_BAD=0
probe() { # label expected-id payload-json
  printf '%s' "$3" > "$T/pl.json"
  nice -n 15 python3 -I "$ROUTER" --root "$ROOT" --event "$4" --payload "$T/pl.json" --agent t --window unknown --shadow-log "$T/shadow.jsonl" > "$T/out" 2>"$T/err" \
    || blind "router failed on probe '$1' (rc $?): $(head -c 200 "$T/err")"
  python3 -I -c 'import json,sys;d=json.load(open(sys.argv[1]));sys.exit(0 if sys.argv[2] in d["must"]+d["should"] else 1)' "$T/out" "$2" 2>/dev/null \
    || { echo "$N: probe '$1' does not deliver $2 (must+should)" >&2; ROUTED_BAD=$((ROUTED_BAD+1)); }
}
probe "recalibrate thresholds" 11.4.285 '{"prompt":"Recalibrate the Jev decision model thresholds"}' UserPromptSubmit
probe "typed decision" 11.4.284 '{"prompt":"Route this typed decision through TypeSafe Jev before using an LLM"}' UserPromptSubmit
probe "llmctl placement" 11.4.291 '{"prompt":"Update the llmctl decision model placement"}' UserPromptSubmit
probe "edit of a Jev script" 11.4.279 '{"tool_name":"Edit","tool_input":{"file_path":"/home/u/proj/scripts/jev/jev-gate.sh"}}' PreToolUse
if [ "$L0_OK" != 1 ] || [ "$ROUTED_BAD" != 0 ]; then printf 'VERDICT\tFAIL\n'; exit 1; fi
printf 'VERDICT\tPASS\n'; exit 0
