#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# CM-SUMMARY-CLARITY-DESCRIPTIONS (§11.4.91 gate contract): every description cell in
# every docs/**/*_Summary.md item table is a complete, human-readable one-liner. The
# cell is located BY ITS TABLE HEADER (`Description`), never by a fixed column index,
# so a project that reorders its summary columns is still checked rather than silently
# skipped.
#
# A cell FAILs when it is:
#   (a) empty, or a bare placeholder (`TBD`, `TODO`, `n/a`, `-`, `UNSET`);
#   (b) shorter than BOTH 6 words and 40 characters (§11.4.91's licensed minimum: "a
#       complete clause (>= 6 words OR >= 40 characters, whichever is longer)");
#   (c) a bare metadata value (`Critical|High|Medium|Low`, `Bug|Feature|Task`,
#       `Queued|In progress|Ready for testing|In testing|Reopened|Fixed|Obstructed|
#       Operator-blocked`) — a column value, not a description;
#   (d) a §-letter alone (`§KB`), or a section-marker echo (`Composes with`, `Fixed by`,
#       `Reported on:` with an empty right-hand side).
#
# Every FAIL is printed with file:line and the offending cell, so the operator can act
# without re-deriving the rule. The run always prints rows_examined, so a detector that
# found no table cannot read as clean.
#
# Exit: 0 PASS (or no subject) · 1 FAIL · 2 BLIND (python3 or docs dir missing).
# Env: PROJECT_ROOT / DOCS_DIR honoured only under HELIX_TEST_MODE=1 (fixture tree).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GATE="CM-SUMMARY-CLARITY-DESCRIPTIONS"

resolve_root() {
  if [ "${HELIX_TEST_MODE:-0}" = "1" ] && [ -n "${PROJECT_ROOT:-}" ]; then printf '%s' "$PROJECT_ROOT"; return; fi
  [ -n "${PROJECT_ROOT:-}" ] && echo "$GATE: ignoring ambient PROJECT_ROOT (set HELIX_TEST_MODE=1 for a fixture tree)" >&2
  git -C "$HERE" rev-parse --show-toplevel 2>/dev/null || (cd "$HERE/../.." && pwd)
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
PLACEHOLDER = {'', 'tbd', 'todo', 'n/a', 'na', '-', '—', 'unset', 'none'}
METADATA = {'critical', 'high', 'medium', 'low', 'bug', 'feature', 'task', 'fixed',
            'queued', 'in progress', 'ready for testing', 'in testing', 'reopened',
            'obstructed', 'operator-blocked', 'implemented', 'completed'}
SECTION_ECHO = re.compile(r'^[A-Z][a-z]+ (with|by|on|in|to|for|from):?$')
SECTION_LETTER = re.compile(r'^§[A-Z]{1,3}$')

files, rows, bad = [], 0, 0
for dirpath, _d, filenames in os.walk(docs):
    for name in filenames:
        if name.endswith('_Summary.md'):
            files.append(os.path.join(dirpath, name))
files.sort()

def is_sep(cells):
    return all(set(c) <= set('-: ') for c in cells)

def table_blocks(lines):
    """Yield (header_index, header_cells, [(lineno, cells), ...]) per markdown table."""
    block = []
    for lineno, line in enumerate(lines, 1):
        s = line.strip()
        if s.startswith('|'):
            # split on UNESCAPED pipes only: the generators write a literal | inside a
            # cell as \| (e.g. a Title quoting a table separator), which is NOT a cell edge.
            block.append((lineno, [c.strip().replace('\\|', '|') for c in re.split(r'(?<!\\)\|', s.strip('|'))]))
            continue
        if block:
            yield block
            block = []
    if block:
        yield block

for p in files:
    rel = os.path.relpath(p, docs)
    lines = open(p, encoding='utf-8', errors='replace').read().splitlines()
    for block in table_blocks(lines):
        header_lineno, header = block[0]
        body = [(ln, cells) for ln, cells in block[1:] if not is_sep(cells)]
        if not body:
            continue                      # a header with no data rows carries no description
        lowered = [c.lower() for c in header]
        # Only an ITEM table owes a Description column; a counts/metadata table
        # (e.g. "Type | Status | Count") legitimately has none, and demanding one there
        # would refuse a compliant summary (§11.4.201(1)). An item table is recognised
        # by an identifier column, which is how every generator emits it.
        id_like = any(re.fullmatch(r'(?:atm\s+|ticket\s+)?id', c) for c in lowered)
        if 'description' not in lowered and not id_like:
            continue
        if 'description' not in lowered:
            bad += 1
            print(f'{gate}: FAIL {rel}:{header_lineno}: a table has {len(body)} data row(s) but no '
                  f'"Description" column, so its one-liners cannot be checked', file=sys.stderr)
            continue
        col = lowered.index('description')
        for lineno, cells in body:
            if col >= len(cells):
                bad += 1
                print(f'{gate}: FAIL {rel}:{lineno}: row is shorter than its Description column', file=sys.stderr)
                continue
            rows += 1
            cell = cells[col]
            words = len(cell.split())
            reason = None
            if cell.lower() in PLACEHOLDER:
                reason = 'empty or placeholder'
            elif cell.lower() in METADATA:
                reason = 'bare metadata value, not a description'
            elif SECTION_LETTER.match(cell):
                reason = 'section letter alone'
            elif SECTION_ECHO.match(cell):
                reason = 'section-marker echo'
            elif words < 6 and len(cell) < 40:
                reason = f'too short ({words} words, {len(cell)} chars; need >= 6 words or >= 40 chars)'
            if reason:
                bad += 1
                print(f'{gate}: FAIL {rel}:{lineno}: {reason}: "{cell[:70]}"', file=sys.stderr)
print(f'{gate}: files_examined={len(files)} rows_examined={rows}', file=sys.stderr)
if not files:
    print(f'{gate}: no subject (0 *_Summary.md under {docs}) - nothing checked, not a claimed PASS')
sys.exit(1 if bad else 0)
PY
rc=$?
if [ "$rc" -eq 0 ]; then echo "$GATE: PASS" >&2; exit 0; fi
echo "$GATE: FAIL" >&2; exit 1
