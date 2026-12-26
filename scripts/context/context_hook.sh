#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
# context_hook.sh - entry point of the context delivery hook (context-efficiency plan, WP4).
# Purpose : run context_hook.py for one hook event and make sure a crash can never read as "allowed" for a high-risk
#           PreToolUse call. Registered by WP10 only; nothing in this repository registers it.
# Usage   : context_hook.sh <SessionStart|UserPromptSubmit|PreToolUse|PostToolUse|SubagentStart|PostCompact>   (hook JSON on stdin)
# Exit    : 0 allow / 2 block. Any other result of the python hook (crash, missing python3) becomes: PreToolUse holding a
#           high-risk token -> 2, anything else -> 0 with a notice on stderr.
# Side-effects: those of context_hook.py. stdin is read once (bounded) into a file inside a mktemp directory it removes.
set -uo pipefail
H="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
EV="${1:-}"
T="$(mktemp -d)" || { echo "context_hook: no temporary directory" >&2; [ "$EV" = PreToolUse ] && exit 2; exit 0; }
: "${T:?}"; trap 'rm -rf -- "${T:?}"' EXIT
head -c 8388609 > "$T/in" 2>/dev/null
if command -v python3 >/dev/null 2>&1; then
  nice -n 15 python3 -I "$H/context_hook.py" "$@" < "$T/in"; rc=$?
else rc=127; fi
case "$rc" in 0|2) exit "$rc" ;; esac
echo "context_hook: the python hook failed (rc=$rc); routing is down." >&2
if [ "$EV" = PreToolUse ] && head -c 100000 "$T/in" | grep -Eq '(^|[^[:alnum:]_.-])(rm|shred|chmod|chown|dd|rsync|mkfs[[:alnum:]]*)([^[:alnum:]_-]|$)|git[[:space:]]{1,20}(push|merge|pull|tag|rm|clean|reset|rebase)|gh[[:space:]]{1,20}(pr[[:space:]]{1,20}merge|release|api)|\.env|\.ssh/|api_keys|id_rsa|Constitution\.md|credentials\.'; then
  echo "HELIX-CTX BLOCKED: this action holds a high-risk token and the hook is down." >&2; exit 2
fi
exit 0
