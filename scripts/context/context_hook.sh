#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
# context_hook.sh - entry point of the context delivery hook (context-efficiency plan, WP4; registered by WP10 in dual mode).
# Purpose : run context_hook.py for one hook event. In dual mode (HELIX_CONSTITUTION_MODE=dual, the registered mode) EVERY path of
#           this script exits 0: nothing is blocked whatever fails (no mktemp, full disk, python3 missing, crash, bad input).
#           In any other mode a crash can never read as "allowed" for a high-risk PreToolUse call.
# Usage   : context_hook.sh <SessionStart|UserPromptSubmit|PreToolUse|PostToolUse|SubagentStart|PostCompact>   (hook JSON on stdin)
# Exit    : dual: always 0. Other modes: 0 allow / 2 block; any other result of the python hook (crash, missing python3) becomes:
#           PreToolUse holding a high-risk token -> 2, anything else -> 0 with a notice on stderr.
# Side-effects: those of context_hook.py. stdin is read once (bounded) into a file inside a mktemp directory it removes.
set -uo pipefail
H="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
EV="${1:-}"
DUAL=0; [ "${HELIX_CONSTITUTION_MODE:-}" = dual ] && DUAL=1
blockrc() { [ "$DUAL" = 1 ] && exit 0; [ "$EV" = PreToolUse ] && exit 2; exit 0; }
T="$(mktemp -d 2>/dev/null)" || { echo "context_hook: no temporary directory" >&2; blockrc; }
: "${T:?}"; trap 'rm -rf -- "${T:?}"' EXIT
# a spool that could not be written completely (full disk, file size limit) is unusable: a PreToolUse call is then refused (not in dual)
if ! head -c 8388609 > "$T/in" 2>/dev/null; then
  echo "context_hook: the hook input could not be spooled." >&2; blockrc
fi
if command -v python3 >/dev/null 2>&1; then
  nice -n 15 python3 -I "$H/context_hook.py" "$@" < "$T/in"; rc=$?
else rc=127; fi
[ "$DUAL" = 1 ] && exit 0
case "$rc" in 0|2) exit "$rc" ;; esac
echo "context_hook: the python hook failed (rc=$rc); routing is down." >&2
if [ "$EV" = PreToolUse ]; then
  # coarse screen without python: the JSON escapes for newline, tab, return and quote read as spaces; git/gh global options,
  # any white space and `find -delete` are seen (same forms as FALLBACK_RISK in context_hook.py)
  raw="$(head -c 100000 "$T/in" 2>/dev/null)"; raw="${raw//\\t/ }"; raw="${raw//\\n/ }"; raw="${raw//\\r/ }"; raw="${raw//\\\"/ }"
  r1='(^|[^[:alnum:]_.-])(rm|shred|chmod|chown|dd|rsync|mkfs[[:alnum:]]*)([^[:alnum:]_-]|$)'
  r2='(^|[^[:alnum:]_-])git[[:space:]]+([^|;&"]{0,200}[[:space:]])?(push|merge|pull|tag|rm|clean|reset|rebase)([^[:alnum:]_-]|$)'
  r3='(^|[^[:alnum:]_-])gh[[:space:]]+([^|;&"]{0,100}[[:space:]])?(pr[[:space:]]+merge|release|api)([^[:alnum:]_-]|$)'
  r4='(^|[^[:alnum:]_-])find[[:space:]][^|;&"]{0,300}[[:space:]]-(delete|exec(dir)?[[:space:]]+([^[:space:]]*/)?(rm|shred))([^[:alnum:]_-]|$)'
  r5='\.env|\.ssh/|api_keys|id_rsa|Constitution\.md|credentials\.'
  if [[ "$raw" =~ $r1 || "$raw" =~ $r2 || "$raw" =~ $r3 || "$raw" =~ $r4 || "$raw" =~ $r5 ]]; then
    echo "HELIX-CTX BLOCKED: this action holds a high-risk token and the hook is down." >&2; exit 2
  fi
fi
exit 0
