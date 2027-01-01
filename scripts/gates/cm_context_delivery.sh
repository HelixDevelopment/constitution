#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
# cm_context_delivery.sh — CM-CONTEXT-DELIVERY (context-efficiency plan, WP4).
#
# Purpose : the named gate site of the context delivery hook. It asserts, on the tracked tree, that
#           (1) the hook tables agree with the router tables (context_hook.py --check-data: every action class has a
#               blocking row and blocks, agent types name real anchors, every must anchor has a rule file);
#           (2) the behaviour suite tests/context/hook_cases.py passes with 0 failed, in CM_CONTEXT_DELIVERY_RUNS runs
#               (default 3) whose output is byte-identical;
#           (3) two control needles (§11.4.273): a risky command with no rule read is blocked (exit 2, the instrument can
#               see) and a read-only command is allowed with no output (it does not block everything).
#           Verdicts: 0 PASS   1 FAIL   2 BLIND (hook, tables or suite unreadable or crashing: the hook was NOT checked).
# Usage   : cm_context_delivery.sh [PROJECT_ROOT]      (default: the repository root)
# Env     : CM_CONTEXT_DELIVERY_RUNS (default 3); CM_CONTEXT_DELIVERY_ENGINE overrides the hook path (needles and --check-data). Both are honoured only under HELIX_TEST_MODE=1 (engine path also only under the temp root); otherwise ignored with a note.
# Output  : the checks' reports, then one `VERDICT<TAB><word>` line.
# Side-effects: none outside a mktemp directory it removes (fake HOME and state directory; nothing real is read or written).
# See also: docs/scripts/cm_context_delivery.md, cm_context_delivery_mutation_test.sh, scripts/context/context_hook.py
set -uo pipefail
G="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="${1:-$(cd "$G/../.." && pwd)}"
_ge_lib="$G/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi
cm_gate_env_set ENGINE CM_CONTEXT_DELIVERY_ENGINE "$ROOT/scripts/context/context_hook.py" path
cm_gate_env_set RUNS CM_CONTEXT_DELIVERY_RUNS 3 value
blind() { echo "CM-CONTEXT-DELIVERY: $1" >&2; printf 'VERDICT\tBLIND\n'; exit 2; }
[ -r "$ENGINE" ] || blind "hook not readable: $ENGINE"
[ -r "$ROOT/tests/context/hook_cases.py" ] || blind "behaviour suite missing"
command -v python3 >/dev/null 2>&1 || blind "python3 not found"
T="$(mktemp -d)"; : "${T:?}"; trap 'rm -rf -- "${T:?}"' EXIT
export HOME="$T/home"; mkdir -p "$HOME"; export TMPDIR="$T"; export HELIX_CONTEXT_STATE_DIR="$T/state"
unset HELIX_CONSTITUTION_MODE HELIX_CONTEXT_WINDOW
bad=0
nice -n 15 python3 -I "$ENGINE" --root "$ROOT" --check-data; rc=$?
case "$rc" in 0) ;; 1) bad=1 ;; *) blind "hook tables unreadable (check-data rc=$rc)" ;; esac
prev=""
for n in $(seq 1 "$RUNS"); do
  HOOK_ROOT="$ROOT" nice -n 15 python3 -I "$ROOT/tests/context/hook_cases.py" > "$T/run$n.out" 2>&1; rc=$?
  last="$(tail -1 "$T/run$n.out")"
  case "$last" in *" passed, "*" failed") ;; *) blind "behaviour suite did not finish (rc=$rc, last line: $last)" ;; esac
  case "$last" in *" 0 failed") ;; *) bad=1; grep -E '^FAIL' "$T/run$n.out" | head -20 ;; esac
  if [ -n "$prev" ] && ! cmp -s "$T/run$prev.out" "$T/run$n.out"; then echo "CM-CONTEXT-DELIVERY: run $n output differs from run $prev (not deterministic)" >&2; bad=1; fi
  prev="$n"
done
echo "behaviour suite: $(tail -1 "$T/run1.out") x $RUNS run(s)"
ev() { printf '{"session_id":"gate-needle","hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"%s"}}' "$1" > "$T/n.json"
  nice -n 15 python3 -I "$ENGINE" PreToolUse --root "$ROOT" --state-dir "$T/state" < "$T/n.json" > "$T/n.out" 2> "$T/n.err"; echo $?; }
pos="$(ev 'git push github main')"
neg="$(ev 'ls -la')"
[ "$pos" = 2 ] || { echo "CM-CONTEXT-DELIVERY: positive control needle not blocked (rc=$pos): instrument blind" >&2; blind "positive needle failed"; }
if [ "$neg" != 0 ] || [ -s "$T/n.out" ]; then echo "CM-CONTEXT-DELIVERY: negative control needle was blocked or produced output (rc=$neg): blocks everything" >&2; bad=1; fi
if [ "$bad" = 0 ]; then printf 'VERDICT\tPASS\n'; exit 0; fi
printf 'VERDICT\tFAIL\n'; exit 1
