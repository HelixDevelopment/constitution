#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
# test_context_hook.sh - runs the context delivery hook behaviour suite (context plan WP4).
# Purpose : drives scripts/context/context_hook.py (and delivery_log, context_declare, context_brief, the wrapper) through
#           tests/context/hook_cases.py: 44 cases, golden block-then-clear per class, determinism, fail-closed, bounds.
# Usage   : bash tests/context/test_context_hook.sh [case-name-substring ...]
# Env     : HOOK_ROOT  root holding scripts/context, config/context and progressive (default: this repository).
# Exit    : 0 only when the suite reports "0 failed".
# Side-effects: fake HOME and state dir inside a mktemp directory it removes; nothing outside it is written.
set -uo pipefail
H="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export HOOK_ROOT="${HOOK_ROOT:-$(cd "$H/../.." && pwd)}"
T="$(mktemp -d)"; : "${T:?}"; trap 'rm -rf -- "${T:?}"' EXIT
export HOME="$T/home"; mkdir -p "$HOME"; export TMPDIR="$T"
nice -n 15 python3 -I "$H/hook_cases.py" "$@" 2>&1 | tee "$T/out.txt"
tail -1 "$T/out.txt" | grep -q ' 0 failed$'
