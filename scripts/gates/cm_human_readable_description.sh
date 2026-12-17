#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# CM-HUMAN-READABLE-DESCRIPTION (§11.4.171): every workable-item heading in the
# project's tracker carries a human-readable title — the identifier names the item, the
# TITLE states what it is about. A heading whose title is absent, is the identifier
# again, is a bare placeholder, or is too short to name a subject FAILs.
#
# Why this is a rule and not taste: §11.4.171 requires a comprehensive human-readable
# description for every item, because an item an operator cannot recognise is an item
# nobody can prioritise, review, or resume. The heading title is the SURFACE every
# derived document copies (Issues_Summary one-liner per §11.4.91, README rows per
# §11.4.57, STATUS digests per §11.4.56) — so a placeholder title propagates to every
# audience surface at once.
#
# Accepted heading shape (the canonical engine's own rendering, so a project generated
# by scripts/workable-items is never refused — §11.4.201(1)):
#     ## <KEY>-<NNN> — <title>          (em dash, or " - " / ":" separators)
# and the bracketed §11.4.54 form:
#     ## §X.Y. [<KEY>-<NNN>] <title>
#
# Title rule: >= 3 words AND >= 12 characters, and not in the placeholder set
# {tbd, todo, n/a, -, unset, fixme, wip, misc}. The identifier must not be the title.
#
# Exit: 0 PASS (or no subject) · 1 FAIL · 2 BLIND (python3 or tracker dir missing).
# Env: PROJECT_ROOT / DOCS_DIR honoured only under HELIX_TEST_MODE=1 (fixture tree).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GATE="CM-HUMAN-READABLE-DESCRIPTION"

resolve_root() {
  if [ "${HELIX_TEST_MODE:-0}" = "1" ] && [ -n "${PROJECT_ROOT:-}" ]; then printf '%s' "$PROJECT_ROOT"; return; fi
  [ -n "${PROJECT_ROOT:-}" ] && echo "$GATE: ignoring ambient PROJECT_ROOT (set HELIX_TEST_MODE=1 for a fixture tree)" >&2
  git -C "${HERE:?}" rev-parse --show-toplevel 2>/dev/null || (cd "${HERE:?}/../.." && pwd)
}
ROOT="$(resolve_root)"
if [ "${HELIX_TEST_MODE:-0}" = "1" ] && [ -n "${DOCS_DIR:-}" ]; then DOCS="$DOCS_DIR"
else
  [ -n "${DOCS_DIR:-}" ] && echo "$GATE: ignoring ambient DOCS_DIR (set HELIX_TEST_MODE=1 for a fixture tree)" >&2
  DOCS="$ROOT/docs"
fi
[ -d "$DOCS" ] || { echo "$GATE: BLIND (no docs directory: $DOCS)" >&2; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "$GATE: BLIND (python3 not found)" >&2; exit 2; }

python3 -I - "$DOCS" "$GATE" <<'PY'
import os, re, sys
docs, gate = sys.argv[1], sys.argv[2]
# canonical engine form: "## CON-001 — <title>"  (separator: em dash, hyphen, colon)
BARE = re.compile(r'^(#{2,4})\s+([A-Z][A-Z0-9]*-\d{3,})\s*(.*)$')
# §11.4.54 bracketed form: "## §X.Y. [CON-001] <title>"
BRACKETED = re.compile(r'^(#{2,4})\s*(?:§[0-9A-Za-z.\-]+\s*)?\[([A-Z][A-Z0-9]*-\d{3,})\]\s*(.*)$')
PLACEHOLDER = {'', 'tbd', 'todo', 'n/a', 'na', '-', '—', 'unset', 'fixme', 'wip', 'misc', 'none'}
SEPARATORS = ('—', '–', '-', ':', '|')

files = [os.path.join(docs, n) for n in ('Issues.md', 'Fixed.md')]
files = [p for p in files if os.path.isfile(p)]
if not files:
    print(f'{gate}: no subject (no Issues.md / Fixed.md under {docs}) - nothing checked, not a claimed PASS')
    sys.exit(0)
items, bad = 0, 0
for p in files:
    rel = os.path.relpath(p, docs)
    for lineno, line in enumerate(open(p, encoding='utf-8', errors='replace').read().splitlines(), 1):
        m = BRACKETED.match(line) or BARE.match(line)
        if not m:
            continue
        item_id, rest = m.group(2), m.group(3).strip()
        for sep in SEPARATORS:
            if rest.startswith(sep):
                rest = rest[len(sep):].strip()
                break
        items += 1
        title = rest.strip()
        words = [w for w in title.split() if w.strip('`*()[]')]
        problem = None
        if title.lower().strip('.') in PLACEHOLDER:
            problem = 'title is empty or a placeholder'
        elif title.upper() == item_id:
            problem = 'title repeats the identifier and says nothing about the item'
        elif len(words) < 3 or len(title) < 12:
            problem = f'title too short to name a subject ({len(words)} words, {len(title)} chars)'
        if problem:
            bad += 1
            print(f'{gate}: FAIL {rel}:{lineno} {item_id}: {problem}: "{title[:70]}"', file=sys.stderr)
print(f'{gate}: files_examined={len(files)} items_examined={items}', file=sys.stderr)
sys.exit(1 if bad else 0)
PY
rc=$?
if [ "$rc" -eq 0 ]; then echo "$GATE: PASS" >&2; exit 0; fi
echo "$GATE: FAIL" >&2; exit 1
