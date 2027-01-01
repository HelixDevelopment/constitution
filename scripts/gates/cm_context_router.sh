#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
# cm_context_router.sh — CM-CONTEXT-ROUTER-SHADOW (context-efficiency plan, WP3).
#
# Purpose : the named gate site of the shadow router. It asserts, on the tracked tree, that
#           (1) the router tables are valid (router.py --check-data: every id is an anchor, at most 4 must ids and
#               80,000 B per class, budget tiers sane);
#           (2) every golden fixture (tests/context/golden and golden_independent, at least 40 in all) is met: zero
#               missing labelled anchors, nothing forbidden, class and blocking expectations, three byte-identical runs;
#           (3) two control needles (§11.4.273): a known trigger selects its anchor (the instrument can see) and a
#               fabricated word selects nothing (it does not match everything); a null is never read without them.
#           Verdicts: 0 PASS   1 FAIL   2 BLIND (router, tables or fixtures unreadable: the router was NOT checked).
# Usage   : cm_context_router.sh [PROJECT_ROOT]      (default: the repository root)
# Env     : CM_CONTEXT_ROUTER_RUNS (default 3) runs per fixture; CM_CONTEXT_ROUTER_ENGINE overrides the router path. Both are honoured only under HELIX_TEST_MODE=1 (engine path also only under the temp root); otherwise ignored with a note.
# Output  : the checks' reports, then one `VERDICT<TAB><word>` line.
# Side-effects: none outside a mktemp directory it removes (fake HOME so the shadow log never touches the real one).
# See also: docs/scripts/cm_context_router.md, cm_context_router_mutation_test.sh, scripts/context/router.py
set -uo pipefail
G="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="${1:-$(cd "$G/../.." && pwd)}"
_ge_lib="$G/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi
cm_gate_env_set ENGINE CM_CONTEXT_ROUTER_ENGINE "$ROOT/scripts/context/router.py" path
cm_gate_env_set RUNS CM_CONTEXT_ROUTER_RUNS 3 value
blind() { echo "CM-CONTEXT-ROUTER-SHADOW: $1" >&2; printf 'VERDICT\tBLIND\n'; exit 2; }
[ -r "$ENGINE" ] || blind "router not readable: $ENGINE"
[ -r "$ROOT/tests/context/router_golden.py" ] || blind "golden runner missing"
command -v python3 >/dev/null 2>&1 || blind "python3 not found"
T="$(mktemp -d)"; : "${T:?}"; trap 'rm -rf -- "${T:?}"' EXIT
export HOME="$T/home"; mkdir -p "$HOME"
bad=0
nice -n 15 python3 -I "$ENGINE" --root "$ROOT" --check-data; rc=$?
case "$rc" in 0) ;; 1) bad=1 ;; *) blind "router tables unreadable (check-data rc=$rc)" ;; esac
total=0
for d in golden golden_independent; do
  [ -d "$ROOT/tests/context/$d" ] || blind "fixture directory missing: $d"
  n=$(ls "$ROOT/tests/context/$d"/*.json 2>/dev/null | wc -l); total=$((total+n))
  nice -n 15 python3 -I "$ROOT/tests/context/router_golden.py" --root "$ROOT" --router "$ENGINE" --runs "$RUNS" --fixtures "$ROOT/tests/context/$d" > "$T/$d.out" 2>&1; rc=$?
  grep -E '^(FAIL|SUMMARY)' "$T/$d.out"
  case "$rc" in 0) ;; 1) bad=1 ;; *) blind "golden runner could not run ($d, rc=$rc)" ;; esac
done
[ "$total" -ge 40 ] || { echo "CM-CONTEXT-ROUTER-SHADOW: only $total golden fixtures (need 40)" >&2; bad=1; }
needle() { printf '{"prompt":"%s"}' "$1" > "$T/n.json"; nice -n 15 python3 -I "$ENGINE" --root "$ROOT" --event UserPromptSubmit --payload "$T/n.json" --shadow-log "$T/s.jsonl" 2>/dev/null; }
pos="$(needle 'git push to the upstream' | python3 -I -c 'import json,sys;d=json.load(sys.stdin);print("11.4.113" in d["should"]+d["pending"])' 2>/dev/null)"
neg="$(needle 'zzqxv wibblefrotz' | python3 -I -c 'import json,sys;d=json.load(sys.stdin);print(len(d["should"])+len(d["pending"]))' 2>/dev/null)"
[ "$pos" = True ] || { echo "CM-CONTEXT-ROUTER-SHADOW: positive control needle not found (instrument blind)" >&2; blind "positive needle failed"; }
[ "$neg" = 0 ] || { echo "CM-CONTEXT-ROUTER-SHADOW: negative control needle selected something (matches everything)" >&2; bad=1; }
if [ "$bad" = 0 ]; then printf 'VERDICT\tPASS\n'; exit 0; fi
printf 'VERDICT\tFAIL\n'; exit 1
