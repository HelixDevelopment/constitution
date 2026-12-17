#!/usr/bin/env bash
# =============================================================================
# test_guard_agent_type_label.sh — hermetic tests for the §11.4.182 / §11.4.231(F)
#   AGENT-TYPE check added to scripts/hooks/guard-track-branch-label.sh.
#
# Purpose : when GENERATED label agent types (T<N>-<branch>-<model>-<effort>)
#   exist for the dispatch label's track, a dispatch with subagent_type empty or
#   `general-purpose` draws a WARN (exit 0, AGENT_TYPE_LABEL_ENFORCE unset) or a
#   BLOCK (exit 2, AGENT_TYPE_LABEL_ENFORCE=1). Specialist / plugin types and
#   label types are never touched; an explicit audited bypass exists.
# Usage   : bash scripts/hooks/test_guard_agent_type_label.sh
# Side-effects: temp dir under ${TMPDIR:-/tmp}, removed on exit.
# Cross-refs: §11.4.182, §11.4.231(F), §11.4.201 (golden-FALSE cases),
#   test_guard_track_branch_label.sh (the pre-existing 38-case suite stays green).
# =============================================================================
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
HOOK="$HERE/guard-track-branch-label.sh"
GEN="$HERE/../multitrack/gen_agent_label_defs.sh"
W="$(mktemp -d "${TMPDIR:-/tmp}/guard_agent_type_test.XXXXXX")"
trap 'rm -rf "${W:?}"' EXIT
PASS=0; FAIL=0
ok()  { printf '  PASS  %s\n' "$1"; PASS=$((PASS+1)); }
bad() { printf '  FAIL  %s%s\n' "$1" "${2:+ — $2}"; FAIL=$((FAIL+1)); }

LIVE_CFG="/nonexistent/.claude-hooktest"
# CON-618: pin the shipped DEFAULT type-name shape (model segment present) so the fixtures are
# deterministic; the MODEL-LESS shape is exercised explicitly in U23.
unset AGENT_LABEL_MODEL_NAMES
PROJ="$W/proj"; mkdir -p "$PROJ/.claude/agents"
bash "$GEN" --track 1 --branch main --out-dir "$PROJ/.claude/agents" >/dev/null
PROJ2="$W/proj2"; mkdir -p "$PROJ2/.claude/agents"      # generated types for T2 only
bash "$GEN" --track 2 --branch feature/x --out-dir "$PROJ2/.claude/agents" >/dev/null
PROJ0="$W/proj0"; mkdir -p "$PROJ0/.claude/agents"      # none
PROJH="$W/projh"; mkdir -p "$PROJH/.claude/agents"      # hand-made T1 type only
printf -- '---\nname: T1-main-sonnet-medium\ndescription: "hand"\nmodel: sonnet\neffort: medium\ncolor: blue\n---\nH\n' >"$PROJH/.claude/agents/T1-main-sonnet-medium.md"

payload() { # tool desc subagent_type
  if [ -n "${3:-}" ]; then
    printf '{"tool_name":"%s","tool_input":{"description":"%s","subagent_type":"%s","prompt":"p"}}' "$1" "$2" "$3"
  else
    printf '{"tool_name":"%s","tool_input":{"description":"%s","prompt":"p"}}' "$1" "$2"
  fi
}
# run <name> <want-exit> <want-warn:yes|no> <project-dir> <enforce:0|1> <payload> [extra env KEY=VAL...]
run_case() {
  local name="$1" want="$2" warn="$3" dir="$4" enf="$5" pl="$6"; shift 6
  local out err got hasw=no
  out="$W/o.$$"; err="$W/e.$$"
  if [ "$enf" = 1 ]; then
    printf '%s' "$pl" | env "$@" CLAUDE_PROJECT_DIR="$dir" CLAUDE_CONFIG_DIR="$LIVE_CFG" AGENT_TYPE_LABEL_ENFORCE=1 bash "$HOOK" >"$out" 2>"$err"; got=$?
  else
    printf '%s' "$pl" | env "$@" -u AGENT_TYPE_LABEL_ENFORCE CLAUDE_PROJECT_DIR="$dir" CLAUDE_CONFIG_DIR="$LIVE_CFG" bash "$HOOK" >"$out" 2>"$err"; got=$?
  fi
  grep -qi 'agent type\|agent-type' "$out" "$err" && hasw=yes
  if [ "$got" = "$want" ] && [ "$hasw" = "$warn" ]; then ok "$name"; else bad "$name" "exit $got (want $want), warn=$hasw (want $warn)"; fi
}
L="(T1/main - hooktest - opus - high) ATM-1 task"
GP="$(payload Agent "$L" general-purpose)"

echo "guard-track-branch-label.sh AGENT-TYPE check test suite"
run_case "U01 general-purpose + T1 types exist -> WARN, allow"         0 yes "$PROJ" 0 "$GP"
run_case "U02 same + ENFORCE=1 -> BLOCK"                               2 yes "$PROJ" 1 "$GP"
run_case "U03 subagent_type absent -> WARN, allow"                     0 yes "$PROJ" 0 "$(payload Agent "$L")"
run_case "U03b subagent_type absent + ENFORCE -> BLOCK"                2 yes "$PROJ" 1 "$(payload Agent "$L")"
run_case "U04 label type T1-main-sonnet-medium -> silent allow"        0 no  "$PROJ" 1 "$(payload Agent "$L" T1-main-sonnet-medium)"
run_case "U05a specialist Explore -> never touched (enforce)"          0 no  "$PROJ" 1 "$(payload Agent "$L" Explore)"
run_case "U05b plugin specialist -> never touched (enforce)"           0 no  "$PROJ" 1 "$(payload Agent "$L" plugin-dev:agent-creator)"
run_case "U05c Plan -> never touched (enforce)"                        0 no  "$PROJ" 1 "$(payload Agent "$L" Plan)"
run_case "U06 no generated types at all -> silent allow (enforce)"     0 no  "$PROJ0" 1 "$GP"
run_case "U07 types only for T2, dispatch is T1 -> silent (enforce)"   0 no  "$PROJ2" 1 "$GP"
run_case "U07b dispatch T2 with T2 types -> WARN"                      0 yes "$PROJ2" 0 "$(payload Agent "(T2/feature/x - hooktest - sonnet - low) SPK-1 t" general-purpose)"
run_case "U10 hand-made (unmarked) T1 type does not count (enforce)"   0 no  "$PROJH" 1 "$GP"
run_case "U11 type track T2 but label T1 -> WARN"                      0 yes "$PROJ" 0 "$(payload Agent "$L" T2-feature-x-sonnet-low)"
run_case "U11b same + ENFORCE -> BLOCK"                                2 yes "$PROJ" 1 "$(payload Agent "$L" T2-feature-x-sonnet-low)"
run_case "U12 non-agent tool Bash -> untouched"                        0 no  "$PROJ" 1 '{"tool_name":"Bash","tool_input":{"command":"ls"}}'
run_case "U13 TaskCreate has no subagent_type notion -> silent"        0 no  "$PROJ" 1 "$(payload TaskCreate "$L")"
run_case "U13b Task tool general-purpose -> WARN"                      0 yes "$PROJ" 0 "$(payload Task "$L" general-purpose)"
run_case "U09 invalid label still BLOCKS first (format)"               2 no  "$PROJ" 0 "$(payload Agent 'no label here' T1-main-sonnet-medium)"
run_case "U14 honest '?' track label -> type check skipped"            0 no  "$PROJ" 1 "$(payload Agent '(T?/main - hooktest) x' general-purpose)"
# bypass: audited
out="$(printf '%s' "$GP" | env CLAUDE_PROJECT_DIR="$PROJ" CLAUDE_CONFIG_DIR="$LIVE_CFG" AGENT_TYPE_LABEL_ENFORCE=1 AGENT_TYPE_LABEL_BYPASS="plugin skill needs general-purpose" bash "$HOOK" 2>&1 >/dev/null)"; got=$?
[ "$got" = 0 ] && ok "U08a ENFORCE + audited bypass -> allow" || bad "U08a ENFORCE + audited bypass -> allow" "exit $got"
printf '%s' "$out" | grep -q 'plugin skill needs general-purpose' && ok "U08b bypass reason is audited to stderr" || bad "U08b bypass reason is audited to stderr"
printf '%s' "$GP" | env CLAUDE_PROJECT_DIR="$PROJ" CLAUDE_CONFIG_DIR="$LIVE_CFG" AGENT_TYPE_LABEL_ENFORCE=1 AGENT_TYPE_LABEL_BYPASS="" bash "$HOOK" >/dev/null 2>&1; got=$?
[ "$got" = 2 ] && ok "U08c EMPTY bypass reason does not bypass" || bad "U08c EMPTY bypass reason does not bypass" "exit $got"
# warn payload structure: additionalContext JSON on stdout (non-blocking surfacing)
printf '%s' "$GP" | env -u AGENT_TYPE_LABEL_ENFORCE CLAUDE_PROJECT_DIR="$PROJ" CLAUDE_CONFIG_DIR="$LIVE_CFG" bash "$HOOK" >"$W/js" 2>/dev/null
if python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); assert d["hookSpecificOutput"]["hookEventName"]=="PreToolUse"; assert "T1-main-" in d["hookSpecificOutput"]["additionalContext"]' "$W/js" 2>/dev/null; then ok "U15 WARN emits valid additionalContext JSON naming the T1 types"; else bad "U15 WARN emits valid additionalContext JSON" "$(head -c 200 "$W/js")"; fi
# without jq the fallback JSON field extraction must still see subagent_type
if command -v jq >/dev/null 2>&1; then
  mkdir -p "$W/nojq"; for t in bash cat env awk sed grep tr cut head tail basename dirname pwd git ls sort printf python3 sha256sum cmp mktemp rm; do p="$(command -v $t)"; [ -n "$p" ] && ln -sf "$p" "$W/nojq/$t"; done
  printf '%s' "$GP" | env -i PATH="$W/nojq" HOME="$W" CLAUDE_PROJECT_DIR="$PROJ" CLAUDE_CONFIG_DIR="$LIVE_CFG" AGENT_TYPE_LABEL_ENFORCE=1 "$W/nojq/bash" "$HOOK" >/dev/null 2>&1; got=$?
  [ "$got" = 2 ] && ok "U16 no-jq fallback still blocks general-purpose under ENFORCE" || bad "U16 no-jq fallback still blocks general-purpose under ENFORCE" "exit $got"
  printf '{"tool_name":"Agent","tool_input":{"description":"%s","subagent_type":"T1-main-sonnet-low","prompt":"p","model":"opus"}}' "$L" | env -i PATH="$W/nojq" HOME="$W" CLAUDE_PROJECT_DIR="$PROJ" CLAUDE_CONFIG_DIR="$LIVE_CFG" AGENT_TYPE_LABEL_ENFORCE=1 "$W/nojq/bash" "$HOOK" >/dev/null 2>&1; got=$?
  [ "$got" = 2 ] && ok "U16b no-jq fallback still sees the model override under ENFORCE" || bad "U16b no-jq fallback still sees the model override under ENFORCE" "exit $got"
fi
# --- F2 (review 2026-11-03): the Agent call's model / effort parameters override the
# type's frontmatter, so a call whose model or effort differs from the type name makes
# the type label false. WARN by default, BLOCK under ENFORCE.
mpl() { # desc subagent_type model effort  (empty model/effort = parameter absent)
  local x=""
  [ -n "$3" ] && x="$x,\"model\":\"$3\""
  [ -n "$4" ] && x="$x,\"effort\":\"$4\""
  printf '{"tool_name":"Agent","tool_input":{"description":"%s","subagent_type":"%s","prompt":"p"%s}}' "$1" "$2" "$x"
}
run_case "U18 model override opus on a sonnet type -> WARN"            0 yes "$PROJ" 0 "$(mpl "$L" T1-main-sonnet-low opus "")"
run_case "U18b same + ENFORCE -> BLOCK"                                2 yes "$PROJ" 1 "$(mpl "$L" T1-main-sonnet-low opus "")"
run_case "U19 effort override high on a -low type + ENFORCE -> BLOCK"  2 yes "$PROJ" 1 "$(mpl "$L" T1-main-sonnet-low "" high)"
run_case "U20 matching model+effort parameters -> silent (enforce)"    0 no  "$PROJ" 1 "$(mpl "$L" T1-main-sonnet-low sonnet low)"
run_case "U20c effort parameter in other case (LOW) equal to the type -> silent (R2-6)" 0 no  "$PROJ" 1 "$(mpl "$L" T1-main-sonnet-low sonnet LOW)"
run_case "U20b full model id naming the same family -> silent"         0 no  "$PROJ" 1 "$(mpl "$L" T1-main-opus-xhigh claude-opus-5-5 xhigh)"
run_case "U20c model 'inherit' on a label type -> BLOCK (enforce)"     2 yes "$PROJ" 1 "$(mpl "$L" T1-main-opus-xhigh inherit "")"
printf '%s' "$(mpl "$L" T1-main-sonnet-low opus "")" | env -u AGENT_TYPE_LABEL_ENFORCE CLAUDE_PROJECT_DIR="$PROJ" CLAUDE_CONFIG_DIR="$LIVE_CFG" bash "$HOOK" >"$W/js2" 2>"$W/js2e"
grep -q "model 'opus'" "$W/js2e" && ok "U18c warning names the overriding model" || bad "U18c warning names the overriding model" "$(head -c 300 "$W/js2e")"
# --- CON-618: the MODEL-LESS type name (T<N>-<branch>-<effort>, AGENT_LABEL_MODEL_NAMES=true for the
# non-opus types). The model such a type sets lives in its definition's frontmatter, so the hook reads
# it back and the model/effort consistency check MUST NOT go silent for this shape.
PROJM="$W/projm"; mkdir -p "$PROJM/.claude/agents"
env AGENT_LABEL_MODEL_NAMES=true bash "$GEN" --track 1 --branch main --out-dir "$PROJM/.claude/agents" >/dev/null
[ -e "$PROJM/.claude/agents/T1-main-low.md" ] && ok "U23a the ON shape generated the model-less type name" || bad "U23a the ON shape generated the model-less type name" "$(ls "$PROJM/.claude/agents" | head -3)"
run_case "U23b model-less generated type -> silent allow (enforce)"        0 no  "$PROJM" 1 "$(mpl "$L" T1-main-low "" "")"
run_case "U23c model-less type: model override -> WARN"                     0 yes "$PROJM" 0 "$(mpl "$L" T1-main-low opus "")"
run_case "U23d model-less type: model override + ENFORCE -> BLOCK"          2 yes "$PROJM" 1 "$(mpl "$L" T1-main-low opus "")"
run_case "U23e model-less type: effort override + ENFORCE -> BLOCK"         2 yes "$PROJM" 1 "$(mpl "$L" T1-main-low "" high)"
run_case "U23f model-less type: matching model+effort -> silent (enforce)"    0 no  "$PROJM" 1 "$(mpl "$L" T1-main-low sonnet low)"
run_case "U23g golden-FALSE: a model-less type of ANOTHER track -> WARN"     0 yes "$PROJM" 0 "$(payload Agent "$L" T2-other-low)"
rm -f "$PROJM/.claude/agents"/T1-main-{low,medium,high,xhigh,max}.md
# --- F7: the WARN additionalContext must be valid JSON even for a hostile subagent_type
printf '%s' "$(payload Agent "$L" 'T2-x\"y\\z-sonnet-low')" | env -u AGENT_TYPE_LABEL_ENFORCE CLAUDE_PROJECT_DIR="$PROJ" CLAUDE_CONFIG_DIR="$LIVE_CFG" bash "$HOOK" >"$W/js3" 2>/dev/null; got=$?
if [ "$got" = 0 ] && python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); c=d["hookSpecificOutput"]["additionalContext"]; assert "T2-x" in c and "y" in c' "$W/js3" 2>/dev/null; then ok "U21 quote/backslash in subagent_type -> valid JSON additionalContext"; else bad "U21 quote/backslash in subagent_type -> valid JSON additionalContext" "exit $got: $(head -c 300 "$W/js3")"; fi
# --- F9: T007 and T7 are the same track
run_case "U22 label T7 with type T007-main-sonnet-low -> same track, silent (enforce)" 0 no "$PROJ" 1 "$(payload Agent '(T7/main - hooktest - opus - high) x' T007-main-sonnet-low)"
run_case "U22b label T01 with generated T1 types + general-purpose -> WARN" 0 yes "$PROJ" 0 "$(payload Agent '(T01/main - hooktest - opus - high) x' general-purpose)"
bash -n "$HOOK" 2>/dev/null && ok "U17 hook bash -n clean" || bad "U17 hook bash -n clean"

echo; echo "  total: PASS=$PASS FAIL=$FAIL"
[ "$FAIL" -eq 0 ] && { echo "  RESULT: PASS"; exit 0; } || { echo "  RESULT: FAIL"; exit 1; }
