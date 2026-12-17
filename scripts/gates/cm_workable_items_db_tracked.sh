#!/usr/bin/env bash
# cm_workable_items_db_tracked.sh — CM-WORKABLE-ITEMS-DB-TRACKED gate (§11.4.95).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.95 makes the workable-items SQLite database a TRACKED repository
# artifact, not a local build product: "`git ls-files docs/workable_items.db`
# returns non-empty if DB exists on disk + `.gitignore` does NOT exclude it."
# Its paired §1.1 mutation is stated in the same anchor: "adds the DB to
# `.gitignore` → gate FAILs".
#
# This script asserts that property against a project root:
#   C1 the DB exists on disk (a consumer with no DB is an honest SKIP, exit 3 —
#      never a PASS, because nothing was verified);
#   C2 the root is the top of a git work tree (otherwise the instrument cannot
#      answer at all → BLIND, exit 2);
#   C3 the DB path is IN THE INDEX (`git ls-files --error-unmatch`);
#   C4 the ignore rules do NOT exclude it (the RULES, evaluated with
#      `git check-ignore --no-index`, must report nothing). Two instrument
#      facts, both measured on git 2.5x before this line was written: git
#      happily tracks a file that an ignore rule also matches (the index wins
#      for already-tracked paths), so C3 alone would PASS on the exact tree the
#      anchor's mutation describes; and `git check-ignore` WITHOUT `--no-index`
#      deliberately declines to report a tracked path as ignored, so a
#      default-mode check would be blind exactly where the anchor's mutation
#      puts the tree. `--no-index` is therefore load-bearing, not decoration
#      (§11.4.201(7)(c) — the path is part of the instrument).
#
# ── Control needle (§11.4.201(7)(b)) ────────────────────────────────────────
# "the DB is not ignored" and "the ignore instrument cannot see ignore rules"
# both print nothing. Before C4's verdict is believed, the SAME `git
# check-ignore` invocation is pointed at a needle path covered by a scratch
# excludes-file the gate itself writes; if the instrument does not report that
# needle as ignored, the gate is BLIND (exit 2) and claims nothing.
#
# ── Honest boundary (§11.4.6) ───────────────────────────────────────────────
# This gate proves the DB is tracked and not ignored. It does NOT prove the DB
# is readable, well-formed or schema-current — that is CM-WORKABLE-ITEMS-DB-PRESENT
# — and it does NOT prove the Markdown mirrors match the DB
# (CM-WORKABLE-ITEMS-MD-DB-IN-SYNC).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_workable_items_db_tracked.sh [--root <project-root>] [--db <relpath>] [--quiet]
#     --root DIR      project root (default: this script's repository)
#     --db RELPATH    DB path relative to the root (default: docs/workable_items.db)
#     --quiet         suppress PASS lines (FAIL/SKIP/BLIND lines always print)
#     -h|--help       print this header
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   The git index and ignore rules of <root>. No environment variable affects
#   the verdict (`--root`/`--db` are the only selectors).
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   `✅ PASS` / `❌ FAIL` per check, then a summary line.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Read-only with respect to the repository (no `git add`, no worktree write).
#   A needle excludes-file lives in a `mktemp -d`, removed on exit.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, git, mktemp. Parses clean under `bash -n`.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.95 (the anchor), §11.4.93 (the DB as SSoT), §11.4.30 (no versioned
#   build artifacts — the DB is deliberately NOT one), §11.4.201(6)/(7)(b),
#   §11.4.201(1), §1.1 (paired mutation:
#   cm_workable_items_db_tracked_mutation_test.sh), §11.4.18 (guide:
#   docs/scripts/cm_workable_items_db_tracked.md).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND · 3 SKIP (no DB on disk — nothing verified) · 64 usage.
#
# Classification: universal (§11.4.17).

set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)

GATE="CM-WORKABLE-ITEMS-DB-TRACKED"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
DB="docs/workable_items.db"
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --db) [ $# -ge 2 ] || { echo "${GATE}: --db needs a value" >&2; exit 64; }; DB="$2"; shift 2 ;;
        --quiet) QUIET=1; shift ;;
        -h|--help) sed -n '1,70p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done
[ -d "$ROOT" ] || { echo "${GATE}: BLIND -- root not found: $ROOT" >&2; exit 2; }
ROOT="$(cd "$ROOT" && pwd)"
command -v git >/dev/null 2>&1 || { echo "${GATE}: BLIND -- git is not available" >&2; exit 2; }

FAILN=0
say()  { [ "$QUIET" -eq 1 ] || echo "$@"; }
pass() { say "✅ PASS  $1"; }
fail() { echo "❌ FAIL  $1"; FAILN=$((FAILN + 1)); }
blind() { echo "${GATE}: BLIND -- $1" >&2; exit 2; }

G() { git -c core.hooksPath=/dev/null -C "${ROOT:?}" "$@"; }

# ── C2 (before any verdict): is the root a git work tree we can interrogate? ─
G rev-parse --is-inside-work-tree >/dev/null 2>&1 \
    || blind "$ROOT is not inside a git work tree — tracked-ness cannot be judged"

top="$(G rev-parse --show-toplevel 2>/dev/null || true)"
[ -n "$top" ] || blind "git did not report a work-tree top-level for $ROOT"
if [ "$(CDPATH='' cd -- "$top" 2>/dev/null && pwd -P)" != "$(CDPATH='' cd -- "$ROOT" 2>/dev/null && pwd -P)" ]; then
    blind "$ROOT is not the TOP of its git work tree ($top) — a nested path would judge the wrong repository"
fi

# ── Control needle: certify the ignore instrument BEFORE believing a null ────
needle_dir="$(mktemp -d "${TMPDIR:-/tmp}/cm_widb_tracked.XXXXXX")" || blind "cannot create a scratch dir"
trap 'rm -rf -- "${needle_dir:?}"' EXIT
printf '%s\n' "cm-widb-needle-$$" > "${needle_dir:?}/excludes"
needle_rel="cm-widb-needle-$$"
if ! G -c core.excludesFile="${needle_dir:?}/excludes" check-ignore -q --no-index -- "$needle_rel" >/dev/null 2>&1; then
    blind "the ignore instrument did not report a scratch needle as ignored (a null on the DB would be blindness, not a clean result)"
fi
say "✅ PASS  control needle: 'git check-ignore' reports an ignored path"

# ── C1: the DB exists on disk ────────────────────────────────────────────────
if [ ! -f "$ROOT/$DB" ]; then
    echo "⏭  SKIP  C1 no ${DB} at ${ROOT} — nothing to verify; a project without the §11.4.93 database is out of this gate's scope"
    echo "----------------------------------------------------------------------"
    echo "⏭  ${GATE}: SKIP — the tracked-DB property is vacuous here (no DB on disk)"
    exit 3
fi
pass "C1 database present at ${DB}"

# ── C3: the DB path is in the index ─────────────────────────────────────────
if G ls-files --error-unmatch -- "$DB" >/dev/null 2>&1; then
    pass "C3 ${DB} is tracked in the git index"
else
    fail "C3 ${DB} exists on disk but is NOT tracked (git ls-files --error-unmatch fails) — §11.4.95 requires the DB in the repository, not only in a working tree"
fi

# ── C4: the ignore rules do not exclude it ──────────────────────────────────
G check-ignore -q --no-index -- "$DB" >/dev/null 2>&1
ci_rc=$?
case "$ci_rc" in
    0) fail "C4 an ignore rule excludes ${DB} — §11.4.95 forbids it, and the anchor's paired mutation is exactly this tree" ;;
    1) pass "C4 no ignore rule excludes ${DB} (rules evaluated with --no-index)" ;;
    *) blind "git check-ignore exited ${ci_rc} for ${DB} — the ignore verdict is undeterminable, which is not a clean result" ;;
esac

echo "----------------------------------------------------------------------"
if [ "$FAILN" -ne 0 ]; then
    echo "❌ ${GATE}: FAIL -- $FAILN check(s) failed"
    exit 1
fi
echo "✅ ${GATE}: PASS — ${DB} is tracked and not gitignored"
exit 0
