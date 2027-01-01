#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# Paired §1.1 mutation test for CM-SUMMARY-CLARITY-DESCRIPTIONS.
# The CONDITION mutated is the description CELL of a summary item row, on scratch
# fixture trees; the tracked summaries are never edited (checksums asserted unchanged).
#   M1  a real description -> "Composes with"     (section-marker echo)  -> MUST FAIL
#   M2  a real description -> "Critical"          (bare metadata)        -> MUST FAIL
#   M3  a real description -> "Fixed it"          (too short)            -> MUST FAIL
#   M4  a real description -> ""                  (empty)                -> MUST FAIL
#   M5  reorder the columns (Description last)    -> MUST STILL FAIL, proving the cell is
#       located by its header and not by a hard-coded index (a gate keyed to column 6
#       would silently check the wrong column)
#   G1  untouched copy                            -> MUST PASS (control needle)
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GATE="$HERE/cm_summary_clarity_descriptions.sh"
ROOT="$(git -C "$HERE" rev-parse --show-toplevel 2>/dev/null || (cd "$HERE/../.." && pwd))"
SRC="$ROOT/docs/Issues_Summary.md"
T="$(mktemp -d)"; trap 'rm -rf "${T:?}"' EXIT
[ -f "$SRC" ] || { echo "mutation test: BLIND (fixture source absent: $SRC)"; exit 2; }
sum0="$(sha256sum "$SRC" | cut -d' ' -f1)"
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "META OK:   $1"; }
bad() { fail=$((fail+1)); echo "META FAIL: $1"; }
run() { HELIX_TEST_MODE=1 PROJECT_ROOT="$1" DOCS_DIR="$1/docs" bash "$GATE" >/dev/null 2>&1; echo $?; }
fixture() { local d="$T/$1"; mkdir -p "$d/docs"; printf '%s' "$d"; }

mutate() { # name python-expr-on-cells -> runs gate
  local name="$1" d; d="$(fixture "$name")"
  python3 -I - "$SRC" "$d/docs/Issues_Summary.md" "$name" <<'PY'
import sys
src, dst, mode = sys.argv[1], sys.argv[2], sys.argv[3]
out, seen, mutated = [], 0, 0
for line in open(src, encoding='utf-8').read().splitlines():
    s = line.strip()
    if s.startswith('|') and s.count('|') >= 5 and not all(set(c) <= set('-: ') for c in s.strip('|').split('|')):
        cells = s.strip('|').split('|')
        low = [c.strip().lower() for c in cells]
        if 'description' in low and seen == 0:
            seen = 1                       # header row: locate the column, do not mutate it
            idx = low.index('description')
            out.append(line)
            continue
        if seen == 1 and not all(set(c) <= set('-: ') for c in cells) and not mutated:
            mutated = 1
            new = {'m1': 'Composes with', 'm2': 'Critical', 'm3': 'Fixed it', 'm4': ''}[mode]
            cells[idx] = f' {new} '
            if mode == 'm5':   # reorder: Description moved last, value made ambiguous
                desc = cells.pop(idx)
                cells.append(desc)
            out.append('|' + '|'.join(cells) + '|')
            continue
    out.append(line)
open(dst, 'w', encoding='utf-8').write('\n'.join(out) + '\n')
PY
  cmp -s "$SRC" "$d/docs/Issues_Summary.md" && { bad "$name: mutation did not change the fixture"; return; }
  if [ "$(run "$d")" -eq 0 ]; then bad "$name: gate still PASSes on the mutated cell"; else ok "$name: gate FAILs on the mutated cell"; fi
}
mutate m1; mutate m2; mutate m3; mutate m4

# M5: for the reorder case the gate must still catch a BAD description in the moved
# column, so this fixture both reorders and degrades.
d="$T/m5"; mkdir -p "$d/docs"
python3 -I - "$SRC" "$d/docs/Issues_Summary.md" <<'PY'
import sys
src, dst = sys.argv[1], sys.argv[2]
out, done = [], False
for line in open(src, encoding='utf-8').read().splitlines():
    s = line.strip()
    if s.startswith('|') and not done:
        cells = s.strip('|').split('|')
        low = [c.strip().lower() for c in cells]
        if 'description' in low:
            done = True
            i = low.index('description')
            cells[i] = ' Composes with '
            cells.append(' Extra ')
            if s is line.strip() and 'Description' in line:      # header row: rename the moved column
                cells[-1] = ' Notes '
            out.append('|' + '|'.join(cells) + '|')
            continue
    out.append(line)
open(dst, 'w', encoding='utf-8').write('\n'.join(out) + '\n')
PY
cmp -s "$SRC" "$d/docs/Issues_Summary.md" && bad "M5: mutation did not change the fixture" || { [ "$(run "$d")" -eq 0 ] && bad "M5 reordered-columns bad cell still PASSes (gate is index-keyed, not header-keyed)" || ok "M5 reordered-columns bad cell FAILs (header-keyed)"; }

# G2 (golden-FALSE, §11.4.201(1)): a Description cell that QUOTES a pipe as \| is ONE
# cell, not two. A naive split on every | cut the real CON-2015 row into a 3-word
# description and false-refused a complete summary. Self-contained fixture, so the
# case does not depend on what the tracked summary happens to contain.
d="$T/g2"; mkdir -p "$d/docs"
printf '%s\n' '# X_Summary' '' '| ID | Type | Status | Severity | Description |' '|---|---|---|---|---|' \
  "| CON-1 | Bug | Queued | Medium | generator writes '\\|---\\|---\\|' separators and undoes the earlier table normalisation |" \
  > "$d/docs/Issues_Summary.md"
[ "$(run "$d")" -eq 0 ] && ok "G2 escaped-pipe Description is one cell and PASSes (no false refusal)" || bad "G2 escaped-pipe Description false-refused"
# G3: the same fixture with the description cut to 3 words must still FAIL (the pipe fix did not blunt the gate).
d="$T/g3"; mkdir -p "$d/docs"
printf '%s\n' '# X_Summary' '' '| ID | Type | Status | Severity | Description |' '|---|---|---|---|---|' \
  "| CON-1 | Bug | Queued | Medium | too short \\| cell |" > "$d/docs/Issues_Summary.md"
[ "$(run "$d")" -ne 0 ] && ok "G3 a genuinely short escaped-pipe Description still FAILs" || bad "G3 short description passed"

d="$T/g1"; mkdir -p "$d/docs"; cp "$SRC" "$d/docs/Issues_Summary.md"
[ "$(run "$d")" -eq 0 ] && ok "G1 untouched copy PASSes (control needle: rows are still parsed)" || bad "G1 untouched copy does not PASS"

[ "$(sha256sum "$SRC" | cut -d' ' -f1)" = "$sum0" ] && ok "tracked Issues_Summary.md byte-identical after the run" || bad "tracked Issues_Summary.md changed"
echo "mutation test: ok=$pass fail=$fail"
[ "$fail" -eq 0 ] && echo "META PASS: CM-SUMMARY-CLARITY-DESCRIPTIONS is a genuine (non-bluff) gate"
[ "$fail" -eq 0 ]
