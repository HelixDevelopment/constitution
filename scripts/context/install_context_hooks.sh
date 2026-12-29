#!/usr/bin/env bash
# scripts/context/install_context_hooks.sh
#
# Purpose : bring the tracked project .claude/settings.json (context hooks in mode dual, context-efficiency WP10) into a
#           checkout without losing a local setting. See docs/scripts/install_context_hooks.md.
# Usage   : install_context_hooks.sh --check|--prepare|--apply|--undo [--root DIR] [--from REF] [--backup DIR]
# Exit    : 0 done | 1 refused or not ready | 2 usage or unreadable input.
# Side-effects: only inside <root>/.claude/ (see the engine). Never edits the user's own settings or permission files.
set -uo pipefail
for _v in $(env | sed -n 's/^\(GIT_[A-Za-z0-9_]*\)=.*/\1/p'); do unset "$_v"; done; unset _v   # git-env-hermetic: no inherited GIT_DIR, GIT_INDEX_FILE, ...
D="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
command -v python3 >/dev/null 2>&1 || { echo "error: python3 not found" >&2; exit 2; }
exec python3 -I "$D/install_context_hooks.py" "$@"
