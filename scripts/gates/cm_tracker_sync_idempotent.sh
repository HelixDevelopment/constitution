#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# CM-TRACKER-SYNC-IDEMPOTENT (§11.4.106 D5 / §11.4.148): regenerating the project's
# trackers from the single-source-of-truth DATABASE twice in a row produces
# BYTE-IDENTICAL output. Two renders of the same DB that differ mean the renderer
# carries nondeterminism (a clock, a map iteration order, a random id) — which makes
# "the DB is the source of truth" untrue in practice: the derived documents cannot be
# re-derived, a diff of a re-render reports spurious change, and the §11.4.106 sync
# chain cannot tell a real edit from renderer noise.
#
# This gate is BEHAVIOURAL, not a source scan: it runs the declared renderer twice into
# two throwaway directories and compares the bytes. It also asserts the render is
# NON-EMPTY — the control needle that the renderer actually rendered something, so a
# renderer producing two empty files cannot pass as "identical" (§11.4.201(7)(b)).
#
# Renderer/DB are consumer DATA: WI_BIN (default scripts/workable-items/workable-items
# under the project root) and WI_DB (default docs/workable_items.db). Both are honoured
# only under HELIX_TEST_MODE=1 when they point OUTSIDE the project root, so the gate
# cannot be pointed at a stub renderer to make itself pass.
#
# Exit: 0 PASS · 1 FAIL (nondeterministic, empty render, or render command failed)
#       2 BLIND (renderer or DB absent — an honest "cannot check", never a PASS).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GATE="CM-TRACKER-SYNC-IDEMPOTENT"

resolve_root() {
  if [ "${HELIX_TEST_MODE:-0}" = "1" ] && [ -n "${PROJECT_ROOT:-}" ]; then printf '%s' "$PROJECT_ROOT"; return; fi
  git -C "${HERE:?}" rev-parse --show-toplevel 2>/dev/null || (cd "${HERE:?}/../.." && pwd)
}
ROOT="$(resolve_root)"
rooted() { case "$1" in "$ROOT"/*) return 0;; *) return 1;; esac; }

BIN="$ROOT/scripts/workable-items/workable-items"
DB="$ROOT/docs/workable_items.db"
[ -n "${WI_BIN:-}" ] && { if [ "${HELIX_TEST_MODE:-0}" = "1" ] && ! rooted "$WI_BIN"; then BIN="$WI_BIN"; else echo "$GATE: ignoring ambient WI_BIN (set HELIX_TEST_MODE=1 and a path outside the project root)" >&2; fi; }
[ -n "${WI_DB:-}" ] && { if [ "${HELIX_TEST_MODE:-0}" = "1" ] && ! rooted "$WI_DB"; then DB="$WI_DB"; else echo "$GATE: ignoring ambient WI_DB (set HELIX_TEST_MODE=1 and a path outside the project root)" >&2; fi; }

[ -x "$BIN" ] || { echo "$GATE: BLIND (renderer absent or not executable: $BIN)" >&2; exit 2; }
[ -f "$DB" ] || { echo "$GATE: BLIND (database absent: $DB)" >&2; exit 2; }
# A zero-byte DB is the §11.4.201(6) false-null trap: the renderer would emit two
# identical empty files and read as deterministic. Refuse to call that a PASS.
[ -s "$DB" ] || { echo "$GATE: BLIND (database is empty: $DB)" >&2; exit 2; }

T="$(mktemp -d)"; trap 'rm -rf "${T:?}"' EXIT
render() { # $1 = output dir
  "$BIN" sync db-to-md --db "$DB" --out-issues "$1/issues.md" --out-fixed "$1/fixed.md" >/dev/null 2>&1
}
mkdir -p "$T/a" "$T/b"
render "$T/a" || { echo "$GATE: FAIL (renderer exited non-zero on the first run)" >&2; exit 1; }
render "$T/b" || { echo "$GATE: FAIL (renderer exited non-zero on the second run)" >&2; exit 1; }
for f in issues.md fixed.md; do
  [ -s "$T/a/$f" ] || { echo "$GATE: FAIL (renderer produced no bytes for $f — nothing was rendered to compare)" >&2; exit 1; }
done
fail=0
for f in issues.md fixed.md; do
  if cmp -s "$T/a/$f" "$T/b/$f"; then
    echo "$GATE: ok $f byte-identical across two renders ($(wc -c < "$T/a/$f") bytes)" >&2
  else
    echo "$GATE: FAIL $f differs between two renders of the same database (renderer is nondeterministic)" >&2
    diff -u "$T/a/$f" "$T/b/$f" | head -12 >&2 || true
    fail=1
  fi
done
[ "$fail" -eq 0 ] && { echo "$GATE: PASS" >&2; exit 0; }
echo "$GATE: FAIL" >&2; exit 1
