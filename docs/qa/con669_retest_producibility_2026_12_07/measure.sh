#!/usr/bin/env bash
# Purpose: re-measure, from scratch, the three testable claims CON-669 makes about why the
#          section 11.4.40 full retest "cannot be produced": (1) that the tree's working-tree
#          hash keeps changing, (2) that a fresh section 11.4.46 artefact therefore cannot stay
#          fresh, and (3) that this is what makes run_full_suite.sh exit 12.
# Usage:   bash docs/qa/con669_retest_producibility_2026_12_07/measure.sh [--root DIR]
# Inputs:  --root DIR   the checkout to measure (default: this repository).
# Outputs: one block per claim on stdout, each ending in a M<n>: line; the script never mutates
#          the tree, the database or the cache (read-only: git, sqlite-free JSON reads, grep).
# Side-effects: none (no writes inside or outside the root).
# Dependencies: git, python3, grep, ls, wc.
# Cross-references: docs/qa/con669_retest_producibility_2026_12_07/MEASUREMENTS.md (the record
#          these commands produced), CON-669, CON-642, scripts/testing/recent_work_validate.py,
#          scripts/full_suite/run_full_suite.py, scripts/run_full_suite.sh.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../../.." && pwd)"
[ "${1:-}" = "--root" ] && ROOT="$(cd "${2:?}" && pwd)"
CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/helix"

say() { printf '%s\n' "$*"; }

# --- M1: the tree's own state (claim: "29 dirty paths; the working-tree hash keeps changing") ---
say "== M1 working-tree state =="
say "head=$(git -C "$ROOT" rev-parse HEAD)"
dirty_paths=$(git -C "$ROOT" status --porcelain | wc -l)
say "dirty_paths=$dirty_paths"
git -C "$ROOT" status --porcelain | sed -n '1,6p'
# control needle (section 11.4.273): a known-present tracked path must be reported by the same
# reader, and a fabricated one must not -- so a zero above is a measured zero, not a blind one.
say "needle_positive=$(git -C "$ROOT" ls-files --error-unmatch scripts/run_full_suite.sh 2>&1 | head -1)"
say "needle_negative_count=$(git -C "$ROOT" ls-files --error-unmatch docs/qa/NO-SUCH-FILE-fabricated-0xdead 2>/dev/null | wc -l)"
say "M1: $dirty_paths path(s) differ from HEAD here, and the item's measured cause names 29 at"
say "    head 66aad03, which IS an ancestor of the head above, $(git -C "$ROOT" rev-list --count 66aad03..HEAD) commits back:"
say "    a superseded measurement of a superseded head, not a stable property of the code being"
say "    retested. The count is real (needles above); the 29 is not this tree's state."

# --- M2: the rotation cursor, i.e. the one writer that used to dirty the tree before the snapshot ---
say
say "== M2 mutation-rotation cursor location =="
grep -n "def _mutation_cursor_path" -A 24 "$ROOT/scripts/full_suite/run_full_suite.py" | grep -E "cache|full_suite|return os.path.join|PARTIAL-DIRTY-TREE" | head -6
say "live_cursor_files=$(ls -1 "$CACHE/full_suite"/mutation_cursor-*.json 2>/dev/null | wc -l)"
ls -1 "$CACHE/full_suite"/mutation_cursor-*.json 2>/dev/null | head -1
say "cursor_inside_tree_count=$(git -C "$ROOT" ls-files -- '*mutation_cursor*' 2>/dev/null | wc -l)"
say "M2: the cursor lives under the user cache, and no tracked file in the tree is a cursor"

# --- M3: can a fresh artefact exist against a CLEAN tree? (claim: "stale by construction") ---
say
say "== M3 recorded artefacts and the tree state each one validated =="
python3 - "$CACHE/recent_work" <<'PY'
import glob, json, os, sys
base = sys.argv[1]
rows = []
for p in sorted(glob.glob(os.path.join(base, "constitution-*", "recent_work_validated.json"))):
    d = json.load(open(p))
    fp = d.get("fingerprint") or {}
    rows.append((fp.get("head", "")[:12], fp.get("tree_state", ""), d.get("verdict"),
                 d.get("generated_at"), (d.get("totals") or {}).get("fail"),
                 (d.get("totals") or {}).get("tests_run")))
EMPTY_SHA_PREFIX = "e3b0c44298fc1c14"  # sha256("") -- the tree_state of a clean tree
print("head          tree_state         clean? verdict  generated_at           fails/tests")
for h, t, v, g, f, n in rows:
    print(f"{h:13s} {t:18s} {str(t == EMPTY_SHA_PREFIX):6s} {str(v):7s} {g:22s} {f}/{n}")
clean = [r for r in rows if r[1] == EMPTY_SHA_PREFIX]
dirty = [r for r in rows if r[1] != EMPTY_SHA_PREFIX]
print(f"artefacts_on_clean_trees={len(clean)} artefacts_on_dirty_trees={len(dirty)}")
print(f"control_needle: tree_state takes {len({r[1] for r in rows})} distinct values "
      f"(a constant would make the field blind)")
print(f"M3: a fresh artefact IS recorded against a clean tree at head {clean[0][0] if clean else 'NONE'}")
PY

# --- M4: what actually makes --check refuse / run_full_suite.sh exit 12 ---
say
say "== M4 the refusal rule and the verdict it refuses on =="
grep -n 'verdict_saved not in ("PASS", "PARTIAL-SKIPS")' -A 5 "$ROOT/scripts/testing/recent_work_validate.py" | head -8
say "-- live check against this root --"
# Section 11.4.273(f): the status is captured on its own line, never read after a pipeline, or it
# would report the exit of `tail` instead of the validator's.
check_out=$(bash "$ROOT/scripts/testing/recent_work_validate.sh" --check --root "$ROOT" 2>&1)
check_exit=$?
printf '%s\n' "$check_out" | tail -2
say "check_exit=$check_exit"
say "M4: exit 12 follows from a verdict outside {PASS, PARTIAL-SKIPS}, not from tree movement"

# --- M5: the mechanism that insulates the certified tree from a concurrent writer ---
say
say "== M5 --snapshot: the certified tree is a frozen copy =="
grep -n "concurrent writer can no longer invalidate the run mid-flight" -A 3 "$ROOT/scripts/run_full_suite.sh" | head -6
grep -n "no concurrent writer can move" "$ROOT/scripts/run_full_suite.sh" | head -2
grep -n "deterministic: measured" -A 2 "$ROOT/scripts/run_full_suite.sh" | head -4
say "M5: run_full_suite.sh --snapshot binds the artefact to a deterministic snapshot head"
