#!/usr/bin/env bash
# scripts/hooks/test_label_sync_prompt_delta.sh
#
# Purpose : Hermetic test of WP6 (context-efficiency plan): the label-sync
#           UserPromptSubmit hook writes the §11.4.208/§11.4.210 ledger row on
#           EVERY prompt but emits additionalContext only when the label changed
#           since the last emission in the session (state hooks/lastctx/<sid>);
#           SessionStart (start, resume, compaction) always emits.
# Usage   : bash scripts/hooks/test_label_sync_prompt_delta.sh [--hooks-dir DIR]
#           --hooks-dir  run against a copy of scripts/label-sync/hooks (used by
#                        prove_prompt_delta_mutations.sh to test mutants)
# Inputs  : the hook scripts (read-only), a prebuilt labelctl in LS_TEST_BIN or a
#           local build; everything else under one mktemp dir.
# Outputs : PASS/FAIL lines + summary.   Exit: 0 all pass | 1 a failure | 2 env.
# Side-effects: only inside the mktemp dir; real HOME/state never touched.
# Deps    : bash, jq, git, go (build of labelctl when LS_TEST_BIN unset).
# Cross-refs: §11.4.208, §11.4.210, §11.4.182, §11.4.141, docs/label-sync/HOOKS.md.
# Classification: universal (§11.4.17).
for _v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_v"; done; unset _v  # git-env-hermetic
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
CROOT="$(cd "$HERE/../.." && pwd)"
LS="$CROOT/scripts/label-sync"
HK="$LS/hooks"
if [ "${1:-}" = "--hooks-dir" ]; then HK="$(cd "$2" && pwd)" || exit 2; fi
command -v jq >/dev/null 2>&1 || { echo "ENV: jq required" >&2; exit 2; }
T="$(mktemp -d "${TMPDIR:-/tmp}/ls_delta_test.XXXXXX")"
trap 'rm -rf "${T:?}"' EXIT
cd "$T" || exit 2
export HOME="$T/home"; mkdir -p "$HOME"
export LABEL_SYNC_DIR="$T/state" LABEL_SYNC_BIN="${LS_TEST_BIN:-$T/bin}"
export LABEL_SYNC_LABELER="$CROOT/scripts/multitrack/track_branch_label.sh"
export LABEL_SYNC_NO_BUILD=1 LABEL_SYNC_CLAUDE_PID="$$"
unset CLAUDE_CODE_SESSION_ID CLAUDE_PROJECT_DIR LABEL_SYNC_DISABLE CLAUDE_EFFORT CLAUDE_CODE_EFFORT AGENT_EFFORT CMA_EFFORT
PASS=0; FAIL=0
ok() { if [ "$2" -eq 0 ]; then PASS=$((PASS+1)); echo "PASS  $1"; else FAIL=$((FAIL+1)); echo "FAIL  $1"; fi; }
eq() { [ "$2" = "$3" ]; ok "$1 (got '$2' want '$3')" $?; }
if [ ! -x "$LABEL_SYNC_BIN/labelctl" ]; then
  LABEL_SYNC_NO_BUILD= bash "$LS/labelctl.sh" --build >/dev/null 2>"$T/build.err" || { echo "ENV: build failed: $(tail -3 "$T/build.err")" >&2; exit 2; }
fi
PROJ="$T/proj"; mkdir -p "$PROJ"
git -C "$PROJ" init -q -b main
git -C "$PROJ" -c user.email=t@t -c user.name=t commit -q --allow-empty -m init
slug="$(printf '%s' "$PROJ" | sed 's/[^A-Za-z0-9]/-/g')"
CFG="$HOME/.claude-claude1"; mkdir -p "$CFG/projects/$slug"
export CLAUDE_CONFIG_DIR="$CFG"
setmodel() { printf '{"type":"assistant","message":{"model":"%s"}}\n' "$2" >>"$CFG/projects/$slug/$1.jsonl"; }
LEDGER="$T/ledger/history.jsonl"; mkdir -p "$T/ledger"
export LABEL_SYNC_REQUEST_LEDGER="$LEDGER"
OUT=""
hook() { # script sid json-extra
  local pay; pay="$(jq -nc --arg s "$2" --arg c "$PROJ" --argjson x "$3" '{session_id:$s,cwd:$c,transcript_path:"/x"}+$x')"
  OUT="$(printf "%s" "$pay" | bash "$HK/$1" 2>"$T/hook.err")"
}
ctxn() { if [ -n "$OUT" ] && printf '%s' "$OUT" | jq -e '.hookSpecificOutput.additionalContext|length>0' >/dev/null 2>&1; then echo 1; else echo 0; fi; }
rows() { if [ -f "$LEDGER" ]; then wc -l <"$LEDGER" | tr -d ' '; else echo 0; fi; }

echo "== A. three prompts, unchanged label: 3 ledger rows, 1 context message =="
S1="aaaaaaaa-0000-0000-0000-000000000001"; setmodel "$S1" claude-opus-4-8
tot=0; first=0
for i in 1 2 3; do
  hook label-sync-prompt.sh "$S1" "{\"prompt\":\"delta prompt $i\"}"
  n="$(ctxn)"; tot=$((tot+n)); [ "$i" = 1 ] && first="$n"
done
eq "first prompt emits the label" "$first" 1
eq "context messages over 3 prompts" "$tot" 1
eq "ledger rows over 3 prompts (no loss)" "$(rows)" 3

echo "== B. a model change emits again, once =="
setmodel "$S1" claude-sonnet-5
hook label-sync-prompt.sh "$S1" '{"prompt":"after model change"}'
eq "changed label emits" "$(ctxn)" 1
lbl="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.additionalContext' 2>/dev/null)"
case "$lbl" in *sonnet*) r=0;; *) r=1;; esac; ok "emitted context carries the new model (got: ${lbl:0:100})" $r
hook label-sync-prompt.sh "$S1" '{"prompt":"after model change 2"}'
eq "same new label is silent again" "$(ctxn)" 0
eq "ledger rows keep counting" "$(rows)" 5

echo "== C. state is per session =="
S2="aaaaaaaa-0000-0000-0000-000000000002"; setmodel "$S2" claude-opus-4-8
hook label-sync-prompt.sh "$S2" '{"prompt":"other session first"}'
eq "a new session emits on its first prompt" "$(ctxn)" 1

echo "== D. session start / compaction always emits, then prompts stay silent =="
S3="aaaaaaaa-0000-0000-0000-000000000003"; setmodel "$S3" claude-opus-4-8
hook label-sync-session-start.sh "$S3" '{"source":"startup"}'; eq "SessionStart emits" "$(ctxn)" 1
hook label-sync-prompt.sh "$S3" '{"prompt":"d1"}'; eq "prompt right after start is silent" "$(ctxn)" 0
hook label-sync-session-start.sh "$S3" '{"source":"compact"}'; eq "SessionStart after compaction emits" "$(ctxn)" 1
hook label-sync-prompt.sh "$S3" '{"prompt":"d2"}'; eq "prompt after compaction start is silent" "$(ctxn)" 0

echo "== E. a missing state file fails towards emitting =="
find "$LABEL_SYNC_DIR" -path '*lastctx*' -name "$S3" -delete 2>/dev/null
hook label-sync-prompt.sh "$S3" '{"prompt":"d3"}'; eq "missing state => emit" "$(ctxn)" 1

LC="$LABEL_SYNC_DIR/hooks/lastctx"
echo "== F. a SessionStart (compaction) that fails must leave the next prompt emitting (F1) =="
S4="aaaaaaaa-0000-0000-0000-000000000004"; setmodel "$S4" claude-opus-4-8
hook label-sync-prompt.sh "$S4" '{"prompt":"f0"}'; eq "baseline prompt emits" "$(ctxn)" 1
hook label-sync-prompt.sh "$S4" '{"prompt":"f1"}'; eq "baseline repeat silent" "$(ctxn)" 0
lock="$(find "$LABEL_SYNC_DIR" -maxdepth 1 -name '*lock*' | head -1)"
if [ -n "$lock" ]; then
  ( exec 9>>"$lock"; flock -x 9; : >"$T/held"; sleep 3 ) & lp=$!
  while [ ! -e "$T/held" ]; do sleep 0.05; done
  hook label-sync-session-start.sh "$S4" '{"source":"compact"}'
  wait "$lp"; rm -f "$T/held"
  hook label-sync-prompt.sh "$S4" '{"prompt":"f2"}'; eq "prompt after a lock-busy compaction start emits" "$(ctxn)" 1
else ok "state lock file found" 1; fi
echo "== G. record hardening (F3, F4, F6) =="
S5="aaaaaaaa-0000-0000-0000-000000000005"; setmodel "$S5" claude-opus-4-8
hook label-sync-prompt.sh "$S5" '{"prompt":"g0"}'
eq "state file mode is 0600" "$(stat -c %a "$LC/$S5")" 600
eq "state dir mode is 0700" "$(stat -c %a "$LC")" 700
# branch change: same model, new branch => emits
git -C "$PROJ" checkout -q -b other-branch
hook label-sync-prompt.sh "$S5" '{"prompt":"g1"}'; eq "branch change emits" "$(ctxn)" 1
git -C "$PROJ" checkout -q main
# symlink record is ignored (emits) and its target untouched
hook label-sync-prompt.sh "$S5" '{"prompt":"g1b"}'   # back on main: records the current label
cp "$LC/$S5" "$T/vict"; want="$(cat "$T/vict")"        # the symlink target holds the CURRENT label
rm -f "$LC/$S5"; ln -s "$T/vict" "$LC/$S5"
hook label-sync-prompt.sh "$S5" '{"prompt":"g2"}'; eq "symlinked record => emit" "$(ctxn)" 1
eq "symlink target untouched" "$(cat "$T/vict")" "$want"
# symlink to a directory: nothing is planted inside the target (mv -T)
rm -f "$LC/$S5"; mkdir "$T/vd"; ln -s "$T/vd" "$LC/$S5"
hook label-sync-prompt.sh "$S5" '{"prompt":"g3"}'
eq "no file planted in a symlinked directory" "$(ls -A "$T/vd" | wc -l | tr -d ' ')" 0
rm -f "$LC/$S5"
# empty record => emit
hook label-sync-prompt.sh "$S5" '{"prompt":"g4"}'; : >"$LC/$S5"
hook label-sync-prompt.sh "$S5" '{"prompt":"g5"}'; eq "empty record => emit" "$(ctxn)" 1
# unreadable record => emit (skipped when running as root)
if [ "$(id -u)" != 0 ]; then
  chmod 000 "$LC/$S5"; hook label-sync-prompt.sh "$S5" '{"prompt":"g6"}'; eq "unreadable record => emit" "$(ctxn)" 1
  chmod 600 "$LC/$S5" 2>/dev/null
  # failed record write drops the old record: X, Y(write fails), X must emit on return to X
  hook label-sync-prompt.sh "$S5" '{"prompt":"g7"}'
  setmodel "$S5" claude-sonnet-5; chmod 500 "$LC"
  hook label-sync-prompt.sh "$S5" '{"prompt":"g8"}'; eq "changed label emits even if record cannot be written" "$(ctxn)" 1
  chmod 700 "$LC"; setmodel "$S5" claude-opus-4-8
  hook label-sync-prompt.sh "$S5" '{"prompt":"g9"}'; eq "return to the old label after a failed write emits" "$(ctxn)" 1
fi
echo "== H. SessionEnd removes the record (F5) =="
hook label-sync-prompt.sh "$S5" '{"prompt":"h0"}'
[ -e "$LC/$S5" ]; ok "record exists before SessionEnd" $?
hook label-sync-session-end.sh "$S5" '{}'
[ ! -e "$LC/$S5" ]; ok "record removed by SessionEnd" $?
echo "label-sync prompt-delta suite: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
