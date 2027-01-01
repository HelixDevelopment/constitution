#!/usr/bin/env bash
# scripts/hooks/test_label_sync_hooks.sh
#
# Purpose : Hermetic test suite for the label-sync HOOKS + WIRING stream
#           (§11.4.182 labels, §11.4.208 request ledger, §11.4.228/§11.4.164
#           auto-wiring): the Claude Code hook scripts under
#           scripts/label-sync/hooks/, the alias-switch signal, the claude
#           toolkit wrapper (scripts/label-sync/toolkit/cma_label_hook.sh), the
#           installer (scripts/label-sync/install_label_sync.sh) and its
#           post_update_hook.sh wiring.
# Usage   : bash scripts/hooks/test_label_sync_hooks.sh [--keep] [--fail-fast]
#           --fail-fast  stop at the first FAIL (used by prove_hook_mutations.sh)
#           env LS_TEST_BIN      reuse a prebuilt labelctl/label-busd dir
#           env LS_LATENCY_MS    per-hook median latency bound (default 150);
#                                honoured ONLY with HELIX_TEST_MODE=1, else ignored
#           env LS_LOAD_PER_CORE host-loaded threshold: 1-min loadavg / nproc
#                                (default 0.25; honoured ONLY with HELIX_TEST_MODE=1).
#                                Above it, a latency check whose WALL time misses the
#                                bound reports SKIP reason=host_loaded (measured load
#                                printed, never counted as PASS) PROVIDED the hook's
#                                CPU time is within the bound; a CPU-time median at or
#                                above the bound is a genuine regression and FAILs even
#                                on a loaded host. At/below the threshold the wall bound
#                                is strict. A latency that MEETS the bound is a PASS
#                                whatever the load.
#           env LS_LOADAVG_FILE  test-only loadavg source; honoured ONLY with
#                                HELIX_TEST_MODE=1 AND a path under the temp
#                                root (mirrors scripts/deps_manifest/
#                                override_guard.sh), else /proc/loadavg.
# Inputs  : the sibling scripts (read-only), a temp HOME + temp LABEL_SYNC_DIR.
# Outputs : one PASS/FAIL line per assertion + a summary.
# Exit    : 0 all assertions passed | 1 at least one failed | 2 environment
#           error (no jq / cannot build the Go binaries). 2 is never a pass.
# Side-effects: everything under one mktemp dir (removed on exit unless
#           --keep). NEVER touches the real $HOME, ~/.claude* or the real state
#           dir: HOME, LABEL_SYNC_DIR, LABEL_SYNC_BIN and CLAUDE_CONFIG_DIR are
#           all re-pointed at the temp dir before any script runs.
# Deps    : bash, jq, git, go (only to build the binaries when LS_TEST_BIN is
#           not set), diff, sha256sum.
# Cross-refs: §11.4.182, §11.4.208, §11.4.228, §11.4.164, §1.1, §11.4.201,
#           docs/label-sync/HOOKS.md, scripts/gates/cm_label_sync_hooks.sh.
# Classification: universal (§11.4.17).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
CROOT="$(cd "$HERE/../.." && pwd)"
LS="$CROOT/scripts/label-sync"
HK="$LS/hooks"
INSTALLER="$LS/install_label_sync.sh"
WRAPPER="$LS/toolkit/cma_label_hook.sh"
POSTHOOK="$CROOT/scripts/post_update_hook.sh"
# The fixtures are LONE copies of the hook with no scripts/verify-all-constitution-rules.sh, so STEP 5e would
# report its missing engine as an ERROR (e8fcfe7a) and fail every exit-0 expectation. This suite does not test
# the sweep (its own tests do); it opts out explicitly, which the hook records as a WARNING, never a PASS.
export CONSTITUTION_RULES_SWEEP=off
# A fake constitution ships the library STEP 4 sources (scripts/lib/hook_install.sh),
# like the real one: without it the hook warns and installs no git hook at all.
with_hlib() { mkdir -p "$1/scripts/lib" && cp "$CROOT/scripts/lib/hook_install.sh" "$1/scripts/lib/hook_install.sh" && cp "$CROOT/scripts/portable_symlink_lib.sh" "$1/scripts/portable_symlink_lib.sh"; }   # the hook now sources the link authority beside it (CON-655)
KEEP=""; FAILFAST=""
for _a in "$@"; do case "$_a" in --keep) KEEP=1 ;; --fail-fast) FAILFAST=1 ;; esac; done

command -v jq >/dev/null 2>&1 || { echo "ENV: jq required" >&2; exit 2; }
T="$(mktemp -d "${TMPDIR:-/tmp}/ls_hooks_test.XXXXXX")"
[ -n "$KEEP" ] || trap 'rm -rf "$T"' EXIT
cd "$T" || exit 2     # nothing a hook resolves relative to $PWD may land in the repository

export HOME="$T/home"; mkdir -p "$HOME"
export LABEL_SYNC_DIR="$T/state"
export LABEL_SYNC_BIN="${LS_TEST_BIN:-$T/bin}"
export LABEL_SYNC_LABELER="$CROOT/scripts/multitrack/track_branch_label.sh"
export LABEL_SYNC_NO_BUILD=1          # hooks must never build inline in tests
export LABEL_SYNC_CLAUDE_PID="$$"
unset CLAUDE_CODE_SESSION_ID CLAUDE_PROJECT_DIR LABEL_SYNC_DISABLE \
      LABEL_SYNC_REQUEST_LEDGER LABEL_SYNC_HOOK_DEBUG CLAUDE_EFFORT CLAUDE_CODE_EFFORT AGENT_EFFORT CMA_EFFORT

PASS=0; FAIL=0; SKIP=0
ok() { # desc rc(0=pass)
  if [ "$2" -eq 0 ]; then PASS=$((PASS+1)); echo "✅ PASS  $1"
  else FAIL=$((FAIL+1)); echo "❌ FAIL  $1"
    if [ -n "$FAILFAST" ]; then echo "label-sync hooks suite: $PASS passed, $FAIL failed, $SKIP skipped (fail-fast)"; exit 1; fi
  fi
}
skip() { # desc reason -- honest SKIP-with-reason (§11.4.3/§11.4.69); never counted as a PASS
  SKIP=$((SKIP+1)); echo "⏭️  SKIP  $1 [reason=$2] (not counted as PASS)"
}
check() { local d="$1"; shift; "$@" >/dev/null 2>&1; ok "$d" $?; }
eq()    { [ "$2" = "$3" ]; ok "$1 (got '$2' want '$3')" $?; }

# ---- build the Go binaries once (outside the tests' time budget) ----------
if [ ! -x "$LABEL_SYNC_BIN/labelctl" ]; then
  if ! LABEL_SYNC_NO_BUILD= bash "$LS/labelctl.sh" --build >/dev/null 2>"$T/build.err"; then
    echo "ENV: cannot build label-sync binaries: $(tail -3 "$T/build.err")" >&2; exit 2
  fi
fi
CTL="$LABEL_SYNC_BIN/labelctl"

# ---- fixtures -------------------------------------------------------------
PROJ="$T/proj"; mkdir -p "$PROJ"
git -C "$PROJ" init -q -b main
git -C "$PROJ" -c user.email=t@t -c user.name=t commit -q --allow-empty -m init
SID="11111111-aaaa-bbbb-cccc-000000000001"
slug="$(printf '%s' "$PROJ" | sed 's/[^A-Za-z0-9]/-/g')"
mk_cfg() { # alias model -> prints config dir; writes a transcript with that model
  local d="$HOME/.claude-$1"; mkdir -p "$d/projects/$slug"
  printf '{"type":"assistant","message":{"model":"%s"}}\n' "$2" >"$d/projects/$slug/$SID.jsonl"
  printf '%s' "$d"
}
CFG1="$(mk_cfg claude1 claude-opus-4-8)"
CFG2="$(mk_cfg claude2 claude-sonnet-5)"
export CLAUDE_CONFIG_DIR="$CFG1"

OUT=""; RC=0; MS=0
CPUMS=0
# CPU time comes from two snapshots of the `times` builtin (user+sys of this shell and of its waited-for
# children: the getrusage figures the `time` reserved word reports). Never the `time` reserved word: some
# distribution builds of bash have none (ALT Linux bash 4.4/5.2: `compgen -k` lacks it), and there
# `{ time { ...; } ; }` parses `time` as /usr/bin/time and closes this function early.
cpu_ms_delta() { # times-before times-after -> integer ms of user+sys between the two snapshots
  awk 'function sec(x,  m) { gsub(",", ".", x); m = x; sub(/m.*/, "", m); sub(/^[0-9]+m/, "", x); sub(/s$/, "", x); return m * 60 + x }
       FNR == NR { for (i = 1; i <= NF; i++) a += sec($i); next }
       { for (i = 1; i <= NF; i++) b += sec($i) }
       END { d = (b - a) * 1000; printf "%d", (d < 0 ? 0 : d + 0.5) }' "$1" "$2" 2>/dev/null || echo 0
}
run_hook() { # script json [env assignments...]  -> OUT RC MS (wall) CPUMS (user+sys)
  local s="$1" j="$2"; shift 2
  local t0 t1
  t0=$(date +%s%N); times >"$T/hook.t0"
  OUT="$(printf '%s' "$j" | env "$@" bash "$HK/$s" 2>"$T/hook.err")"; RC=$?
  times >"$T/hook.t1"; t1=$(date +%s%N); MS=$(( (t1 - t0) / 1000000 ))
  CPUMS=$(cpu_ms_delta "$T/hook.t0" "$T/hook.t1")
}
j() { # event extra-json-object
  jq -nc --arg sid "$SID" --arg cwd "$PROJ" --arg ev "$1" --argjson x "${2:-{\}}" \
     '{session_id:$sid,cwd:$cwd,hook_event_name:$ev,transcript_path:"/x"}+$x'
}
ent() { "$CTL" get --id "$1" --json 2>/dev/null; }
field() { ent "$1" | jq -r ".$2 // empty"; }
nstate() { # count of live (non-done) entities of kind
  "$CTL" list --json 2>/dev/null | jq "[.entities[]|select(.kind==\"$1\" and .state!=\"done\")]|length"
}

# =========================================================================
echo "== 0. the scripts under test exist (RED until implemented) =="
for f in label-sync-lib.sh label-sync-session-start.sh label-sync-prompt.sh label-sync-agent-register.sh \
         label-sync-subagent-start.sh label-sync-subagent-stop.sh label-sync-stop.sh label-sync-session-end.sh \
         label-sync-model-switch.sh label-sync-alias-switch.sh request_history_append.sh; do
  check "hook script present: $f" test -f "$HK/$f"
done
check "installer present" test -x "$INSTALLER"
check "toolkit wrapper present" test -f "$WRAPPER"

# =========================================================================
echo "== 1. SessionStart registers the session entity =="
run_hook label-sync-session-start.sh "$(j SessionStart '{"source":"startup"}')"
eq "session-start exit 0" "$RC" 0
SE="session:$SID"
eq "session entity kind" "$(field "$SE" kind)" session
eq "session entity session_id" "$(field "$SE" session_id)" "$SID"
eq "session label (alias+model derived from env/transcript)" "$(field "$SE" label)" "(T1/main - claude1 - opus - ?)"
eq "session pid recorded" "$(field "$SE" pid)" "$$"
eq "session state running" "$(field "$SE" state)" running
check "SessionStart output is empty or valid JSON" bash -c "[ -z '$OUT' ] || printf '%s' '$OUT' | jq -e . >/dev/null"

# =========================================================================
echo "== 2. UserPromptSubmit: heartbeat + additionalContext + ledger exactly once =="
LEDGER="$T/ledger/history.jsonl"; mkdir -p "$T/ledger"
export LABEL_SYNC_REQUEST_LEDGER="$LEDGER"
before="$(field "$SE" updated_at)"; sleep 1.1
run_hook label-sync-prompt.sh "$(j UserPromptSubmit '{"prompt":"first request: do X"}')"
eq "prompt exit 0" "$RC" 0
after="$(field "$SE" updated_at)"
[ "$before" != "$after" ]; ok "heartbeat advanced updated_at ($before -> $after)" $?
ctx="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.additionalContext // empty' 2>/dev/null)"
case "$ctx" in *"(T1/main - claude1 - opus - ?)"*) r=0 ;; *) r=1 ;; esac
ok "additionalContext carries the live label (got: ${ctx:0:120})" $r
eq "additionalContext hookEventName" "$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.hookEventName' 2>/dev/null)" UserPromptSubmit
eq "ledger has exactly 1 row after 1 prompt" "$(wc -l <"$LEDGER" 2>/dev/null | tr -d ' ')" 1
eq "ledger row: prompt content" "$(head -n1 "$LEDGER" | jq -r .prompt 2>/dev/null)" "first request: do X"
eq "ledger row: alias" "$(head -n1 "$LEDGER" | jq -r .alias 2>/dev/null)" claude1
eq "ledger row: model" "$(head -n1 "$LEDGER" | jq -r .model 2>/dev/null)" opus
eq "ledger row: track" "$(head -n1 "$LEDGER" | jq -r .track 2>/dev/null)" 1
eq "ledger row: effort unknown is literal UNKNOWN (never invented)" "$(head -n1 "$LEDGER" | jq -r .effort 2>/dev/null)" UNKNOWN
check "ledger row carries an explicit timezone stamp" bash -c "head -n1 '$LEDGER' | jq -e '.accepted|test(\"[+-][0-9]{4}\$|Z\$\")' >/dev/null"
# double-fire of the SAME event (hook registered twice) must NOT double-count
run_hook label-sync-prompt.sh "$(j UserPromptSubmit '{"prompt":"first request: do X"}')"
eq "duplicate delivery of the same prompt within the dedupe window is NOT re-appended" "$(wc -l <"$LEDGER" | tr -d ' ')" 1
run_hook label-sync-prompt.sh "$(j UserPromptSubmit '{"prompt":"second, different request"}')"
eq "a different prompt appends exactly one more row" "$(wc -l <"$LEDGER" | tr -d ' ')" 2
sleep 2.2
run_hook label-sync-prompt.sh "$(j UserPromptSubmit '{"prompt":"second, different request"}')"
eq "the same text re-submitted AFTER the window is a new prompt (counted)" "$(wc -l <"$LEDGER" | tr -d ' ')" 3
# multiline / quote-bearing prompt survives JSON round trip
P=$'line1 "quoted"\nline2 \\ back'
run_hook label-sync-prompt.sh "$(j UserPromptSubmit "$(jq -nc --arg p "$P" '{prompt:$p}')")"
eq "multiline prompt stored verbatim" "$(tail -n1 "$LEDGER" | jq -r .prompt)" "$P"
unset LABEL_SYNC_REQUEST_LEDGER
# no ledger configured and no docs/requests dir => no ledger file invented
run_hook label-sync-prompt.sh "$(j UserPromptSubmit '{"prompt":"zzz"}')" CLAUDE_PROJECT_DIR="$T/none"
check "no ledger path invented when the project has no docs/requests dir" test ! -e "$T/none/docs/requests/history.jsonl"
mkdir -p "$T/withreq/docs/requests"
run_hook label-sync-prompt.sh "$(j UserPromptSubmit '{"prompt":"zzz"}')" CLAUDE_PROJECT_DIR="$T/withreq"
check "F7 an existing docs/requests dir does NOT auto-create a ledger (opt-in only)" test ! -e "$T/withreq/docs/requests/history.jsonl"
run_hook label-sync-prompt.sh "$(j UserPromptSubmit '{"prompt":"zzz rel"}')" CLAUDE_PROJECT_DIR="$T/withreq" LABEL_SYNC_REQUEST_LEDGER=docs/requests/opted.jsonl
check "F7 a RELATIVE LABEL_SYNC_REQUEST_LEDGER resolves against CLAUDE_PROJECT_DIR" test -s "$T/withreq/docs/requests/opted.jsonl"
printf '{"session_id":"s-direct","prompt":"direct no opt-in"}' | env -u LABEL_SYNC_REQUEST_LEDGER CLAUDE_PROJECT_DIR="$T/withreq" LS_LEDGER_STATE="$T/f7st" bash "$HK/request_history_append.sh"
check "F7 the helper run DIRECTLY with no opt-in creates no ledger either (docs/requests exists)" test ! -e "$T/withreq/docs/requests/history.jsonl"
printf '{"session_id":"abc","prompt":"direct no opt-in"}' | env -u LABEL_SYNC_REQUEST_LEDGER CLAUDE_PROJECT_DIR="$T/withreq" LS_LEDGER_STATE="$T/f7st" bash "$HK/request_history_append.sh"
check "F7 the directly-executed helper does not auto-create a ledger from docs/requests either" test ! -e "$T/withreq/docs/requests/history.jsonl"
export LABEL_SYNC_REQUEST_LEDGER="$LEDGER"

# =========================================================================
echo "== 3. PreToolUse Agent|Task registers the subagent; non-agent tools ignored =="
TU="toolu_01AAA"
LBL='(T1/main - claude1 - opus - high) ATM-312 implement the thing'
run_hook label-sync-agent-register.sh "$(j PreToolUse "$(jq -nc --arg t "$TU" --arg d "$LBL" '{tool_name:"Agent",tool_use_id:$t,tool_input:{description:$d,subagent_type:"general-purpose"}}')")"
eq "agent-register exit 0 (never blocks)" "$RC" 0
check "agent-register prints nothing (no noise)" test -z "$OUT"
SA="subagent:$TU"
eq "subagent registered kind" "$(field "$SA" kind)" subagent
eq "subagent parent is the session" "$(field "$SA" parent_id)" "$SE"
eq "subagent label parsed from the description" "$(field "$SA" label)" "(T1/main - claude1 - opus - high)"
run_hook label-sync-agent-register.sh "$(j PreToolUse '{"tool_name":"Bash","tool_use_id":"toolu_bash","tool_input":{"command":"ls"}}')"
eq "non-agent tool: exit 0" "$RC" 0
check "non-agent tool registers nothing" bash -c "! '$CTL' get --id subagent:toolu_bash >/dev/null 2>&1"
run_hook label-sync-agent-register.sh "$(j PreToolUse '{"tool_name":"Agent","tool_use_id":"toolu_nolabel","tool_input":{"description":"no label here"}}')"
eq "unlabelled dispatch: exit 0 (the guard blocks, we never do)" "$RC" 0
check "unlabelled dispatch registers nothing (guard will block it; no phantom)" bash -c "! '$CTL' get --id subagent:toolu_nolabel >/dev/null 2>&1"
run_hook label-sync-agent-register.sh "$(j PreToolUse '{"tool_name":"Task","tool_use_id":"toolu_wrongalias","tool_input":{"description":"(T1/main - claude9 - opus - high) stale alias"}}')"
check "stale-alias dispatch registers nothing (guard blocks it; no phantom)" bash -c "! '$CTL' get --id subagent:toolu_wrongalias >/dev/null 2>&1"
# SubagentStart adopts the pending registration; SubagentStop unregisters it
run_hook label-sync-subagent-start.sh "$(j SubagentStart '{"agent_id":"agent-777","agent_type":"general-purpose"}')"
eq "subagent-start exit 0" "$RC" 0
eq "subagent still running after SubagentStart" "$(field "$SA" state)" running
run_hook label-sync-subagent-stop.sh "$(j SubagentStop '{"agent_id":"agent-777","agent_type":"general-purpose"}')"
eq "subagent-stop exit 0" "$RC" 0
eq "SubagentStop marks the correlated subagent done" "$(field "$SA" state)" done

# =========================================================================
echo "== 4. Stop / SessionEnd =="
run_hook label-sync-agent-register.sh "$(j PreToolUse '{"tool_name":"Agent","tool_use_id":"toolu_02BBB","tool_input":{"description":"(T1/main - claude1 - opus - ?) second"}}')"
eq "second subagent running" "$(field subagent:toolu_02BBB state)" running
run_hook label-sync-stop.sh "$(j Stop '{}')"
eq "Stop exit 0" "$RC" 0
eq "Stop marks the session idle" "$(field "$SE" state)" idle
eq "Stop reaps an UNADOPTED pending subagent (denied/never-started => no phantom)" "$(field subagent:toolu_02BBB state)" done
run_hook label-sync-prompt.sh "$(j UserPromptSubmit '{"prompt":"after stop"}')"
eq "next prompt revives the idle session to running" "$(field "$SE" state)" running
run_hook label-sync-agent-register.sh "$(j PreToolUse '{"tool_name":"Agent","tool_use_id":"toolu_03CCC","tool_input":{"description":"(T1/main - claude1 - opus - ?) third"}}')"
run_hook label-sync-session-end.sh "$(j SessionEnd '{"reason":"other"}')"
eq "SessionEnd exit 0" "$RC" 0
eq "SessionEnd marks the session done" "$(field "$SE" state)" done
eq "SessionEnd marks remaining subagents of the session done" "$(field subagent:toolu_03CCC state)" done
check "verify still OK after the whole lifecycle" "$CTL" verify

# =========================================================================
echo "== 5. alias switch signal =="
"$CTL" switch-alias --alias claude1 --model opus --effort high >/dev/null
"$CTL" register --id follower --kind agent --track 1 --branch main --pid $$ >/dev/null
bash "$HK/label-sync-alias-switch.sh" claude2 --model sonnet --effort xhigh >"$T/sw.out" 2>&1; swrc=$?
eq "alias-switch exit 0" "$swrc" 0
eq "alias-switch relabels followers immediately" "$("$CTL" label follower)" "(T1/main - claude2 - sonnet - xhigh)"
bash "$HK/label-sync-alias-switch.sh" >/dev/null 2>&1; eq "alias-switch with no alias is a usage error (exit 2)" "$?" 2
bash "$HK/label-sync-alias-switch.sh" claude3 --bogus >/dev/null 2>&1; eq "alias-switch rejects unknown flag (exit 2)" "$?" 2

# =========================================================================
echo "== 6. RESUMED under a DIFFERENT alias: the session re-pins to its own new alias =="
rm -rf "${LABEL_SYNC_DIR:?must be non-empty}"
SID="22222222-aaaa-bbbb-cccc-000000000002"
CFG1="$(mk_cfg claude1 claude-opus-4-8)"; CFG2="$(mk_cfg claude2 claude-sonnet-5)"
export CLAUDE_CONFIG_DIR="$CFG1"; SE="session:$SID"
"$CTL" switch-alias --alias claude1 --model opus --effort high >/dev/null
"$CTL" register --id follower6 --kind agent --track 1 --branch main --pid $$ >/dev/null
run_hook label-sync-session-start.sh "$(j SessionStart '{"source":"startup"}')"
run_hook label-sync-agent-register.sh "$(j PreToolUse '{"tool_name":"Agent","tool_use_id":"toolu_R1","tool_input":{"description":"(T1/main - claude1 - opus - ?) labelled child"}}')"
run_hook label-sync-agent-register.sh "$(j PreToolUse '{"tool_name":"Agent","tool_use_id":"toolu_R0","tool_input":{"description":"(T1/main - ? - ? - ?) alias-less child"}}')"
eq "before resume: session pinned to its derived alias claude1" "$(field "$SE" label)" "(T1/main - claude1 - opus - ?)"
eq "before resume: session binding is its own (pinned, not following the global active alias)" "$(field "$SE" binding)" own
eq "before resume: labelled subagent shows its own declared triple" "$(field subagent:toolu_R1 label)" "(T1/main - claude1 - opus - ?)"
eq "before resume: alias-less subagent inherits via its session" "$(field subagent:toolu_R0 label)" "(T1/main - claude1 - opus - ?)"
export CLAUDE_CONFIG_DIR="$CFG2"
run_hook label-sync-session-start.sh "$(j SessionStart '{"source":"resume"}')"
eq "resume exit 0" "$RC" 0
eq "after resume under claude2: session label shows claude2" "$(field "$SE" label)" "(T1/main - claude2 - sonnet - ?)"
eq "after resume: the inheriting child follows its session to claude2 (no republish write)" "$(field subagent:toolu_R0 alias)" claude2
eq "after resume: the labelled child keeps the alias it declared (it ran under claude1)" "$(field subagent:toolu_R1 alias)" claude1
eq "after resume: the hook did NOT touch the operator-global active alias" "$(jq -r .alias "$LABEL_SYNC_DIR/active.json")" claude1
"$CTL" switch-alias --alias claude3 --model haiku --effort low >/dev/null
eq "later operator switch: the pinned session keeps its own alias claude2" "$(field "$SE" alias)" claude2
eq "later operator switch: the inheriting child keeps its session's alias" "$(field subagent:toolu_R0 alias)" claude2
eq "later operator switch: an alias-less ROOT follower does follow (claude3)" "$("$CTL" label follower6)" "(T1/main - claude3 - haiku - low)"
# same-alias resume: no churn
rm -rf "${LABEL_SYNC_DIR:?}"; export CLAUDE_CONFIG_DIR="$CFG1"
"$CTL" switch-alias --alias claude1 >/dev/null
run_hook label-sync-session-start.sh "$(j SessionStart '{"source":"startup"}')"
run_hook label-sync-session-start.sh "$(j SessionStart '{"source":"resume"}')"
eq "resume under the SAME alias does not switch the active alias" "$(jq -r .alias "$LABEL_SYNC_DIR/active.json")" claude1
check "same-alias resume leaves exactly one session entity" bash -c "[ \"\$('$CTL' list --json | jq '[.entities[]|select(.kind==\"session\")]|length')\" = 1 ]"

echo "== 6b. hooks never write the operator-global active context (no read-compare-write race) =="
rm -rf "$LABEL_SYNC_DIR"; export CLAUDE_CONFIG_DIR="$CFG1"
"$CTL" switch-alias --alias claude1 >/dev/null
run_hook label-sync-session-start.sh "$(j SessionStart '{"source":"startup"}')"
run_hook label-sync-prompt.sh "$(j UserPromptSubmit '{"prompt":"6b probe"}')"
eq "an empty active model is left empty by the hooks (only an explicit switch sets it)" "$(jq -r .model "$LABEL_SYNC_DIR/active.json")" ""
check "no hook script calls switch-alias (only the CLI signal / toolkit wrapper may)" bash -c "! grep -l 'ls_ctl switch-alias' '$HK'/label-sync-*.sh"

echo "== 6c. markdown twin of the ledger (opt-in via marker) =="
MDD="$T/mdproj/docs/requests"; mkdir -p "$MDD"
printf '# history\n<!-- label-sync:request-history:insert -->\n## older\n' >"$MDD/history.md"
export CLAUDE_CONFIG_DIR="$CFG1"
run_hook label-sync-prompt.sh "$(j UserPromptSubmit '{"prompt":"md twin probe"}')" CLAUDE_PROJECT_DIR="$T/mdproj" LABEL_SYNC_REQUEST_LEDGER=docs/requests/history.jsonl
check "md twin: block inserted right after the marker (newest first)" bash -c "awk '/insert -->/{f=1;next} f&&/md twin probe/{ok=1} f&&/## older/{exit} END{exit !ok}' '$MDD/history.md'"
check "md twin: prior content preserved" grep -q '^## older' "$MDD/history.md"
check "md twin: jsonl row also written" test -s "$MDD/history.jsonl"

# =========================================================================
echo "== 7. fail-soft: hooks exit 0 and print nothing when the bus/state/binary is unusable =="
export CLAUDE_CONFIG_DIR="$CFG1"
for scr in session-start prompt agent-register subagent-start subagent-stop stop session-end model-switch; do
  PAY="$(j X '{"prompt":"p","tool_name":"Agent","tool_use_id":"t","tool_input":{"description":"(T1/main - claude1 - opus - ?) d"},"agent_id":"a","to_model":"claude-opus-4-8"}')"
  # (a) daemon never started: normal operation above; (b) state dir is a file
  : >"$T/notadir"
  run_hook "label-sync-$scr.sh" "$PAY" LABEL_SYNC_DIR="$T/notadir/sub"
  [ "$RC" -eq 0 ] && [ -z "$OUT" ]; ok "$scr: state dir unusable => exit 0, silent (rc=$RC out='${OUT:0:40}')" $?
  # (c) binary missing + no build allowed
  mkdir -p "$T/emptybin"
  run_hook "label-sync-$scr.sh" "$PAY" LABEL_SYNC_BIN="$T/emptybin"
  [ "$RC" -eq 0 ] && [ -z "$OUT" ]; ok "$scr: binary missing => exit 0, silent (rc=$RC)" $?
  # (d) garbage payload
  run_hook "label-sync-$scr.sh" 'not json at all {{{'
  [ "$RC" -eq 0 ] && [ -z "$OUT" ]; ok "$scr: garbage stdin => exit 0, silent (rc=$RC)" $?
  # (e) empty stdin
  run_hook "label-sync-$scr.sh" ''
  [ "$RC" -eq 0 ]; ok "$scr: empty stdin => exit 0 (rc=$RC)" $?
  # (f) kill switch
  run_hook "label-sync-$scr.sh" "$PAY" LABEL_SYNC_DISABLE=1
  [ "$RC" -eq 0 ] && [ -z "$OUT" ]; ok "$scr: LABEL_SYNC_DISABLE=1 => exit 0, silent" $?
done
# NOTE: label-busd is deliberately never started in this suite: "bus down" is the normal case
# for every assertion above, which proves the hooks have no daemon/socket dependence.

# =========================================================================
echo "== 8. latency bound (median of 5 per hook; default bound 150 ms, an override is honoured only under HELIX_TEST_MODE=1 and the effective bound is printed per check; load-aware) =="
# Review-2 finding L: the wall-clock bound is enforced AS IS on an uncontended
# host. Only when CPU contention is MEASURED during the run (the test's own
# cgroup was throttled — nr_throttled grew — or system CPU pressure some avg10
# >= 10) is the bound applied to the hooks' CPU time (user+sys of the hook and
# every child) instead, and the line says so. Never relaxed silently.
rm -rf "${LABEL_SYNC_DIR:?}"; mkdir -p "$T/ledger2"; export LABEL_SYNC_REQUEST_LEDGER="$T/ledger2/h.jsonl"
SID="33333333-aaaa-bbbb-cccc-000000000003"; CFG1="$(mk_cfg claude1 claude-opus-4-8)"; export CLAUDE_CONFIG_DIR="$CFG1"
throttled() { local cg; cg="$(sed -n 's/^0:://p' /proc/self/cgroup 2>/dev/null)"
  sed -n 's/^nr_throttled //p' "/sys/fs/cgroup${cg}/cpu.stat" 2>/dev/null || echo 0; }
cpupsi() { sed -n 's/^some avg10=\([0-9]*\).*/\1/p' /proc/pressure/cpu 2>/dev/null || echo 0; }
lat() { # script json -> "<wall median> <cpu median>"
  local s="$1" js="$2" i; local -a v=() c=()
  for i in 1 2 3 4 5; do run_hook "$s" "$(printf '%s' "$js" | sed "s/@@N@@/$i/g")"; v+=("$MS"); c+=("$CPUMS"); done
  printf '%s %s\n' "$(printf '%s\n' "${v[@]}" | sort -n | sed -n 3p)" "$(printf '%s\n' "${c[@]}" | sort -n | sed -n 3p)"
}
declare -A LAT
th0="$(throttled)"
LAT[session-start]="$(lat label-sync-session-start.sh "$(j SessionStart '{"source":"startup"}')")"
LAT[prompt]="$(lat label-sync-prompt.sh "$(j UserPromptSubmit '{"prompt":"latency probe @@N@@"}')")"
LAT[agent-register]="$(lat label-sync-agent-register.sh "$(j PreToolUse '{"tool_name":"Agent","tool_use_id":"toolu_lat@@N@@","tool_input":{"description":"(T1/main - claude1 - opus - ?) lat"}}')")"
LAT[subagent-stop]="$(lat label-sync-subagent-stop.sh "$(j SubagentStop '{"agent_id":"nope@@N@@"}')")"
LAT[stop]="$(lat label-sync-stop.sh "$(j Stop '{}')")"
th1="$(throttled)"; psi="$(cpupsi)"
CONTENDED=""; { [ "${th1:-0}" -gt "${th0:-0}" ] 2>/dev/null || [ "${psi:-0}" -ge 10 ] 2>/dev/null; } && CONTENDED=1
# verdict-affecting ambient overrides (a loosened bound or a raised load threshold turns FAIL into PASS/SKIP) are honoured
# ONLY under HELIX_TEST_MODE=1 (scripts/lib/gate_env_override.sh); otherwise ignored with a note and the defaults apply.
. "$CROOT/scripts/lib/gate_env_override.sh"
cm_gate_env_set LB LS_LATENCY_MS 150 value
cm_gate_env_set LOAD_THR LS_LOAD_PER_CORE 0.25 value
loadavg_src() { # prints the loadavg file to read (override only under HELIX_TEST_MODE=1 + temp root)
  local v="${LS_LOADAVG_FILE:-}" root real
  if [ -n "$v" ]; then
    root="$(readlink -m -- "${TMPDIR:-/tmp}" 2>/dev/null)"; real="$(readlink -m -- "$v" 2>/dev/null)"
    if [ "${HELIX_TEST_MODE:-}" = "1" ] && [ -n "$root" ] && [ "$root" != "/" ] && [ "${real#"$root"/}" != "$real" ]; then
      printf '%s\n' "$v"; return 0
    fi
    echo "loadavg_src: ignoring LS_LOADAVG_FILE (needs HELIX_TEST_MODE=1 and a path under the temp root)" >&2
  fi
  printf '%s\n' /proc/loadavg
}
host_load_per_core() { # -> "<load1> <ncpu> <1 if load1/ncpu > threshold else 0>"
  local l n
  l="$(awk '{print $1; exit}' "$(loadavg_src)" 2>/dev/null)"; n="$(nproc 2>/dev/null || echo 1)"
  [ -n "$l" ] || { echo "0 $n 0"; return; }
  awk -v l="$l" -v n="$n" -v t="$LOAD_THR" 'BEGIN{printf "%s %s %d\n", l, n, (l/n > t) ? 1 : 0}'
}
# lat_decide <wall_ms> <cpu_ms> <bound> <loaded 0|1> <contended ""|1> -> PASS | SKIP | CPU_PASS | FAIL
lat_decide() {
  if [ "$1" -lt "$3" ]; then echo PASS
  elif [ "$2" -ge "$3" ]; then echo FAIL          # CPU-time median over the bound: a genuine regression, load or not
  elif [ "$4" = 1 ]; then echo SKIP               # wall slow, CPU within bound, host loaded
  elif [ -n "$5" ]; then echo CPU_PASS
  else echo FAIL; fi
}
read -r LOAD1 NCPU LOADED <<<"$(host_load_per_core)"
for k in "${!LAT[@]}"; do
  read -r w c <<<"${LAT[$k]}"
  case "$(lat_decide "$w" "$c" "$LB" "$LOADED" "$CONTENDED")" in
    PASS) ok "latency $k median ${w} ms < ${LB} ms (wall)" 0 ;;
    SKIP) skip "latency $k: wall ${w} ms >= ${LB} ms but host loaded (loadavg1 ${LOAD1} / ${NCPU} cores > ${LOAD_THR}/core; cpu ${c} ms)" host_loaded ;;
    CPU_PASS) ok "latency $k: CPU contention measured (cgroup throttled ${th0}->${th1}, cpu psi avg10 ${psi}): wall ${w} ms, CPU-time median ${c} ms < ${LB} ms" 0 ;;
    *) ok "latency $k median ${w} ms < ${LB} ms (wall; load ${LOAD1}/${NCPU} cores not above ${LOAD_THR}/core, cpu ${c} ms)" 1 ;;
  esac
done
# unit cases for the decision rule + the loadavg override guard (injected files, no wall-clock dependence)
# the "loaded" fixture scales with the core count (9.00 per core): a fixed 9.00 is not above 0.25/core on a host with 36+ cores
LA="$T/loadavg_inj"; LA_HI="$(( $(nproc 2>/dev/null || echo 1) * 9 )).00"; printf '%s 8.00 7.00 1/100 1\n' "$LA_HI" >"$LA"
eq "latency rule: slow + loaded => SKIP" "$(lat_decide 170 100 150 1 '')" SKIP
eq "latency rule: slow + not loaded + no contention => strict FAIL" "$(lat_decide 170 100 150 0 '')" FAIL
eq "latency rule: slow + not loaded + CPU contention + cpu under bound => CPU_PASS" "$(lat_decide 170 100 150 0 1)" CPU_PASS
eq "latency rule: slow wall + CPU median over the bound + loaded => FAIL (genuine regression, no SKIP)" "$(lat_decide 400 390 150 1 '')" FAIL
eq "latency rule: slow wall + CPU median over the bound + contended => FAIL" "$(lat_decide 400 390 150 0 1)" FAIL
eq "latency rule: fast => PASS even when loaded" "$(lat_decide 120 90 150 1 '')" PASS
r="$(LS_LOADAVG_FILE="$LA" HELIX_TEST_MODE=1 host_load_per_core)"; set -- $r
eq "injected loadavg $LA_HI (9.00 per core) honoured (HELIX_TEST_MODE=1, temp path) => loaded flag" "$3" 1
printf '0.01 0.01 0.01 1/100 1\n' >"$LA"
r="$(LS_LOADAVG_FILE="$LA" HELIX_TEST_MODE=1 host_load_per_core)"; set -- $r
eq "injected loadavg 0.01 => not loaded flag" "$3" 0
printf '9999.00 8.00 7.00 1/100 1\n' >"$LA"
eq "injected loadavg IGNORED without HELIX_TEST_MODE=1 (reads /proc/loadavg)" "$(HELIX_TEST_MODE= LS_LOADAVG_FILE="$LA" loadavg_src 2>/dev/null)" /proc/loadavg
eq "injected loadavg IGNORED outside the temp root" "$(LS_LOADAVG_FILE=/etc/hostname HELIX_TEST_MODE=1 loadavg_src 2>/dev/null)" /proc/loadavg
# run_hook's CPU figure is real: a single-threaded busy child (awk loop, about 0.1-0.5 s of CPU) through run_hook
# reads CPUMS >= 30 and not above its own wall time (+20 ms rounding); a measure stuck at 0 or one that misses the
# children's time fails here, not silently in the load-aware rule above.
mkdir -p "$T/cpuprobe"; printf '%s\n' 'cat >/dev/null; awk '"'"'BEGIN { for (i = 0; i < 4000000; i++) s += i; if (s < 0) print s }'"'" >"$T/cpuprobe/burn.sh"
HK="$T/cpuprobe" run_hook burn.sh '{}'
check "run_hook CPU time measured: busy child CPUMS=$CPUMS ms (>= 30), wall MS=$MS ms" test "$CPUMS" -ge 30
check "run_hook CPU time not above wall time: CPUMS=$CPUMS <= MS=$MS + 20" test "$CPUMS" -le "$((MS + 20))"

# =========================================================================
echo "== 9. toolkit wrapper (cma_label_hook.sh) =="
rm -rf "$LABEL_SYNC_DIR"
mkdir -p "$HOME/.local/share/claude-multi-account/providers"
printf "CMA_PROVIDER_MODEL='deepseek-v4-pro'\nCMA_API_KEY='{canary_must_not_leak}'\n" >"$HOME/.local/share/claude-multi-account/providers/deepseek.env"
cat >"$T/wrap_test.sh" <<'EOS'
set -u
CALLS="$1"; : >"$CALLS"
cma_run()          { echo "run:${CLAUDE_CONFIG_DIR:-}:$*" >>"$CALLS"; return "${FAKE_RC:-0}"; }
cma_run_provider() { echo "prov:$*" >>"$CALLS"; return "${FAKE_RC:-0}"; }
source "$WRAPPER"; source "$WRAPPER"      # double-source MUST be idempotent
CLAUDE_CONFIG_DIR="$HOME/.claude-claude2" cma_run --resume abc; echo "rc=$?" >>"$CALLS"
echo "active1:$(jq -r .alias "$LABEL_SYNC_DIR/active.json")" >>"$CALLS"
FAKE_RC=7 cma_run_provider deepseek --force -p hi; echo "rc=$?" >>"$CALLS"
echo "active2:$(jq -r '.alias+":"+.model' "$LABEL_SYNC_DIR/active.json")" >>"$CALLS"
EOS
WRAPPER="$WRAPPER" bash "$T/wrap_test.sh" "$T/calls.txt" >"$T/wrap.out" 2>&1
check "wrapper sources cleanly" test -f "$WRAPPER"
eq "wrapper: native launch reached the real cma_run exactly once" "$(grep -c '^run:' "$T/calls.txt")" 1
eq "wrapper: args forwarded unchanged" "$(grep '^run:' "$T/calls.txt")" "run:$HOME/.claude-claude2:--resume abc"
eq "wrapper: native launch published alias_switch (active alias) BEFORE the real launcher ran" "$(grep '^active1:' "$T/calls.txt")" "active1:claude2"
eq "wrapper: provider launch published provider alias + REAL model from the registry" "$(grep '^active2:' "$T/calls.txt")" "active2:deepseek:deepseek-v4-pro"
eq "wrapper: provider launch reached the real cma_run_provider exactly once" "$(grep -c '^prov:' "$T/calls.txt")" 1
eq "wrapper: provider exit status propagated" "$(grep '^rc=' "$T/calls.txt" | tail -n1)" "rc=7"
check "wrapper never reads/prints the provider API key" bash -c "! grep -rq '{canary_must_not_leak}' '$T/wrap.out' '$T/calls.txt' '$LABEL_SYNC_DIR'"
# switch ordering: the native launch happened first and published claude2
WRAPPER="$WRAPPER" bash -c '
  set -u; cma_run(){ return 0; }; cma_run_provider(){ return 0; }; source "$WRAPPER"
  CLAUDE_CONFIG_DIR="$HOME/.claude-claude2" cma_run; jq -r .alias "$LABEL_SYNC_DIR/active.json"' >"$T/o2" 2>&1
eq "wrapper: native launch under .claude-claude2 sets active alias claude2" "$(tail -n1 "$T/o2")" claude2
# tooling absent => launch must still happen
WRAPPER="$WRAPPER" LABEL_SYNC_BIN="$T/emptybin" LABEL_SYNC_DISABLE=1 bash -c '
  set -u; cma_run(){ echo launched; return 3; }; source "$WRAPPER"; CLAUDE_CONFIG_DIR="$HOME/.claude-claude2" cma_run; echo "rc=$?"' >"$T/o3" 2>&1
check "wrapper: label tooling disabled/absent never blocks the launch" grep -q '^launched$' "$T/o3"
eq "wrapper: launch exit status preserved when tooling is absent" "$(tail -n1 "$T/o3")" "rc=3"

# =========================================================================
echo "== 10. installer =="
S="$T/inst"; mkdir -p "$S"
SETT="$S/.claude/settings.json"
mkdir -p "$S/.claude"
cat >"$SETT" <<'EOJ'
{
  "env": {"FOO": "bar"},
  "permissions": {"allow": ["Bash(ls:*)"]},
  "hooks": {
    "PreToolUse": [
      {"matcher": "*", "hooks": [{"type": "command", "command": "bash /opt/guard.sh"}]},
      {"matcher": "Agent|Task", "hooks": [{"type": "command", "command": "bash /opt/other-agent-hook.sh"}]}
    ],
    "Stop": [ {"hooks": [{"type": "command", "command": "echo stop-user-hook"}]} ]
  }
}
EOJ
# the renderer belongs to another stream: use the --render-path override pointing at a fixture
FIXREND="$T/fixture/render/statusline.sh"; mkdir -p "$(dirname "$FIXREND")"; printf '#!/usr/bin/env bash\necho x\n' >"$FIXREND"; chmod +x "$FIXREND"
mkdir -p "$S/submodules"; ln -s "$CROOT" "$S/submodules/constitution"
cp "$FIXREND" "$S/rendfix-statusline.sh"
IA=(bash "$INSTALLER" --project-root "$S" --constitution-root "$S/submodules/constitution" --render-path "$S/rendfix-statusline.sh" --force-statusline)
sha0="$(sha256sum "$SETT" | cut -d' ' -f1)"
"${IA[@]}" >"$T/dry.out" 2>&1; rc=$?
eq "dry-run (default) exit 0" "$rc" 0
eq "dry-run writes NOTHING (settings byte-identical)" "$(sha256sum "$SETT" | cut -d' ' -f1)" "$sha0"
check "dry-run left no backup file" bash -c "! ls '$S/.claude/'*.bak* >/dev/null 2>&1"
check "dry-run prints a unified diff" grep -q '^+++ ' "$T/dry.out"
check "dry-run diff mentions our SessionStart hook" grep -q 'label-sync-session-start.sh' "$T/dry.out"
"${IA[@]}" --dry-run >/dev/null 2>&1; eq "explicit --dry-run exit 0" "$?" 0
check "explicit --dry-run still writes nothing" test "$(sha256sum "$SETT" | cut -d' ' -f1)" = "$sha0"
"${IA[@]}" --apply >"$T/apply1.out" 2>&1; rc=$?
eq "apply exit 0" "$rc" 0
check "apply produced valid JSON" jq -e . "$SETT"
check "apply made a backup of the previous settings" bash -c "ls '$S/.claude/'settings.json.label-sync.bak.* >/dev/null 2>&1"
eq "unrelated key env preserved" "$(jq -c .env "$SETT")" '{"FOO":"bar"}'
eq "unrelated key permissions preserved" "$(jq -c .permissions "$SETT")" '{"allow":["Bash(ls:*)"]}'
check "unrelated PreToolUse * guard hook preserved" bash -c "jq -e '[.hooks.PreToolUse[].hooks[].command]|index(\"bash /opt/guard.sh\")' '$SETT' >/dev/null"
check "unrelated Agent|Task hook preserved" bash -c "jq -e '[.hooks.PreToolUse[].hooks[].command]|index(\"bash /opt/other-agent-hook.sh\")' '$SETT' >/dev/null"
check "unrelated Stop user hook preserved" bash -c "jq -e '[.hooks.Stop[].hooks[].command]|index(\"echo stop-user-hook\")' '$SETT' >/dev/null"
for ev in SessionStart UserPromptSubmit PreToolUse SubagentStart SubagentStop Stop SessionEnd; do
  check "event $ev wired" bash -c "jq -e '[.hooks.${ev}[].hooks[].command]|map(select(test(\"label-sync/hooks/label-sync-\")))|length>=1' '$SETT' >/dev/null"
done
check "PreToolUse label hook uses the Agent|Task matcher" bash -c "jq -e '[.hooks.PreToolUse[]|select(.hooks[].command|test(\"label-sync-agent-register\"))|.matcher]|.[0]==\"Agent|Task\"' '$SETT' >/dev/null"
check "statusLine wired to the renderer" bash -c "jq -e '.statusLine.command|test(\"statusline.sh\")' '$SETT' >/dev/null"
check "hook commands reference the constitution via \$CLAUDE_PROJECT_DIR (portable, never copied)" bash -c "jq -e '[.hooks.SessionStart[].hooks[].command]|map(select(test(\"label-sync-session-start\")))|.[0]|test(\"CLAUDE_PROJECT_DIR\")' '$SETT' >/dev/null"
check "PostModelSwitch NOT wired by default (opt-in; event unconfirmed in docs)" bash -c "jq -e '.hooks.PostModelSwitch == null' '$SETT' >/dev/null"
shaA="$(sha256sum "$SETT" | cut -d' ' -f1)"; nb1="$(ls "$S/.claude/" | grep -c 'label-sync.bak')"
"${IA[@]}" --apply >/dev/null 2>&1; "${IA[@]}" --apply >/dev/null 2>&1
eq "apply x3 => byte-identical settings (idempotent)" "$(sha256sum "$SETT" | cut -d' ' -f1)" "$shaA"
eq "idempotent re-apply creates no extra backup" "$(ls "$S/.claude/" | grep -c 'label-sync.bak')" "$nb1"
eq "no duplicated entries: our SessionStart hook appears exactly once" "$(jq '[.hooks.SessionStart[].hooks[].command|select(test("label-sync-session-start"))]|length' "$SETT")" 1
eq "no duplicated entries: total label-sync hook commands" "$(jq '[.. | objects | select(has("command")) | .command | select(test("label-sync/hooks/label-sync-"))]|length' "$SETT")" 7
"${IA[@]}" --apply --with-model-switch >/dev/null 2>&1
check "--with-model-switch wires PostModelSwitch" bash -c "jq -e '[.hooks.PostModelSwitch[].hooks[].command]|map(select(test(\"label-sync-model-switch\")))|length==1' '$SETT' >/dev/null"
# invalid JSON refused
BAD="$T/bad"; mkdir -p "$BAD/.claude"; printf '{ "hooks": { oops ' >"$BAD/.claude/settings.json"; shab="$(sha256sum "$BAD/.claude/settings.json" | cut -d' ' -f1)"
bash "$INSTALLER" --project-root "$BAD" --render-path "$FIXREND" --apply >"$T/bad.out" 2>&1; eq "invalid JSON refused (exit 1)" "$?" 1
eq "invalid JSON file left byte-identical" "$(sha256sum "$BAD/.claude/settings.json" | cut -d' ' -f1)" "$shab"
check "invalid JSON: no backup/temp litter" bash -c "[ \"\$(ls -A '$BAD/.claude' | wc -l)\" = 1 ]"
check "invalid JSON refusal message names the file" grep -q 'settings.json' "$T/bad.out"
bash "$INSTALLER" --project-root "$BAD" --render-path "$FIXREND" >/dev/null 2>&1; eq "invalid JSON refused in dry-run too (exit 1)" "$?" 1
# fresh project: creates the file
FRESH="$T/fresh"; mkdir -p "$FRESH"
bash "$INSTALLER" --project-root "$FRESH" --render-path "$FIXREND" --apply >/dev/null 2>&1; eq "fresh project apply exit 0" "$?" 0
check "fresh project: settings.json created and valid" jq -e '.hooks.SessionStart' "$FRESH/.claude/settings.json"
bash "$INSTALLER" --project-root "$T/fresh2" --render-path "$FIXREND" >/dev/null 2>&1
check "dry-run on a fresh project creates nothing" test ! -e "$T/fresh2"
# existing different statusLine is preserved
SL="$T/sl"; mkdir -p "$SL/.claude"; echo '{"statusLine":{"type":"command","command":"my-own-statusline"}}' >"$SL/.claude/settings.json"
bash "$INSTALLER" --project-root "$SL" --render-path "$FIXREND" --force-statusline --apply >"$T/sl.out" 2>&1
eq "existing foreign statusLine NOT clobbered" "$(jq -r .statusLine.command "$SL/.claude/settings.json")" my-own-statusline
check "foreign statusLine reported honestly" grep -qi 'statusLine' "$T/sl.out"
# missing renderer at apply time => clear message, exit 2, nothing written
NR="$T/nr"; mkdir -p "$NR"
bash "$INSTALLER" --project-root "$NR" --render-path "$T/does/not/exist.sh" --force-statusline --apply >"$T/nr.out" 2>&1; eq "missing renderer at --apply => exit 2" "$?" 2
check "missing renderer: clear message names the path" grep -q 'does/not/exist.sh' "$T/nr.out"
check "missing renderer: nothing written" test ! -e "$NR/.claude/settings.json"
bash "$INSTALLER" --project-root "$NR" --render-path "$T/does/not/exist.sh" --force-statusline >/dev/null 2>&1; eq "missing renderer in DRY-RUN is only a note (exit 0)" "$?" 0
bash "$INSTALLER" --project-root "$NR" --render-path "$T/does/not/exist.sh" --no-statusline --apply >/dev/null 2>&1; eq "--no-statusline wires hooks without the renderer (exit 0)" "$?" 0
check "--no-statusline: hooks present, statusLine absent" bash -c "jq -e '.hooks.SessionStart and (.statusLine==null)' '$NR/.claude/settings.json' >/dev/null"
# --home isolation (user scope)
UH="$T/userhome"; mkdir -p "$UH"; realhome_before="$(ls -A "$HOME" | sort | tr '\n' ' ')"
bash "$INSTALLER" --scope user --home "$UH" --render-path "$FIXREND" --apply >"$T/uh.out" 2>&1; eq "user scope with --home exit 0" "$?" 0
check "user scope wrote under --home/.claude/settings.json" jq -e '.hooks.SessionStart' "$UH/.claude/settings.json"
check "user scope uses absolute hook paths" bash -c "jq -e '[.hooks.SessionStart[].hooks[].command]|.[0]|contains(\"$CROOT\")' '$UH/.claude/settings.json' >/dev/null"
eq "--home isolation: the process HOME was not written" "$(ls -A "$HOME" | sort | tr '\n' ' ')" "$realhome_before"
CD="$T/cfgdir"; mkdir -p "$CD"
bash "$INSTALLER" --scope user --config-dir "$CD" --render-path "$FIXREND" --apply >/dev/null 2>&1
check "--config-dir targets <dir>/settings.json" jq -e '.hooks.Stop' "$CD/settings.json"
# platforms
bash "$INSTALLER" --project-root "$T/pl" --platform all --render-path "$FIXREND" >"$T/pl.out" 2>&1; eq "--platform all dry-run exit 0" "$?" 0
check "--platform all reports non-Claude platforms honestly" grep -qiE 'opencode|gemini|qwen' "$T/pl.out"
bash "$INSTALLER" --project-root "$T/pl" --platform bogus >/dev/null 2>&1; eq "unknown platform => usage exit 2" "$?" 2
# rollback instruction: restoring the backup yields the original
cp "$SETT" "$T/after.json"; bk="$(ls "$S/.claude/"settings.json.label-sync.bak.* | head -n1)"
check "backup is the pre-install original (no label-sync hooks inside)" bash -c "! grep -q label-sync '$bk'"
"${IA[@]}" --uninstall --apply >"$T/un.out" 2>&1; eq "--uninstall --apply exit 0" "$?" 0
eq "--uninstall removes every label-sync hook" "$(jq '[.. | objects | select(has("command")) | .command | select(test("label-sync/hooks/label-sync-"))]|length' "$SETT")" 0
check "--uninstall keeps unrelated hooks" bash -c "jq -e '[.hooks.PreToolUse[].hooks[].command]|index(\"bash /opt/guard.sh\")' '$SETT' >/dev/null"
check "--uninstall removes our statusLine" bash -c "jq -e '.statusLine==null' '$SETT' >/dev/null"

# =========================================================================
echo "== 11. post_update_hook.sh wiring (default NON-destructive) =="
FC="$T/fakeconst"; mkdir -p "$FC/scripts/label-sync/hooks" "$FC/scripts/multitrack" "$FC/docs"
cp "$POSTHOOK" "$FC/scripts/post_update_hook.sh"; with_hlib "$FC"
cp -r "$LS/hooks/." "$FC/scripts/label-sync/hooks/" 2>/dev/null
cp "$INSTALLER" "$FC/scripts/label-sync/install_label_sync.sh" 2>/dev/null
mkdir -p "$FC/scripts/label-sync/render"; cp "$FIXREND" "$FC/scripts/label-sync/render/statusline.sh"
echo '# c' >"$FC/Constitution.md"
( cd "$FC" && git init -q -b main && git add -A && git -c user.email=t@t -c user.name=t commit -q -m base \
  && echo '# touched' >>scripts/label-sync/hooks/label-sync-lib.sh && git add -A && git -c user.email=t@t -c user.name=t commit -q -m change )
PR="$T/consumer"; mkdir -p "$PR/.claude"
echo '{"env":{"K":"v"}}' >"$PR/.claude/settings.json"; shp="$(sha256sum "$PR/.claude/settings.json" | cut -d' ' -f1)"
( cd "$PR" && CONST_DIR="$FC" PROJECT_ROOT="$PR" bash "$FC/scripts/post_update_hook.sh" ) >"$T/ph1.out" 2>&1; rc=$?
check "post-update (default mode) finished" test "$rc" -le 1
eq "post-update default mode did NOT modify the consumer settings (non-destructive)" "$(sha256sum "$PR/.claude/settings.json" | cut -d' ' -f1)" "$shp"
check "post-update default mode RECORDED what would be wired" grep -qi 'label-sync' "$T/ph1.out"
check "post-update default mode names the apply switch" grep -q 'LABEL_SYNC_AUTOWIRE=apply' "$T/ph1.out"
( cd "$PR" && CONST_DIR="$FC" PROJECT_ROOT="$PR" LABEL_SYNC_AUTOWIRE=apply bash "$FC/scripts/post_update_hook.sh" ) >"$T/ph2.out" 2>&1
check "post-update apply mode wired the hooks" jq -e '.hooks.SessionStart and .env.K=="v"' "$PR/.claude/settings.json"
shq="$(sha256sum "$PR/.claude/settings.json" | cut -d' ' -f1)"
( cd "$PR" && CONST_DIR="$FC" PROJECT_ROOT="$PR" LABEL_SYNC_AUTOWIRE=apply bash "$FC/scripts/post_update_hook.sh" ) >"$T/ph3.out" 2>&1
eq "post-update apply is idempotent" "$(sha256sum "$PR/.claude/settings.json" | cut -d' ' -f1)" "$shq"

# =========================================================================
echo "== 12. F3: ids from stdin are validated — no path traversal, no rm -rf of a stdin path =="
rm -rf "$LABEL_SYNC_DIR"; export CLAUDE_CONFIG_DIR="$CFG1"
mkdir -p "$T/victim/keep"; echo precious >"$T/victim/keep/file"
EVIL='../../../victim/keep'
for scr in session-start prompt stop session-end; do
  run_hook "label-sync-$scr.sh" "$(jq -nc --arg s "$EVIL" --arg cwd "$PROJ" '{session_id:$s,cwd:$cwd,prompt:"p"}')"
  eq "F3 $scr: traversal session_id => exit 0" "$RC" 0
done
check "F3 session-end with a traversal session_id leaves the victim dir intact" test -f "$T/victim/keep/file"
check "F3 no session entity registered for a traversal id" bash -c "! '$CTL' list --json 2>/dev/null | jq -e '.entities[]|select(.session_id|test(\"victim\"))' >/dev/null"
# agent_id traversal on SubagentStart (would write agentmap/<agent_id> outside the state dir)
SID_OK="44444444-aaaa-bbbb-cccc-000000000004"
run_hook label-sync-agent-register.sh "$(jq -nc --arg s "$SID_OK" --arg cwd "$PROJ" '{session_id:$s,cwd:$cwd,tool_name:"Agent",tool_use_id:"toolu_F3",tool_input:{description:"(T1/main - claude1 - opus - ?) f3",subagent_type:"general-purpose"}}')"
run_hook label-sync-subagent-start.sh "$(jq -nc --arg s "$SID_OK" --arg cwd "$PROJ" '{session_id:$s,cwd:$cwd,agent_id:"../../../../f3_escape",agent_type:"general-purpose"}')"
eq "F3 subagent-start traversal agent_id => exit 0" "$RC" 0
check "F3 traversal agent_id wrote nothing outside the state dir" test ! -e "$T/f3_escape"
check "F3 traversal agent_id wrote nothing outside the state dir (2)" test ! -e "$LABEL_SYNC_DIR/f3_escape"
run_hook label-sync-subagent-stop.sh "$(jq -nc --arg s "$SID_OK" --arg cwd "$PROJ" '{session_id:$s,cwd:$cwd,agent_id:"../../../victim/keep/file"}')"
check "F3 subagent-stop traversal agent_id leaves the victim file" test -f "$T/victim/keep/file"
for bad in 'a b' $'a\nb' 'a/b' '..' "$(printf 'x%.0s' $(seq 1 129))" ''; do
  run_hook label-sync-session-start.sh "$(jq -nc --arg s "$bad" --arg cwd "$PROJ" '{session_id:$s,cwd:$cwd}')" CLAUDE_CODE_SESSION_ID=
  eq "F3 invalid session_id '${bad:0:12}' => exit 0" "$RC" 0
done
run_hook label-sync-session-start.sh "$(jq -nc --arg cwd "$PROJ" '{session_id:"a\u0000b",cwd:$cwd}')"
check "F3 NUL-bearing session_id registers nothing (not silently collapsed to 'ab')" bash -c "! '$CTL' get --id 'session:ab' >/dev/null 2>&1"
check "F3 newline-bearing session_id registers nothing" bash -c "[ \"\$('$CTL' list --json 2>/dev/null | jq --arg ok 'session:$SID_OK' '[.entities[]|select(.kind==\"session\" and .id!=\$ok)]|length')\" = 0 ]"
run_hook label-sync-session-start.sh "$(jq -nc --arg cwd "$PROJ" '{cwd:$cwd}')" CLAUDE_CODE_SESSION_ID='../../x'
check "F3 an invalid CLAUDE_CODE_SESSION_ID fallback is rejected too" bash -c "[ \"\$('$CTL' list --json 2>/dev/null | jq --arg ok 'session:$SID_OK' '[.entities[]|select(.kind==\"session\" and .id!=\$ok)]|length')\" = 0 ]"
check "F3 control needle: the legitimate session IS seen by the same list instrument" bash -c "'$CTL' list --json 2>/dev/null | jq -e --arg ok 'session:$SID_OK' '[.entities[]|select(.id==\$ok)]|length==1' >/dev/null"
printf '{"session_id":"../../../f3_rha_escape","prompt":"x"}' | LABEL_SYNC_REQUEST_LEDGER="$T/f3l/h.jsonl" LS_LEDGER_STATE="$T/f3st" bash "$HK/request_history_append.sh"
eq "F3 ledger helper: traversal sid => row still written (zero-loss), sid UNKNOWN" "$(jq -r .session_id "$T/f3l/h.jsonl" 2>/dev/null)" UNKNOWN
check "F3 ledger helper: traversal sid never names a dedupe-state file outside its dir" test ! -e "$T/f3_rha_escape"
check "F3 session-end source has no rm -rf" bash -c "! grep -q 'rm -rf' '$HK/label-sync-session-end.sh'"

# =========================================================================
echo "== 13. F1: two terminals on two aliases — each keeps ITS OWN alias through N alias_switch events =="
rm -rf "$LABEL_SYNC_DIR"
SA_ID="55555555-aaaa-bbbb-cccc-00000000000a"; SB_ID="55555555-aaaa-bbbb-cccc-00000000000b"
for pair in "claude1:$SA_ID:claude-opus-4-8" "claude2:$SB_ID:claude-sonnet-5"; do
  IFS=: read -r _al _sid _mo <<<"$pair"; mkdir -p "$HOME/.claude-$_al/projects/$slug"
  printf '{"type":"assistant","message":{"model":"%s"}}\n' "$_mo" >"$HOME/.claude-$_al/projects/$slug/$_sid.jsonl"
done
jA() { jq -nc --arg sid "$SA_ID" --arg cwd "$PROJ" --arg ev "$1" --argjson x "${2:-{\}}" '{session_id:$sid,cwd:$cwd,hook_event_name:$ev}+$x'; }
jB() { jq -nc --arg sid "$SB_ID" --arg cwd "$PROJ" --arg ev "$1" --argjson x "${2:-{\}}" '{session_id:$sid,cwd:$cwd,hook_event_name:$ev}+$x'; }
# the launcher publishes alias_switch BEFORE each session starts (exactly what cma_label_hook.sh does)
WRAPPER="$WRAPPER" bash -c 'cma_run(){ :; }; source "$WRAPPER"; CLAUDE_CONFIG_DIR="$HOME/.claude-claude1" cma_run' >/dev/null 2>&1
run_hook label-sync-session-start.sh "$(jA SessionStart '{"source":"startup"}')" CLAUDE_CONFIG_DIR="$HOME/.claude-claude1"
run_hook label-sync-agent-register.sh "$(jA PreToolUse '{"tool_name":"Agent","tool_use_id":"toolu_FA","tool_input":{"description":"(T1/main - ? - ? - ?) child of A"}}')" CLAUDE_CONFIG_DIR="$HOME/.claude-claude1"
WRAPPER="$WRAPPER" bash -c 'cma_run(){ :; }; source "$WRAPPER"; CLAUDE_CONFIG_DIR="$HOME/.claude-claude2" cma_run' >/dev/null 2>&1
run_hook label-sync-session-start.sh "$(jB SessionStart '{"source":"startup"}')" CLAUDE_CONFIG_DIR="$HOME/.claude-claude2"
eq "F1 the second launch DID flip the operator-global active alias (control)" "$(jq -r .alias "$LABEL_SYNC_DIR/active.json")" claude2
RENDER="$LS/render/statusline.sh"
f1_check() { # tag
  local want a b ctx
  for pair in "A:$SA_ID:claude1" "B:$SB_ID:claude2"; do
    IFS=: read -r _t _sid want <<<"$pair"
    eq "F1[$1] session $_t entity alias" "$(field "session:$_sid" alias)" "$want"
    # WP6: the context line is delta-only; drop this session's last-emitted record so the content of the label is asserted every time
    rm -f -- "${LABEL_SYNC_DIR:?}/hooks/lastctx/${_sid:?}"
    if [ "$_t" = A ]; then run_hook label-sync-prompt.sh "$(jA UserPromptSubmit "{\"prompt\":\"f1 $1 A\"}")" CLAUDE_CONFIG_DIR="$HOME/.claude-claude1"
    else run_hook label-sync-prompt.sh "$(jB UserPromptSubmit "{\"prompt\":\"f1 $1 B\"}")" CLAUDE_CONFIG_DIR="$HOME/.claude-claude2"; fi
    ctx="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.additionalContext // empty' 2>/dev/null)"
    case "$ctx" in *" - $want - "*) r=0 ;; *) r=1 ;; esac
    ok "F1[$1] session $_t additionalContext carries ITS OWN alias $want (got: ${ctx:0:90})" $r
    if [ -f "$RENDER" ]; then
      a="$(jq -nc --arg s "$_sid" --arg c "$PROJ" '{session_id:$s,cwd:$c,workspace:{current_dir:$c}}' | bash "$RENDER" 2>/dev/null | head -n1)"
      case "$a" in *" - $want - "*) r=0 ;; *) r=1 ;; esac
      ok "F1[$1] session $_t statusline shows ITS OWN alias $want (got: ${a:0:90})" $r
    fi
  done
  eq "F1[$1] alias-less child of A inherits A's alias" "$(field subagent:toolu_FA alias)" claude1
}
f1_check init
n=0
for sw in "claude3 --model haiku" "claude1" "claude2 --model sonnet --effort high" "deepseek --model deepseek-v4-pro" "claude4"; do
  n=$((n+1)); bash "$HK/label-sync-alias-switch.sh" $sw >/dev/null 2>&1
  f1_check "switch$n:${sw%% *}"
done
"$CTL" register --id f1root --kind agent --pid $$ >/dev/null
eq "F1 control: an alias-less root DOES follow the last switch" "$(field f1root alias)" claude4

echo "== 13b. F9: hooks bound the writer-lock wait (--lock-timeout 500ms) and leave no orphan labelctl =="
command -v flock >/dev/null 2>&1 && have_flock=1 || have_flock=""
if [ -n "$have_flock" ]; then
  mkdir -p "$LABEL_SYNC_DIR"; : >>"$LABEL_SYNC_DIR/lock"
  ( flock "$LABEL_SYNC_DIR/lock" sleep 7 ) & HOLD=$!
  sleep 0.3
  run_hook label-sync-prompt.sh "$(jA UserPromptSubmit '{"prompt":"f9 lock held"}')" CLAUDE_CONFIG_DIR="$HOME/.claude-claude1"
  eq "F9 prompt hook with the writer lock held: exit 0" "$RC" 0
  [ "$MS" -lt 1200 ]; ok "F9 prompt hook with the lock held returns within 1.2 s — ONE bounded wait (got ${MS} ms; core default 2 s per call)" $?
  run_hook label-sync-stop.sh "$(jA Stop '{}')" CLAUDE_CONFIG_DIR="$HOME/.claude-claude1"
  [ "$MS" -lt 1200 ]; ok "F9 Stop hook with the lock held returns within 1.2 s — no retry on a busy lock (got ${MS} ms)" $?
  ( printf '%s' "$(jA UserPromptSubmit '{"prompt":"f9 killed"}')" | CLAUDE_CONFIG_DIR="$HOME/.claude-claude1" exec bash "$HK/label-sync-prompt.sh" >/dev/null 2>&1 ) & HK_PID=$!
  sleep 0.15; kill -TERM "$HK_PID" 2>/dev/null; wait "$HK_PID" 2>/dev/null
  sleep 1.2
  left="$(pgrep -f "$LABEL_SYNC_BIN/labelctl" 2>/dev/null | wc -l | tr -d ' ')"
  eq "F9 a hook killed mid-call leaves no labelctl child running 1.2 s later" "$left" 0
  wait "$HOLD" 2>/dev/null
  check "F9 hooks pass --lock-timeout to every labelctl call (lib)" grep -q -- '--lock-timeout' "$HK/label-sync-lib.sh"
else
  skip "F9 lock-held tests: flock(1) absent (honest skip, §11.4.3)" topology_unsupported
fi

# =========================================================================
echo "== 14. F4/F5: subagent pairing never guesses; every hook is idempotent under double firing =="
rm -rf "$LABEL_SYNC_DIR"; export CLAUDE_CONFIG_DIR="$CFG1"
SID="66666666-aaaa-bbbb-cccc-000000000006"; SE="session:$SID"; mk_cfg claude1 claude-opus-4-8 >/dev/null
PD="$LABEL_SYNC_DIR/hooks/pending/$SID"; AM="$LABEL_SYNC_DIR/hooks/agentmap"
disp() { # tuid type [agent_id-of-caller]
  local x; x="$(jq -nc --arg t "$1" --arg ty "$2" --arg a "${3:-}" '{tool_name:"Agent",tool_use_id:$t,tool_input:{description:"(T1/main - claude1 - opus - ?) d",subagent_type:$ty}}+(if $a=="" then {} else {agent_id:$a} end)')"
  run_hook label-sync-agent-register.sh "$(j PreToolUse "$x")"
}
start() { run_hook label-sync-subagent-start.sh "$(j SubagentStart "$(jq -nc --arg a "$1" --arg ty "$2" '{agent_id:$a,agent_type:$ty}')")"; }
stopa() { run_hook label-sync-subagent-stop.sh "$(j SubagentStop "$(jq -nc --arg a "$1" '{agent_id:$a}')")"; }
run_hook label-sync-session-start.sh "$(j SessionStart '{"source":"startup"}')"
# F5: PreToolUse fired twice (user + project scope) => one pending file keyed by tool_use_id, one entity
disp toolu_D1 general-purpose; disp toolu_D1 general-purpose
eq "F5 double PreToolUse => exactly one pending registration" "$(ls -1 "$PD" 2>/dev/null | wc -l | tr -d ' ')" 1
check "F5 the pending registration is keyed by tool_use_id" test -f "$PD/toolu_D1"
eq "F5 double PreToolUse => exactly one subagent entity" "$("$CTL" list --json | jq '[.entities[]|select(.kind=="subagent")]|length')" 1
start agent-D1 general-purpose
eq "F5 SubagentStart pairs the single candidate" "$(head -n1 "$AM/agent-D1" 2>/dev/null)" subagent:toolu_D1
disp toolu_D2 general-purpose
start agent-D1 general-purpose
eq "F5 a DOUBLE SubagentStart never re-pairs the agent to another pending registration" "$(head -n1 "$AM/agent-D1" 2>/dev/null)" subagent:toolu_D1
check "F5 ...and the other pending registration is still waiting" test -f "$PD/toolu_D2"
stopa agent-D1; stopa agent-D1
eq "F5 double SubagentStop: exit 0 and the entity is done" "$RC/$(field subagent:toolu_D1 state)" "0/done"
eq "F5 double SubagentStop never touches the other registration" "$(field subagent:toolu_D2 state)" running
# F4: >= 2 pending registrations of the same type => ambiguous, NOT paired
disp toolu_P2 general-purpose
start agent-X general-purpose
check "F4 two same-type pending registrations => the SubagentStart is NOT paired (no guess)" test ! -e "$AM/agent-X"
check "F4 ambiguous: both registrations stay pending" bash -c "[ -f '$PD/toolu_D2' ] && [ -f '$PD/toolu_P2' ]"
stopa agent-X
eq "F4 ambiguous: SubagentStop of the unpaired agent marks NEITHER done (D2)" "$(field subagent:toolu_D2 state)" running
eq "F4 ambiguous: SubagentStop of the unpaired agent marks NEITHER done (P2)" "$(field subagent:toolu_P2 state)" running
# different types disambiguate
disp toolu_E1 Explore
start agent-E Explore
eq "F4 a unique type match IS paired" "$(head -n1 "$AM/agent-E" 2>/dev/null)" subagent:toolu_E1
# nested dispatch from inside a paired subagent => parent is that subagent
disp toolu_N1 general-purpose agent-E
eq "nested dispatch (agent_id of a paired subagent) gets that subagent as parent" "$(field subagent:toolu_N1 parent_id)" subagent:toolu_E1
run_hook label-sync-stop.sh "$(j Stop '{}')"; run_hook label-sync-stop.sh "$(j Stop '{}')"
eq "F4 Stop (fired twice) cleans the ambiguous registrations: D2 done" "$(field subagent:toolu_D2 state)" done
eq "F4 Stop cleans the ambiguous registrations: P2 done" "$(field subagent:toolu_P2 state)" done
disp toolu_Z1 general-purpose
check "control needle: before SessionEnd an agentmap entry of this session IS visible" bash -c "grep -rqx '$SID' '$AM' 2>/dev/null"
run_hook label-sync-session-end.sh "$(j SessionEnd '{"reason":"other"}')"; run_hook label-sync-session-end.sh "$(j SessionEnd '{"reason":"other"}')"
eq "F5 double SessionEnd exit 0" "$RC" 0
check "SessionEnd removes the session's pending dir" test ! -e "$PD"
check "SessionEnd removes the session's agentmap entries" bash -c "! grep -rqx '$SID' '$AM' 2>/dev/null"
eq "SessionEnd marks the never-started registration done" "$(field subagent:toolu_Z1 state)" done

# =========================================================================
echo "== 15. F2/F7/F11: ledger — large prompts never lost, secrets redacted, failures visible, twin bounded =="
rm -rf "$LABEL_SYNC_DIR"; export CLAUDE_CONFIG_DIR="$CFG1"
SID="77777777-aaaa-bbbb-cccc-000000000007"; mk_cfg claude1 claude-opus-4-8 >/dev/null
LG="$T/f2/h.jsonl"; mkdir -p "$T/f2"
sha_of() { sha256sum "$1" | cut -d' ' -f1; }
for n in 131072 1048576 8388608; do
  python3 -c "import sys;n=int(sys.argv[1]);open(sys.argv[2],'w').write(('abcdefghij'*(n//10+1))[:n])" "$n" "$T/f2/p$n.txt"
  jq -nc --arg sid "$SID" --arg cwd "$PROJ" --rawfile p "$T/f2/p$n.txt" '{session_id:$sid,cwd:$cwd,hook_event_name:"UserPromptSubmit",prompt:$p}' >"$T/f2/j$n.json"
  b0="$(wc -l <"$LG" 2>/dev/null || echo 0)"; b0="${b0// /}"
  t0=$(date +%s%N)
  cat "$T/f2/j$n.json" | env LABEL_SYNC_REQUEST_LEDGER="$LG" bash "$HK/label-sync-prompt.sh" >/dev/null 2>&1; rc=$?
  t1=$(date +%s%N); ms=$(( (t1 - t0) / 1000000 ))
  echo "   (prompt of $n bytes through the hook via a pipe: ${ms} ms)"
  eq "F2 $n-byte prompt: hook exit 0" "$rc" 0
  eq "F2 $n-byte prompt: exactly one NEW ledger row" "$(( $(wc -l <"$LG" | tr -d ' ') - b0 ))" 1
  tail -n1 "$LG" | jq -j .prompt >"$T/f2/back$n.txt" 2>/dev/null
  eq "F2 $n-byte prompt stored byte-identical (sha256)" "$(sha_of "$T/f2/back$n.txt")" "$(sha_of "$T/f2/p$n.txt")"
  eq "F2 $n-byte prompt: prompt_bytes recorded" "$(tail -n1 "$LG" | jq -r .prompt_bytes)" "$n"
  [ "$ms" -lt 4000 ]; ok "F2 $n-byte prompt handled within 4 s (hook timeout is 5 s; got ${ms} ms)" $?
done
check "F2 no prompt temp file left behind" bash -c "! find '$LABEL_SYNC_DIR' -name '.prompt.*' | grep -q ."
# a failing row builder => a 'lost' row with sha256 + byte count, a counter, and stderr under LABEL_SYNC_DEBUG
mkdir -p "$T/fakebin"; printf '#!/usr/bin/env bash\nexit 9\n' >"$T/fakebin/perl"; chmod +x "$T/fakebin/perl"
printf 'lost probe text' >"$T/f2/lost.txt"
LGL="$T/f2/lost.jsonl"
jq -nc --arg sid "$SID" --rawfile p "$T/f2/lost.txt" '{session_id:$sid,prompt:$p}' \
  | env PATH="$T/fakebin:$PATH" LABEL_SYNC_REQUEST_LEDGER="$LGL" LS_LEDGER_STATE="$T/f2st" LABEL_SYNC_DEBUG=1 bash "$HK/request_history_append.sh" 2>"$T/f2/lost.err"
eq "F2 failing append => a 'lost' row is still appended" "$(jq -r .prompt_kind "$LGL" 2>/dev/null)" lost
eq "F2 lost row carries the prompt sha256" "$(jq -r .prompt_sha256 "$LGL" 2>/dev/null)" "$(sha_of "$T/f2/lost.txt")"
eq "F2 lost row carries the byte count" "$(jq -r .prompt_bytes "$LGL" 2>/dev/null)" 15
eq "F2 lost row: failure counter incremented" "$(cat "$T/f2st/ledger-failures.count" 2>/dev/null)" 1
check "F2 lost row: failure visible on stderr under LABEL_SYNC_DEBUG=1" grep -qi 'lost' "$T/f2/lost.err"
check "F2 lost row: the prompt text itself is not in the lost row" bash -c "! grep -q 'lost probe text' '$LGL'"
# no redactor available => the text is WITHHELD (never written unredacted), traced row + counter
mkdir -p "$T/noperl"; for tl in jq sha256sum wc mkdir rm cat flock; do p_="$(command -v "$tl" 2>/dev/null)" && ln -sf "$p_" "$T/noperl/$tl"; done
jq -nc --arg sid "$SID" '{session_id:$sid,prompt:"password=hunter3 withheld probe"}' \
  | env PATH="$T/noperl" LABEL_SYNC_REQUEST_LEDGER="$T/f2/wh.jsonl" LS_LEDGER_STATE="$T/f2wh" "$BASH" "$HK/request_history_append.sh"
eq "F7 no perl => row prompt_kind withheld" "$(jq -r .prompt_kind "$T/f2/wh.jsonl" 2>/dev/null)" withheld
check "F7 withheld row never contains the unredacted text" bash -c "! grep -q hunter3 '$T/f2/wh.jsonl'"
eq "F7 withheld counted as a ledger failure" "$(cat "$T/f2wh/ledger-failures.count" 2>/dev/null)" 1
# oversize policy: above LABEL_SYNC_LEDGER_MAX_BYTES the text is not stored, a traced row is
head -c 2000 "$T/f2/p131072.txt" >"$T/f2/big.txt"
jq -nc --arg sid "$SID" --rawfile p "$T/f2/big.txt" '{session_id:$sid,prompt:$p}' \
  | env LABEL_SYNC_REQUEST_LEDGER="$T/f2/over.jsonl" LS_LEDGER_STATE="$T/f2st" LABEL_SYNC_LEDGER_MAX_BYTES=1000 bash "$HK/request_history_append.sh"
eq "F2 oversize prompt => row prompt_kind oversize" "$(jq -r .prompt_kind "$T/f2/over.jsonl" 2>/dev/null)" oversize
eq "F2 oversize row: sha256 recorded" "$(jq -r .prompt_sha256 "$T/f2/over.jsonl" 2>/dev/null)" "$(sha_of "$T/f2/big.txt")"
eq "F2 oversize row: no text stored" "$(jq -r '.prompt' "$T/f2/over.jsonl" 2>/dev/null)" null
# F7 redaction before append
SEC=$'deploy with ghp_ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghij and glpat-abcdefghijklmnopqrst12\nslack xoxb-1234567890-abcdefghij aws AKIAABCDEFGHIJKLMNOP\nkey sk-ant-api03-abcdefghijklmnopqrstuvwxyz password=hunter2 keep-this-text\n-----BEGIN OPENSSH PRIVATE KEY-----\nb3BlbnNzaC1rZXktdjEAAAA\n-----END OPENSSH PRIVATE KEY-----\ntail'
jq -nc --arg sid "$SID" --arg p "$SEC" '{session_id:$sid,prompt:$p}' \
  | env LABEL_SYNC_REQUEST_LEDGER="$T/f2/sec.jsonl" LS_LEDGER_STATE="$T/f2st" bash "$HK/request_history_append.sh"
for needle in ghp_ABCDEFGHIJ glpat-abcdefghij xoxb-1234567890 AKIAABCDEFGHIJKLMNOP sk-ant-api03-abc hunter2 b3BlbnNzaC1rZXktdjEAAAA; do
  check "F7 secret '$needle' NOT stored in the ledger" bash -c "! grep -qF -- '$needle' '$T/f2/sec.jsonl'"
done
check "F7 control needle: non-secret text IS stored (the grep instrument can see the row)" grep -qF 'keep-this-text' "$T/f2/sec.jsonl"
eq "F7 redaction count recorded" "$(jq -r .redactions "$T/f2/sec.jsonl" 2>/dev/null)" 7
eq "F7 redacted row is labelled verbatim-redacted" "$(jq -r .prompt_kind "$T/f2/sec.jsonl" 2>/dev/null)" verbatim-redacted
check "F7 dedupe state stores a hash, never the prompt text" bash -c "! grep -rq 'hunter2' '$T/f2st'"
# F11 dedupe is per session (two sessions, same text, inside the window => two rows)
for s2 in 88888888-aaaa-0001 88888888-aaaa-0002; do
  jq -nc --arg sid "$s2" '{session_id:$sid,prompt:"same text two sessions"}' | env LABEL_SYNC_REQUEST_LEDGER="$T/f2/two.jsonl" LS_LEDGER_STATE="$T/f2st" bash "$HK/request_history_append.sh"
done
eq "F11 the same prompt from two DIFFERENT sessions inside the window => two rows" "$(wc -l <"$T/f2/two.jsonl" | tr -d ' ')" 2
# F11 markdown twin is bounded
MD2="$T/f2/md"; mkdir -p "$MD2"; { printf '# h\n<!-- label-sync:request-history:insert -->\n'; head -c 3000 "$T/f2/p131072.txt"; } >"$MD2/history.md"
shmd="$(sha_of "$MD2/history.md")"
jq -nc --arg sid "$SID" '{session_id:$sid,prompt:"md bound probe"}' | env LABEL_SYNC_REQUEST_LEDGER="$MD2/history.jsonl" LS_LEDGER_STATE="$T/f2st" LABEL_SYNC_LEDGER_MD_MAX=1000 bash "$HK/request_history_append.sh"
eq "F11 md twin larger than LABEL_SYNC_LEDGER_MD_MAX is NOT rewritten" "$(sha_of "$MD2/history.md")" "$shmd"
check "F11 ...while the jsonl row is still written" grep -q 'md bound probe' "$MD2/history.jsonl"
printf '# h\n<!-- label-sync:request-history:insert -->\n' >"$MD2/history.md"
jq -nc --arg sid "$SID" --rawfile p "$T/f2/p131072.txt" '{session_id:$sid,prompt:$p}' | env LABEL_SYNC_REQUEST_LEDGER="$MD2/history.jsonl" LS_LEDGER_STATE="$T/f2st" bash "$HK/request_history_append.sh"
sz="$(wc -c <"$MD2/history.md" | tr -d ' ')"
[ "$sz" -lt 10000 ]; ok "F11 md twin stores at most a bounded excerpt of a 128 KiB prompt (twin is $sz bytes)" $?
check "F11 md twin points at the full text in the jsonl" grep -qi 'truncated' "$MD2/history.md"

# =========================================================================
echo "== 16. F11: SessionStart's own 'model' field wins over the transcript lookup; toolkit wrapper is zsh-safe =="
rm -rf "$LABEL_SYNC_DIR"; export CLAUDE_CONFIG_DIR="$CFG1"
SID="99999999-aaaa-bbbb-cccc-000000000009"; mk_cfg claude1 claude-opus-4-8 >/dev/null
run_hook label-sync-session-start.sh "$(j SessionStart '{"source":"startup","model":"claude-haiku-4-5"}')"
eq "F11 SessionStart payload model (haiku) is used, not the transcript's (opus)" "$(field "session:$SID" model)" haiku
run_hook label-sync-session-start.sh "$(j SessionStart '{"source":"clear","model":{"id":"weird-object"}}')"
eq "F11 a non-string payload model is ignored (falls back to the derived model)" "$(field "session:$SID" model)" opus
check "F11 toolkit wrapper CODE (comments excluded) does not use 'declare -F' (a FLOAT typeset in zsh)" bash -c "! grep -v '^[[:space:]]*#' '$WRAPPER' | grep -q 'declare -F'"
check "F11 control needle: the same comment-stripping instrument DOES see code lines (typeset -f)" bash -c "grep -v '^[[:space:]]*#' '$WRAPPER' | grep -q 'typeset -f'"

# =========================================================================
echo "== 17. F6: post_update_hook.sh in a WORKTREE / non-git consumer never aborts before step 4c =="
FC6="$T/fakeconst6"; mkdir -p "$FC6/scripts/label-sync/hooks" "$FC6/scripts/hooks" "$FC6/scripts/label-sync/render"
cp "$POSTHOOK" "$FC6/scripts/post_update_hook.sh"; with_hlib "$FC6"
cp -r "$LS/hooks/." "$FC6/scripts/label-sync/hooks/"; cp "$INSTALLER" "$FC6/scripts/label-sync/install_label_sync.sh"
cp "$FIXREND" "$FC6/scripts/label-sync/render/statusline.sh"; echo '# c' >"$FC6/Constitution.md"
( cd "$FC6" && git init -q -b main && git add -A && git -c user.email=t@t -c user.name=t commit -q -m base \
  && printf '#!/bin/sh\nexit 0\n' >scripts/hooks/post-merge && printf '#!/bin/sh\necho suite\n' >scripts/hooks/test_label_sync_hooks.sh \
  && printf '#!/bin/sh\n' >scripts/hooks/guard-something.sh \
  && echo '# touched' >>scripts/label-sync/hooks/label-sync-lib.sh && git add -A && git -c user.email=t@t -c user.name=t commit -q -m change )
WTM="$T/wtmain"; mkdir -p "$WTM"
( cd "$WTM" && git init -q -b main && git -c user.email=t@t -c user.name=t commit -q --allow-empty -m init && git worktree add -q "$T/wtcons" -b wt ) >/dev/null 2>&1
check "F6 fixture: the consumer is a worktree (.git is a FILE, no .git/hooks dir)" bash -c "[ -f '$T/wtcons/.git' ] && [ ! -d '$T/wtcons/.git/hooks' ]"
HOOKS_DIR="$(cd "$T/wtcons" && git rev-parse --path-format=absolute --git-path hooks 2>/dev/null)"
( cd "$T/wtcons" && CONST_DIR="$FC6" PROJECT_ROOT="$T/wtcons" LABEL_SYNC_AUTOWIRE=apply bash "$FC6/scripts/post_update_hook.sh" ) >"$T/ph6.out" 2>&1; rc=$?
eq "F6 worktree consumer: post_update_hook exits 0" "$rc" 0
check "F6 worktree consumer: step 4c ran" grep -q 'STEP 4c' "$T/ph6.out"
check "F6 worktree consumer: the run reached step 5 and the summary" bash -c "grep -q 'STEP 5' '$T/ph6.out' && grep -q 'Post-update hook completed' '$T/ph6.out'"
check "F6 worktree consumer: label-sync hooks were wired" jq -e '.hooks.SessionStart' "$T/wtcons/.claude/settings.json"
check "F6 a real git hook name (post-merge) is installed into git's hooks path ($HOOKS_DIR)" test -x "$HOOKS_DIR/post-merge"
check "F6 a NON-hook file (test_label_sync_hooks.sh) is NOT copied into the hooks dir" test ! -e "$HOOKS_DIR/test_label_sync_hooks.sh"
check "F6 a NON-hook file (guard-*.sh) is NOT copied into the hooks dir" test ! -e "$HOOKS_DIR/guard-something.sh"
NG="$T/nogit"; mkdir -p "$NG"
( cd "$NG" && CONST_DIR="$FC6" PROJECT_ROOT="$NG" LABEL_SYNC_AUTOWIRE=apply bash "$FC6/scripts/post_update_hook.sh" ) >"$T/ph7.out" 2>&1; rc=$?
eq "F6 non-git consumer: post_update_hook exits 0 (missing hooks dir is a warning, not an abort)" "$rc" 0
check "F6 non-git consumer: step 4c still ran" grep -q 'STEP 4c' "$T/ph7.out"
# step 4c itself never aborts the hook, even when the installer refuses
BADC="$T/badcons"; mkdir -p "$BADC/.claude"; printf '{ broken' >"$BADC/.claude/settings.json"
( cd "$BADC" && CONST_DIR="$FC6" PROJECT_ROOT="$BADC" LABEL_SYNC_AUTOWIRE=apply bash "$FC6/scripts/post_update_hook.sh" ) >"$T/ph8.out" 2>&1; rc=$?
check "F6 installer refusal inside step 4c is reported as a warning" grep -q 'install_label_sync.sh exited' "$T/ph8.out"
check "R01 ...and that warning survives the step subshell into the SUMMARY's Warnings list" grep -q -- '^    - install_label_sync.sh exited' "$T/ph8.out"
check "F6 ...and the hook still reaches step 5 (step 4c never aborts the run)" grep -q 'STEP 5' "$T/ph8.out"
eq "R1 a refused label-sync install is a WARNING, not a failed step (hook exit 0)" "$rc" 0
check "R1 ...no 'step install_label_sync FAILED' line" bash -c '! grep -q "step install_label_sync FAILED" "$1"' _ "$T/ph8.out"
# step 4b (action-plugin wiring) with its installer ABSENT must never abort the
# hook before step 4c: under `set -e` a non-zero return from step 4b used to
# end the WHOLE run, so label-sync was never (re-)wired (FIX-B2 finding).
FC4B="$T/fakeconst4b"; mkdir -p "$FC4B/scripts/label-sync/hooks" "$FC4B/scripts/label-sync/render" "$FC4B/actions"
cp "$POSTHOOK" "$FC4B/scripts/post_update_hook.sh"; with_hlib "$FC4B"
cp -r "$LS/hooks/." "$FC4B/scripts/label-sync/hooks/"; cp "$INSTALLER" "$FC4B/scripts/label-sync/install_label_sync.sh"
cp "$FIXREND" "$FC4B/scripts/label-sync/render/statusline.sh"; echo '# c' >"$FC4B/Constitution.md"
( cd "$FC4B" && git init -q -b main && git add -A && git -c user.email=t@t -c user.name=t commit -q -m base \
  && echo 'row: x' >actions/registry.yaml && echo '# touched' >>scripts/label-sync/hooks/label-sync-lib.sh \
  && git add -A && git -c user.email=t@t -c user.name=t commit -q -m change )
check "4b fixture: install_cli_agent_plugins.sh is ABSENT" test ! -e "$FC4B/scripts/install_cli_agent_plugins.sh"
C4B="$T/cons4b"; mkdir -p "$C4B/.claude"; echo '{}' >"$C4B/.claude/settings.json"
( cd "$C4B" && CONST_DIR="$FC4B" PROJECT_ROOT="$C4B" LABEL_SYNC_AUTOWIRE=apply bash "$FC4B/scripts/post_update_hook.sh" ) >"$T/ph9.out" 2>&1; rc=$?
check "4b missing installer: step 4b actually ran (control needle)" grep -q 'STEP 4b' "$T/ph9.out"
check "4b missing installer is reported as a warning" grep -Eq 'install_cli_agent_plugins.sh (missing|not part of this checkout)' "$T/ph9.out"
eq "4b missing installer: post_update_hook exits 0" "$rc" 0
# SC-09 contract: an installer absent from a checkout that never tracked it is an
# honest WARNING (this fixture is a minimal fake constitution). The DEFECT class is
# reserved for an installer HEAD TRACKS but the checkout does not have — proved in
# tests/test_post_update_agent_wiring_defect.sh, which builds exactly that state.
check "4b ...and it is classified WARNING, not DEFECT (no defect line, no exit 3)" bash -c '! grep -q "Defects (" "$1"' _ "$T/ph9.out"
check "4b missing installer: step 4c STILL ran" grep -q 'STEP 4c' "$T/ph9.out"
check "4b missing installer: label-sync hooks were still wired by step 4c" jq -e '.hooks.SessionStart' "$C4B/.claude/settings.json"
check "4b missing installer: the run reached step 5" grep -q 'STEP 5' "$T/ph9.out"

# =========================================================================
echo "== 18. F8/F5/F7: installer edge cases =="
I8="$T/i8"; mkdir -p "$I8/.claude"; R8=(--render-path "$FIXREND")
OLDCMD="FOO=1 BAR='x y' bash \"/old/place/scripts/label-sync/hooks/label-sync-prompt.sh\""
jq -n --arg c "$OLDCMD" '{hooks:{UserPromptSubmit:[{hooks:[{type:"command",command:$c,timeout:30,async:true}]}]}}' >"$I8/.claude/settings.json"
chmod 644 "$I8/.claude/settings.json"
bash "$INSTALLER" --project-root "$I8" "${R8[@]}" --apply >"$T/i8.out" 2>&1; eq "F8 apply over an operator-customised entry: exit 0" "$?" 0
P8="$(jq -c '[.hooks.UserPromptSubmit[].hooks[]|select(.command|test("label-sync-prompt"))]' "$I8/.claude/settings.json")"
eq "F8 refreshed entry count stays 1" "$(printf '%s' "$P8" | jq length)" 1
eq "F8 operator-set timeout (30) preserved on refresh" "$(printf '%s' "$P8" | jq -r '.[0].timeout')" 30
eq "F8 operator extra key preserved on refresh" "$(printf '%s' "$P8" | jq -r '.[0].async')" true
case "$(printf '%s' "$P8" | jq -r '.[0].command')" in "FOO=1 BAR='x y' bash \"$CROOT/scripts/label-sync/hooks/label-sync-prompt.sh\"") r=0 ;; *) r=1 ;; esac
ok "F8 operator env prefix preserved, path refreshed (got: $(printf '%s' "$P8" | jq -r '.[0].command' | cut -c1-90))" $r
eq "F8 file mode 0644 preserved (not silently tightened/loosened)" "$(stat -c %a "$I8/.claude/settings.json")" 644
# symlinked settings.json stays a symlink; the TARGET is written
I8S="$T/i8s"; mkdir -p "$I8S/.claude" "$T/i8real"; echo '{"env":{"Q":"1"}}' >"$T/i8real/settings.json"; chmod 640 "$T/i8real/settings.json"
ln -s "$T/i8real/settings.json" "$I8S/.claude/settings.json"
bash "$INSTALLER" --project-root "$I8S" "${R8[@]}" --apply >/dev/null 2>&1; eq "F8 symlinked settings: apply exit 0" "$?" 0
check "F8 symlinked settings.json is STILL a symlink" test -L "$I8S/.claude/settings.json"
check "F8 the symlink TARGET carries the wiring" jq -e '.hooks.SessionStart and .env.Q=="1"' "$T/i8real/settings.json"
eq "F8 the symlink target's mode (0640) preserved" "$(stat -c %a "$T/i8real/settings.json")" 640
# --with-model-switch when the script does not exist => rc 2, nothing written
FCM="$T/i8const"; mkdir -p "$FCM/scripts/label-sync/hooks"; cp "$LS/hooks/"*.sh "$FCM/scripts/label-sync/hooks/"; rm -f "$FCM/scripts/label-sync/hooks/label-sync-model-switch.sh"
I8M="$T/i8m"; mkdir -p "$I8M"
bash "$INSTALLER" --project-root "$I8M" --constitution-root "$FCM" "${R8[@]}" --with-model-switch --apply >"$T/i8m.out" 2>&1; eq "F8 --with-model-switch with the script missing => exit 2" "$?" 2
check "F8 --with-model-switch missing script: nothing written" test ! -e "$I8M/.claude/settings.json"
# shell metacharacters in a path that ends up inside a hook command => refused
for evil in 'a$(touch x)b' 'a`id`b' 'a"b' 'a\b'; do
  EC="$T/evil/$evil"; mkdir -p "$EC/scripts/label-sync/hooks" 2>/dev/null; cp "$LS/hooks/"*.sh "$EC/scripts/label-sync/hooks/" 2>/dev/null
  I8E="$T/i8e"; rm -rf "$I8E"; mkdir -p "$I8E"
  bash "$INSTALLER" --project-root "$I8E" --constitution-root "$EC" "${R8[@]}" --apply >"$T/i8e.out" 2>&1; rc=$?
  eq "F8 constitution path with shell metacharacter ($evil) => exit 2" "$rc" 2
  check "F8 metacharacter path ($evil): nothing written" test ! -e "$I8E/.claude/settings.json"
  check "F8 metacharacter path ($evil): refused FOR the metacharacter (not another precondition)" grep -q 'shell metacharacter' "$T/i8e.out"
done
# project-scope statusLine needs --force-statusline (it overrides every contributor's own)
I8P="$T/i8p"; mkdir -p "$I8P"
bash "$INSTALLER" --project-root "$I8P" "${R8[@]}" --apply >"$T/i8p.out" 2>&1; eq "F8 project scope without --force-statusline: exit 0" "$?" 0
check "F8 project scope without --force-statusline: statusLine NOT written" jq -e '.statusLine==null and .hooks.SessionStart' "$I8P/.claude/settings.json"
check "F8 project scope without --force-statusline: warns and names the flag" grep -q -- '--force-statusline' "$T/i8p.out"
bash "$INSTALLER" --project-root "$I8P" "${R8[@]}" --force-statusline --apply >/dev/null 2>&1
check "F8 project scope WITH --force-statusline: statusLine written" jq -e '.statusLine.command|test("statusline")' "$I8P/.claude/settings.json"
# foreign statusLine survives --uninstall
I8F="$T/i8f"; mkdir -p "$I8F/.claude"; echo '{"statusLine":{"type":"command","command":"my-own"}}' >"$I8F/.claude/settings.json"
bash "$INSTALLER" --project-root "$I8F" "${R8[@]}" --apply >/dev/null 2>&1
bash "$INSTALLER" --project-root "$I8F" "${R8[@]}" --uninstall --apply >/dev/null 2>&1
eq "uninstall keeps a FOREIGN statusLine" "$(jq -r .statusLine.command "$I8F/.claude/settings.json")" my-own
# the read-modify-write holds a lock: a held lock => exit 2, nothing written
if [ -n "$have_flock" ]; then
  I8L="$T/i8l"; mkdir -p "$I8L/.claude"; echo '{}' >"$I8L/.claude/settings.json"; shl="$(sha256sum "$I8L/.claude/settings.json" | cut -d' ' -f1)"
  ( flock "$I8L/.claude" sleep 3 ) & LH=$!; sleep 0.3
  LABEL_SYNC_INSTALL_LOCK_WAIT=1 bash "$INSTALLER" --project-root "$I8L" "${R8[@]}" --apply >"$T/i8l.out" 2>&1; eq "F8 settings dir locked by another writer => exit 2" "$?" 2
  eq "F8 locked: settings untouched" "$(sha256sum "$I8L/.claude/settings.json" | cut -d' ' -f1)" "$shl"
  wait "$LH" 2>/dev/null
  bash "$INSTALLER" --project-root "$I8L" "${R8[@]}" --apply >/dev/null 2>&1; eq "F8 lock released => apply proceeds" "$?" 0
fi
# F5 both scopes: the other scope already carries label-sync hooks
U5="$T/u5home"; mkdir -p "$U5"; bash "$INSTALLER" --scope user --home "$U5" "${R8[@]}" --apply >/dev/null 2>&1
I5="$T/i5"; mkdir -p "$I5"
bash "$INSTALLER" --project-root "$I5" "${R8[@]}" --home "$U5" >"$T/i5.out" 2>&1; eq "F5 dry-run with the other scope wired: exit 0" "$?" 0
check "F5 dry-run WARNS that the user scope already carries label-sync hooks" grep -qi 'both scopes\|already carries label-sync' "$T/i5.out"
bash "$INSTALLER" --project-root "$I5" "${R8[@]}" --home "$U5" --apply >"$T/i5a.out" 2>&1; eq "F5 --apply refused while the other scope is wired (exit 2)" "$?" 2
check "F5 refused: nothing written" test ! -e "$I5/.claude/settings.json"
bash "$INSTALLER" --project-root "$I5" "${R8[@]}" --home "$U5" --allow-both-scopes --apply >/dev/null 2>&1; eq "F5 --allow-both-scopes overrides (exit 0)" "$?" 0
bash "$INSTALLER" --project-root "$I5" "${R8[@]}" --other-settings "$U5/.claude/settings.json" --scope user --settings "$T/i5other.json" --apply >"$T/i5b.out" 2>&1
eq "F5 --other-settings names the other scope explicitly (refused when wired)" "$?" 2
# F7 --request-ledger: opt-in path into settings env + warning when it would be committed
I7="$T/i7"; mkdir -p "$I7"; git -C "$I7" init -q -b main
bash "$INSTALLER" --project-root "$I7" "${R8[@]}" --request-ledger docs/requests/history.jsonl --apply >"$T/i7.out" 2>&1; eq "F7 --request-ledger apply exit 0" "$?" 0
eq "F7 --request-ledger writes env.LABEL_SYNC_REQUEST_LEDGER" "$(jq -r .env.LABEL_SYNC_REQUEST_LEDGER "$I7/.claude/settings.json")" docs/requests/history.jsonl
check "F7 warns: the ledger is inside a git work tree and NOT ignored (git add . would commit prompts)" grep -qi 'not git-ignored' "$T/i7.out"
printf 'docs/requests/history.jsonl\n' >"$I7/.gitignore"
bash "$INSTALLER" --project-root "$I7" "${R8[@]}" --request-ledger docs/requests/history.jsonl --apply >"$T/i7b.out" 2>&1
check "F7 no tracking warning once the ledger path is git-ignored" bash -c "! grep -qi 'not git-ignored' '$T/i7b.out'"

# =========================================================================
echo "== 19. review-2: branch names with ')' / '\"' / unicode / 200 chars; honest pinned wording; model switch survives the next prompt =="
rm -rf "$LABEL_SYNC_DIR"; unset LABEL_SYNC_REQUEST_LEDGER
SID="77777777-aaaa-bbbb-cccc-000000000077"
CFG2="$(mk_cfg claude2 claude-sonnet-5)"
LONGB="feat/$(printf 'x%.0s' $(seq 1 200))"
for br in 'fix(ui)' 'q"uote' 'größe-ünï' "$LONGB"; do
  tag="${br:0:12}"
  git -C "$PROJ" checkout -q -B "$br" 2>/dev/null; ok "F1[$tag] fixture branch checked out" $?
  run_hook label-sync-session-start.sh "$(j SessionStart '{"source":"startup"}')" CLAUDE_CONFIG_DIR="$CFG2"
  check "F1/F10[$tag] SessionStart output is valid JSON" bash -c "printf '%s' \"\$1\" | jq -e .hookSpecificOutput.additionalContext >/dev/null" _ "$OUT"
  ctx="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.additionalContext // empty' 2>/dev/null)"
  eq "F1[$tag] the derived alias is kept (not lost to a mis-split)" "$(field "session:$SID" alias)" claude2
  eq "F1[$tag] the session is pinned (follow_active false)" "$(ent "session:$SID" | jq -r .follow_active)" false
  case "$ctx" in *"pinned to the alias"*" "*|*"pinned to the alias"*) r=0 ;; *) r=1 ;; esac
  ok "F1[$tag] SessionStart says pinned only because it IS pinned (got: ${ctx:0:100})" $r
  bash "$HK/label-sync-alias-switch.sh" claude9 --model haiku >/dev/null 2>&1
  case "$(field "session:$SID" label)" in *" - claude2 - "*) r=0 ;; *) r=1 ;; esac
  ok "F1[$tag] after an alias switch the session still shows its own alias claude2" $r
  ( cd "$PROJ" && CLAUDE_CONFIG_DIR="$CFG2" "$CTL" register --id "drv-$RANDOM" --kind agent --derive >"$T/drv.out" 2>&1 ); rc=$?
  eq "F1[$tag] labelctl register --derive succeeds (was exit 2 on ')')" "$rc" 0
  case "$(cat "$T/drv.out")" in *" - claude2 - "*) r=0 ;; *) r=1 ;; esac
  ok "F1[$tag] --derive pins the derived alias (got: $(head -c 90 "$T/drv.out"))" $r
done
eq "F10 the '\"' in a branch survives the JSON escape (decoded additionalContext)" \
   "$(git -C "$PROJ" checkout -q -B 'q"uote' && run_hook label-sync-prompt.sh "$(j UserPromptSubmit '{"prompt":"q"}')" CLAUDE_CONFIG_DIR="$CFG2"; _c="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.additionalContext' 2>/dev/null)"; _m="$(grep -o 'q"uote' <<<"$_c")"; printf '%s' "${_m%%$'\n'*}")" 'q"uote'
git -C "$PROJ" checkout -q main
# a session whose alias CANNOT be derived follows — and SessionStart must say so
rm -rf "$LABEL_SYNC_DIR"
mkdir -p "$T/plaincfg"
run_hook label-sync-session-start.sh "$(j SessionStart '{"source":"startup"}')" CLAUDE_CONFIG_DIR="$T/plaincfg"
ctx="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.additionalContext // empty' 2>/dev/null)"
case "$ctx" in *pinned*) r=1 ;; *follows*) r=0 ;; *) r=1 ;; esac
ok "F1 an alias-less session is NOT reported pinned (got: ${ctx:0:120})" $r
eq "F1 control: that session really follows (follow_active true)" "$(ent "session:$SID" | jq -r .follow_active)" true
# F3: PostModelSwitch must survive the next prompt (transcript still shows the old model)
rm -rf "$LABEL_SYNC_DIR"
SID="88888888-aaaa-bbbb-cccc-000000000088"
CFG1="$(mk_cfg claude1 claude-opus-4-8)"; export CLAUDE_CONFIG_DIR="$CFG1"
TR="$CFG1/projects/$slug/$SID.jsonl"
run_hook label-sync-session-start.sh "$(j SessionStart '{"source":"startup"}')"
eq "F3 fixture: session starts on opus" "$(field "session:$SID" model)" opus
run_hook label-sync-model-switch.sh "$(j PostModelSwitch '{"to_model":"claude-sonnet-5","from_model":"claude-opus-4-8"}')"
eq "F3 PostModelSwitch sets sonnet" "$(field "session:$SID" model)" sonnet
run_hook label-sync-prompt.sh "$(j UserPromptSubmit '{"prompt":"after switch"}')"
eq "F3 the next prompt does NOT undo the switch from the pre-switch transcript" "$(field "session:$SID" model)" sonnet
ctx="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.additionalContext // empty' 2>/dev/null)"
case "$ctx" in *" - sonnet - "*) r=0 ;; *) r=1 ;; esac
ok "F3 additionalContext carries the switched model (got: ${ctx:0:100})" $r
run_hook label-sync-agent-register.sh "$(j PreToolUse '{"tool_name":"Agent","tool_use_id":"toolu_F3","tool_input":{"description":"(T1/main - claude1 - sonnet - ?) f3"}}')"
eq "F3 a re-asserting hook (agent register) keeps the switched model too" "$(field "session:$SID" model)" sonnet
SYN='{"parentUuid":"p1","isSidechain":false,"type":"assistant","uuid":"u1","message":{"id":"m1","container":null,"model":"<synthetic>","role":"assistant","stop_reason":"stop_sequence","type":"message","content":[{"type":"text","text":"API Error"}]},"isApiErrorMessage":true}'
printf '%s\n' "$SYN" >>"$TR"   # a real-shaped synthetic (API-error) assistant entry
run_hook label-sync-prompt.sh "$(j UserPromptSubmit '{"prompt":"synthetic entry"}')"
eq "R4 a '<synthetic>' assistant entry does NOT undo the recorded switch" "$(field "session:$SID" model)" sonnet
printf '{"type":"assistant","message":{"model":"claude-haiku-4-5"}}\n' >>"$TR"
run_hook label-sync-prompt.sh "$(j UserPromptSubmit '{"prompt":"newer entry"}')"
eq "F3 a NEWER assistant entry proves the live model (haiku) and wins" "$(field "session:$SID" model)" haiku
check "F3 the superseded switch record is removed" test ! -e "$LABEL_SYNC_DIR/hooks/modelswitch/$SID"
printf '%s\n' "$SYN" >>"$TR"
run_hook label-sync-prompt.sh "$(j UserPromptSubmit '{"prompt":"synthetic after real"}')"
eq "R4 the labeler skips a trailing '<synthetic>' entry (model stays haiku)" "$(field "session:$SID" model)" haiku
run_hook label-sync-model-switch.sh "$(j PostModelSwitch '{"to_model":"claude-opus-4-8"}')"
run_hook label-sync-session-end.sh "$(j SessionEnd '{"reason":"exit"}')"
check "F3 SessionEnd removes the switch record" test ! -e "$LABEL_SYNC_DIR/hooks/modelswitch/$SID"

# =========================================================================
echo "== 20. review-2 C/D/E/L: post_update_hook isolates steps, resolves MCP paths, runs the adapters step, syntax-checks label-sync scripts =="
C20="$T/c20"; FC20="$C20/constitution"
mkdir -p "$FC20/scripts/label-sync/hooks" "$FC20/scripts/label-sync/render" "$FC20/scripts/label-sync/mcp" "$FC20/scripts/label-sync/adapters" "$FC20/mcp"
cp "$POSTHOOK" "$FC20/scripts/post_update_hook.sh"; with_hlib "$FC20"
cp -r "$LS/hooks/." "$FC20/scripts/label-sync/hooks/"; cp "$INSTALLER" "$FC20/scripts/label-sync/install_label_sync.sh"
cp "$FIXREND" "$FC20/scripts/label-sync/render/statusline.sh"; echo '# c' >"$FC20/Constitution.md"
cp "$LS/mcp/label-mcp.sh" "$FC20/scripts/label-sync/mcp/"; cp "$CROOT/mcp/label-sync-mcp.json" "$FC20/mcp/"
cp -r "$LS/adapters/." "$FC20/scripts/label-sync/adapters/"
( cd "$FC20" && git init -q -b main && git add -A && git -c user.email=t@t -c user.name=t commit -q -m base \
  && printf '\n' >>mcp/label-sync-mcp.json && echo '# touched' >>scripts/label-sync/adapters/lib/adapter_lib.sh \
  && printf '{"mcpServers":{"spaced server":{"command":"scripts/label-sync/mcp/label-mcp.sh","args":[]}}}\n' >mcp/spaced.json \
  && printf '#!/usr/bin/env bash\nif then (\n' >scripts/label-sync/broken.sh \
  && printf '#!/usr/bin/env bash\nfi\n' >scripts/label-sync/broken2.sh \
  && git add -A && git -c user.email=t@t -c user.name=t commit -q -m change )
git -C "$C20" init -q -b main 2>/dev/null
printf '{ // a comment jq cannot parse\n  "mcpServers": {}\n}\n' >"$C20/.mcp.json"; shm="$(sha256sum "$C20/.mcp.json" | cut -d' ' -f1)"
mkdir -p "$T/home20"
( cd "$C20" && HOME="$T/home20" CONST_DIR="$FC20" PROJECT_ROOT="$C20" bash "$FC20/scripts/post_update_hook.sh" ) >"$T/ph20.out" 2>&1; rc=$?
eq "C an unparseable consumer .mcp.json: the hook still completes (exit 1 only for the planted syntax error)" "$rc" 1
for st in 'STEP 3' 'STEP 4:' 'STEP 4b' 'STEP 4c' 'STEP 4d' 'STEP 5' 'SUMMARY'; do
  check "C every step ran despite the bad .mcp.json: $st" grep -q "$st" "$T/ph20.out"
done
check "C the unparseable .mcp.json is reported as a warning" grep -q 'not a JSON object jq can parse' "$T/ph20.out"
eq "C the unparseable .mcp.json is left byte-identical" "$(sha256sum "$C20/.mcp.json" | cut -d' ' -f1)" "$shm"
check "L a label-sync script with a syntax error is caught by step 5" grep -q 'SYNTAX ERROR in .*broken.sh' "$T/ph20.out"
check "R1 step 5 keeps going after a syntax error: the SECOND broken script is reported too" grep -q 'SYNTAX ERROR in .*broken2.sh' "$T/ph20.out"
check "R1 a recorded syntax error does not end validate_scripts as FAILED" bash -c '! grep -q "step validate_scripts FAILED" "$1"' _ "$T/ph20.out"
check "E step 4d ran install_adapters.sh in DRY-RUN by default" grep -q 'install_adapters.sh --dry-run' "$T/ph20.out"
eq "E the default adapters step wrote NOTHING into the user's home" "$(find "$T/home20" -mindepth 1 | wc -l)" 0
printf '{}\n' >"$C20/.mcp.json"
( cd "$C20" && HOME="$T/home20" CONST_DIR="$FC20" PROJECT_ROOT="$C20" LABEL_SYNC_ADAPTERS=off bash "$FC20/scripts/post_update_hook.sh" ) >"$T/ph20b.out" 2>&1
mc="$(jq -r '.mcpServers["label-sync"].command // empty' "$C20/.mcp.json" 2>/dev/null)"
mapfile -t ma < <(jq -r '.mcpServers["label-sync"].args[]?' "$C20/.mcp.json" 2>/dev/null)
eq "R3 the merged MCP entry launches through sh (resolves the project root itself)" "$mc" sh
eq "R3 ...and names the vendored server path as \$0" "${ma[2]:-}" "constitution/scripts/label-sync/mcp/label-mcp.sh"
check "D ...and that file exists from the project root" test -f "$C20/${ma[2]:-x}"
# Claude Code spawns the command relative to ITS start directory (measured by the
# re-review with Claude Code 2.1.300: started in proj/sub/deeper a relative command
# fails with ENOENT; ${CLAUDE_PROJECT_DIR} is not expanded in .mcp.json). Simulate
# that spawn with a probe in place of the server.
cp "$FC20/scripts/label-sync/mcp/label-mcp.sh" "$T/label-mcp.sh.keep"
printf '#!/bin/sh\necho "probe-ran $PWD${*:+ $*}"\n' >"$FC20/scripts/label-sync/mcp/label-mcp.sh"; chmod +x "$FC20/scripts/label-sync/mcp/label-mcp.sh"
mkdir -p "$C20/sub/deeper"
po="$(cd "$C20/sub/deeper" && "$mc" "${ma[@]}" 2>&1 </dev/null)"
eq "R3 started from a nested sub-directory the server is found and runs at the project root" "$po" "probe-ran $C20"
po="$(cd "$C20" && "$mc" "${ma[@]}" 2>&1 </dev/null)"
eq "R3 started from the project root it runs the same server" "$po" "probe-ran $C20"
# re-review 3 finding 4: a NESTED directory that also holds a constitution/
# must not capture the launch — the server is the one next to .mcp.json.
mkdir -p "$C20/sub/constitution/scripts/label-sync/mcp"
printf '#!/bin/sh\necho "nested-ran"\n' >"$C20/sub/constitution/scripts/label-sync/mcp/label-mcp.sh"; chmod +x "$C20/sub/constitution/scripts/label-sync/mcp/label-mcp.sh"
po="$(cd "$C20/sub" && "$mc" "${ma[@]}" 2>&1 </dev/null)"
eq "R3.4 started below a nested constitution/ the launcher still runs the server next to .mcp.json" "$po" "probe-ran $C20"
rm -rf "$C20/sub/constitution"
# re-review 3 finding 5: a server key with a space is wrapped as ONE key
eq "R3.5 a server key with a space is launched through sh" "$(jq -r '.mcpServers["spaced server"].command // empty' "$C20/.mcp.json")" sh
eq "R3.5 ...and no word-split garbage keys appear" "$(jq -r '[.mcpServers | keys[] | select(. == "spaced" or . == "server")] | length' "$C20/.mcp.json")" 0
po="$(cd / && "$mc" "${ma[@]}" 2>&1 </dev/null)"; rc=$?
case "$po" in *"not found above"*) r=0 ;; *) r=1 ;; esac
ok "R3 started outside the project it fails loudly instead of running something else (got: ${po:0:80})" $r
cp "$T/label-mcp.sh.keep" "$FC20/scripts/label-sync/mcp/label-mcp.sh"
eq "D no guessed \"type\" key in the merged entry" "$(jq -r '.mcpServers["label-sync"] | has("type")' "$C20/.mcp.json")" false
check "E LABEL_SYNC_ADAPTERS=off skips the adapters step" grep -q 'LABEL_SYNC_ADAPTERS=off' "$T/ph20b.out"
# run_step isolation (review-2 C): no step returns non-zero on a reachable input
# today, so the documented fault seam POST_UPDATE_HOOK_FAULT_STEP runs the REAL
# step and then forces its status; the hook must record it and run every later step.
( cd "$C20" && HOME="$T/home20" CONST_DIR="$FC20" PROJECT_ROOT="$C20" LABEL_SYNC_ADAPTERS=off \
    POST_UPDATE_HOOK_TEST_MODE=1 POST_UPDATE_HOOK_FAULT_STEP=install_label_sync bash "$FC20/scripts/post_update_hook.sh" ) >"$T/ph20c.out" 2>&1
check "C a failing step is recorded with its exit code" grep -q 'step install_label_sync FAILED (exit 97)' "$T/ph20c.out"
for st in 'STEP 4d' 'STEP 5' 'SUMMARY'; do
  check "C the steps after a failing step still ran: $st" grep -q "$st" "$T/ph20c.out"
done

# =========================================================================
echo "== 21. review-2 finding 13: the default binary cache is keyed per checkout (path) and per commit =="
MA="$T/modA"; MB="$T/modB"; mkdir -p "$MA" "$MB"
( cd "$LS" && tar -cf - --exclude='*_test.go' . ) | tar -xf - -C "$MA"; cp -a "$MA/." "$MB/"
for m in "$MA" "$MB"; do git -C "$m" init -q -b main && git -C "$m" add -A && git -C "$m" -c user.email=t@t -c user.name=t commit -q -m m; done
bdA="$(env -u LABEL_SYNC_BIN XDG_CACHE_HOME="$T/xdg" bash "$MA/labelctl.sh" --bin-dir)"
bdB="$(env -u LABEL_SYNC_BIN XDG_CACHE_HOME="$T/xdg" bash "$MB/labelctl.sh" --bin-dir)"
[ -n "$bdA" ] && [ "$bdA" != "$bdB" ]; ok "13 two checkouts get two different default caches ($bdA vs $bdB)" $?
bdH="$(env -u LABEL_SYNC_BIN XDG_CACHE_HOME="$T/xdg" bash -c '. "$1/hooks/label-sync-lib.sh"; ls_init; printf %s "$LS_BINDIR"' _ "$MA")"
eq "13 the hooks resolve the SAME cache dir as labelctl.sh (fork-free key)" "$bdH" "$bdA"
# The launcher builds and stamps the binaries itself (real go build); every
# later check runs with NO go on PATH, so "stale" shows as exit 2.
gobuild() { env -u LABEL_SYNC_BIN XDG_CACHE_HOME="$T/xdg" bash "$1/labelctl.sh" --build >/dev/null 2>&1; }
gobuild "$MA"; eq "13 fixture: the launcher builds checkout A (go present)" "$?" 0
NOGO="$T/nogo"; mkdir -p "$NOGO"; for t in bash git find dirname env cat sort xargs sha256sum cut; do ln -sf "$(type -P "$t")" "$NOGO/$t"; done
nogo_build() { env -u LABEL_SYNC_BIN XDG_CACHE_HOME="$T/xdg" PATH="$NOGO" bash "${1:-$MA}/labelctl.sh" --build >/dev/null 2>&1; }
nogo_build; eq "13 control: binaries the launcher just built are fresh (no go needed)" "$?" 0
find "$MA" -name '*.go' -exec touch {} +   # a checkout rewrites mtimes; the source is identical
nogo_build; eq "R5 identical source with newer mtimes is still fresh (no go => used, not exit 2)" "$?" 0
git -C "$MA" -c user.email=t@t -c user.name=t commit -q --allow-empty -m unrelated
nogo_build; eq "R5 a commit that does not touch the module keeps the binaries fresh" "$?" 0
echo '# script edit' >>"$MA/hooks/label-sync-lib.sh"; git -C "$MA" add -A && git -C "$MA" -c user.email=t@t -c user.name=t commit -q -m script
nogo_build; eq "R3.2 a committed SHELL-script edit under the module does not make the Go binaries stale" "$?" 0
echo '// edit' >>"$MA/internal/model/model.go"
nogo_build; eq "R5 an UNCOMMITTED source edit makes them stale (no go => exit 2)" "$?" 2
git -C "$MA" add -A && git -C "$MA" -c user.email=t@t -c user.name=t commit -q -m src
nogo_build; eq "R5 a commit that changes the module source makes them stale (no go => exit 2)" "$?" 2
# re-review 3 finding 2: binaries built from UNCOMMITTED sources, then the edit is reverted
MC="$T/modC"; mkdir -p "$MC"; cp -a "$MB/." "$MC/"; git -C "$MC" -c user.email=t@t -c user.name=t commit -q --allow-empty -m c
echo 'var DirtyBuildMarker = 1' >>"$MC/internal/model/model.go"
gobuild "$MC"; eq "R3.2 fixture: built from a DIRTY tree (go present)" "$?" 0
git -C "$MC" checkout -q -- internal/model/model.go
nogo_build "$MC"; eq "R3.2 a binary built from uncommitted sources is stale once they are reverted (exit 2)" "$?" 2
# re-review 3 finding 3: an archive checkout (no .git) whose files are newer than the binaries
MD="$T/modD"; mkdir -p "$MD"; ( cd "$MB" && tar -cf - --exclude=.git . ) | tar -xf - -C "$MD"
gobuild "$MD"; eq "R3.3 fixture: built in an archive checkout without .git" "$?" 0
find "$MD" -type f -exec touch -d '+1 hour' {} +   # extraction elsewhere: every source newer than the binaries
nogo_build "$MD"; eq "R3.3 identical sources in a checkout without .git stay fresh (no go => used, not exit 2)" "$?" 0
PRE="$T/prebuilt"; mkdir -p "$PRE"; cp "$LABEL_SYNC_BIN/labelctl" "$LABEL_SYNC_BIN/label-busd" "$PRE/"
find "$MB" -name '*.go' -exec touch -d '2000-01-01' {} +; touch "$PRE/labelctl" "$PRE/label-busd"
env LABEL_SYNC_BIN="$PRE" XDG_CACHE_HOME="$T/xdg" PATH="$NOGO" bash "$MB/labelctl.sh" --build >/dev/null 2>&1
eq "R5 a prebuilt LABEL_SYNC_BIN without a stamp and newer than every source is used (no go)" "$?" 0

# =========================================================================
echo "== 22. re-review 1/3: errexit inside every post-update step; per-item failures are ERRORs; exit/set -u contained =="
C22="$T/c22"; FC22="$C22/constitution"; mkdir -p "$FC22/scripts/hooks" "$T/home22"
cp "$POSTHOOK" "$FC22/scripts/post_update_hook.sh"; with_hlib "$FC22"; echo '# c' >"$FC22/Constitution.md"
( cd "$FC22" && git init -q -b main && git add -A && git -c user.email=t@t -c user.name=t commit -q -m base \
  && mkdir -p skills/foo skills/bar && echo '# foo' >skills/foo/SKILL.md && echo '# bar' >skills/bar/SKILL.md \
  && printf '#!/usr/bin/env bash\necho ok\n' >"skills/foo/ok
name.sh" \
  && printf '#!/usr/bin/env bash\nexit 0\n' >scripts/hooks/post-merge \
  && git add -A && git -c user.email=t@t -c user.name=t commit -q -m skill )
git -C "$C22" init -q -b main; mkdir -p "$C22/skills"; chmod 555 "$C22/skills"
ph22() { ( cd "$C22" && HOME="$T/home22" CONST_DIR="$FC22" PROJECT_ROOT="$C22" LABEL_SYNC_ADAPTERS=off "$@" bash "$FC22/scripts/post_update_hook.sh" ); }
ph22 env >"$T/ph22.out" 2>&1; rc=$?
chmod 755 "$C22/skills"
eq "R1 skills that cannot be linked make the hook exit 1" "$rc" 1
check "R3.6 EVERY changed skill is attempted: foo's failure recorded" grep -q "skill 'foo': link failed" "$T/ph22.out"
check "R3.6 ...and bar's failure recorded too (no stop at the first)" grep -q "skill 'bar': link failed" "$T/ph22.out"
check "R1 never 'completed successfully' after a failed install" bash -c '! grep -q "completed successfully" "$1"' _ "$T/ph22.out"
check "R1 no 'Linked' line for a link that failed" bash -c '! grep -q -- "-> Linked:" "$1"' _ "$T/ph22.out"
check "R1 the link was not created" test ! -e "$C22/skills/foo"
# F2 (CON-655): the link authority missing beside the hook is a LOUD error, never a silent skip or a bare-ln fallback
C22L="$T/c22l"; mkdir -p "$C22L" "$T/home22l"; cp -a "$FC22" "$C22L/constitution"; rm -f "$C22L/constitution/scripts/portable_symlink_lib.sh"
git -C "$C22L" init -q -b main; mkdir -p "$C22L/skills"
( cd "$C22L" && HOME="$T/home22l" CONST_DIR="$C22L/constitution" PROJECT_ROOT="$C22L" LABEL_SYNC_ADAPTERS=off bash "$C22L/constitution/scripts/post_update_hook.sh" ) >"$T/ph22l.out" 2>&1; rc=$?
eq "F2 a missing portable_symlink_lib.sh makes the hook exit 1" "$rc" 1
check "F2 ...with the exact ERROR text" grep -q 'portable_symlink_lib.sh not loadable' "$T/ph22l.out"
check "F2 ...and no skill link was written" test ! -e "$C22L/skills/foo"
for st in 'STEP 3' 'STEP 5' 'SUMMARY'; do check "R1 the steps after the failures still ran: $st" grep -q "$st" "$T/ph22.out"; done
# a GENUINE unhandled mid-step failure: skills/ is a file, so `mkdir -p` fails
# inside install_skills; errexit must end that step and record it as an ERROR
rmdir "$C22/skills"; echo notadir >"$C22/skills"
ph22 env >"$T/ph22m.out" 2>&1; rc=$?
rm -f "$C22/skills"; mkdir -p "$C22/skills"
eq "R1 an unhandled command failing inside a step makes the hook exit 1" "$rc" 1
check "R1 ...the step is reported FAILED" grep -q 'step install_skills FAILED' "$T/ph22m.out"
check "R1 ...it ended at that command (no skill was attempted)" bash -c '! grep -q "Installing skill:" "$1"' _ "$T/ph22m.out"
check "R1 ...and the next steps still ran: SUMMARY" grep -q 'SUMMARY' "$T/ph22m.out"
ph22 env POST_UPDATE_HOOK_TEST_MODE=1 POST_UPDATE_HOOK_FAULT_EXIT=install_skills >"$T/ph22b.out" 2>&1; rc=$?
eq "R1 an 'exit' inside a step ends only that step (hook exit 1, not aborted)" "$rc" 1
check "R1 ...recorded with the step's exit code" grep -q 'step install_skills FAILED (exit 7)' "$T/ph22b.out"
check "R1 ...and the next steps still ran: SUMMARY" grep -q 'SUMMARY' "$T/ph22b.out"
# step 4 classified like step 2 (re-review 3 finding 6): a hook that cannot be copied is an ERROR
# (the destination is a DIRECTORY: scripts/lib/hook_install.sh refuses any
# destination that is neither a regular file nor a symlink and leaves it in
# place. Round 7: the former fixture — a dangling symlink — is no longer
# uninstallable, because the shared lib backs a symlink up AS A LINK and
# replaces it atomically, which is the intended behaviour.)
HD22="$(git -C "$C22" rev-parse --path-format=absolute --git-path hooks)"; mkdir -p "$HD22"
rm -f "$HD22/post-merge"; mkdir "$HD22/post-merge"
ph22 env >"$T/ph22h.out" 2>&1; rc=$?
check "R3.6 ...and the directory in the way is left in place, untouched" test -d "$HD22/post-merge"
rmdir "$HD22/post-merge"
eq "R3.6 a git hook that cannot be installed is an ERROR (hook exit 1), like a skill link" "$rc" 1
check "R3.6 ...named in the errors" grep -q "git hook post-merge: install failed" "$T/ph22h.out"
rm -f "$C22/skills/foo" "$C22/skills/bar"
ph22 env POST_UPDATE_HOOK_FAULT_STEP=install_skills POST_UPDATE_HOOK_FAULT_EXIT=install_skills >"$T/ph22c.out" 2>&1; rc=$?
eq "R11 the fault seams are inert without POST_UPDATE_HOOK_TEST_MODE=1 (clean run exit 0)" "$rc" 0
check "R11 ...no forced failure appears" bash -c '! grep -qE "FAILED|exit 97|exit 7" "$1"' _ "$T/ph22c.out"
check "R11 ...and the real step did its work (link created)" test -L "$C22/skills/foo"
check "R11 ...and its link text is RELATIVE (does not start with /) and resolves (CON-655)" bash -c 'l="$(readlink "$1")"; case "$l" in /*|"") exit 1;; esac; [ -e "$1/SKILL.md" ]' _ "$C22/skills/foo"
check "R3.8 a skill script whose NAME contains a newline is validated as ONE path (no false SYNTAX ERROR)" bash -c '! grep -q "SYNTAX ERROR" "$1"' _ "$T/ph22c.out"
check "R3.6 control: the hook really was installed on the clean run" test -x "$HD22/post-merge"

# =========================================================================
echo "== 23. re-review 3 finding 8, whole class: the step-1 changed-file list is NUL-safe (no glob, no quotePath) =="
# The step-5 dedupe was made NUL-safe; the same path-list class also lived in
# step 1: `git diff --name-only` C-quotes a non-ASCII name ("skills/\303\274/…",
# so `case skills/*` never matched), and the IFS-newline dedupe `ARR=($(…))`
# glob-expanded a name such as `g*` against the CONSUMER's cwd.
C23="$T/c23"; FC23="$C23/constitution"; mkdir -p "$FC23/scripts/hooks" "$T/home23"
cp "$POSTHOOK" "$FC23/scripts/post_update_hook.sh"; with_hlib "$FC23"; echo '# c' >"$FC23/Constitution.md"
( cd "$FC23" && git init -q -b main && git add -A && git -c user.email=t@t -c user.name=t commit -q -m base \
  && mkdir -p 'skills/g*' 'skills/ü' skills/plain \
  && echo '# g' >'skills/g*/SKILL.md' && echo '# u' >'skills/ü/SKILL.md' && echo '# p' >skills/plain/SKILL.md \
  && git add -A && git -c user.email=t@t -c user.name=t commit -q -m skills )
git -C "$C23" init -q -b main; mkdir -p "$C23/skills"; : >"$C23/gX"; : >"$C23/gY"   # glob decoys in the consumer cwd
( cd "$C23" && HOME="$T/home23" CONST_DIR="$FC23" PROJECT_ROOT="$C23" LABEL_SYNC_ADAPTERS=off bash "$FC23/scripts/post_update_hook.sh" ) >"$T/ph23.out" 2>&1; rc=$?
eq "R3.8b the run with glob/non-ASCII skill names is clean (exit 0)" "$rc" 0
check "R3.8b a skill named 'g*' is linked under its literal name (not glob-expanded)" test -L "$C23/skills/g*"
check "R3.8b ...the consumer's cwd files never became skill names" bash -c '! grep -qE "skills/g[XY]. not found|Installing skill: g[XY]" "$1"' _ "$T/ph23.out"
check "R3.8b a non-ASCII skill name ('ü') is detected and linked (git quotePath not fed to the classifier)" test -L "$C23/skills/ü"
check "R3.8b control: a plain skill is linked" test -L "$C23/skills/plain"
for n in 'g*' 'ü' plain; do
  check "R3.8b the link for '$n' has RELATIVE link text (does not start with /) and resolves (CON-655)" bash -c 'l="$(readlink "$1")"; case "$l" in /*|"") exit 1;; esac; [ -e "$1/SKILL.md" ]' _ "$C23/skills/$n"
done

# =========================================================================
echo "----------------------------------------------------------------------"
echo "label-sync hooks suite: $PASS passed, $FAIL failed, $SKIP skipped"
[ "$FAIL" -eq 0 ] || exit 1
if [ "$SKIP" -gt 0 ]; then echo "✅ NO FAILURES: $PASS passed, $SKIP skipped (skips are NOT passes; see SKIP lines above)"
else echo "✅ ALL PASSED ($PASS passed, 0 skipped)"; fi
exit 0
