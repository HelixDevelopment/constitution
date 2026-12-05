#!/usr/bin/env bash
# scripts/lib/sync_wizard_ui_block.sh
#
# ── Purpose ──────────────────────────────────────────────────────────────────
#   Keep the ONE output convention honest. The canonical implementation of the
#   logging + banner convention lives in scripts/lib/wizard_ui.sh between the
#   markers
#       # >>> WIZARD_UI_SHARED ... >>>
#       # <<< WIZARD_UI_SHARED <<<
#   scripts/setup.sh carries an identical copy of that block, because it is
#   documented to be piped straight from curl (`curl -fsSL .../setup.sh | bash`)
#   and therefore has NO checkout to source a library from (CON-651).
#
#   Two copies of anything drift. This tool removes the drift instead of
#   documenting it: it copies the marked block from the library into the target
#   (the default), or verifies the two are byte-identical (--check). The paired
#   gate scripts/gates/cm_wizard_ui_block_consistent.sh runs --check in the
#   pre-build sweep, so a hand edit to either copy cannot land.
#
#   Why not simply source the library from setup.sh? Because in the curl one-liner
#   there is no library on disk. A `source` that silently no-ops when the file is
#   missing would leave setup.sh without its logging convention in exactly the run
#   most operators use. An embedded, mechanically-synchronised copy is the honest
#   way to satisfy both constraints, and it is why this tool exists.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash scripts/lib/sync_wizard_ui_block.sh                 # sync every target
#   bash scripts/lib/sync_wizard_ui_block.sh --check         # verify only (gate)
#   bash scripts/lib/sync_wizard_ui_block.sh --target FILE   # one file
#   bash scripts/lib/sync_wizard_ui_block.sh --list          # show target list
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   scripts/lib/wizard_ui.sh — the canonical source of the marked block.
#   Each target must contain both markers exactly once.
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   Human lines in the scripts/lib convention ("==> " / "  ok " / "  xx ").
#   With --check nothing is written at all.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Default mode rewrites the marked block of each target: atomic (temp file in
#   the same directory + rename), mode preserved, and `bash -n` re-checked after
#   the write so a sync can never leave an unparsable script behind.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash >= 4.2, sed, awk, mktemp, bash -n.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 synced / --check PASS · 1 a target is stale (--check) or a write/parse
#   check failed · 2 usage error or the library's markers are missing/duplicated ·
#   3 BLIND — the library itself is unreadable (never reported as "in sync").
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §11.4.227 (extend, do not fork; a generated copy is verified, not trusted),
#   §11.4.201 (BLIND is its own outcome, never a pass), §11.4.18 (this block +
#   docs/scripts/sync_wizard_ui_block.md), §11.4.50 (deterministic: the same
#   library always produces the same block).
#   Docs: docs/scripts/sync_wizard_ui_block.md, docs/scripts/wizard_ui.md
#   Gate: scripts/gates/cm_wizard_ui_block_consistent.sh
#   Tests: tests/wizard_ui/test_block_consistency.sh
# Classification: universal (§11.4.17).

set -uo pipefail

BEGIN_MARK='# >>> WIZARD_UI_SHARED'
END_MARK='# <<< WIZARD_UI_SHARED <<<'
SELF_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P) || exit 2
LIB="$SELF_DIR/wizard_ui.sh"
ROOT=$(cd -- "$SELF_DIR/../.." && pwd -P) || exit 2

# The files that carry an embedded copy of the convention.
DEFAULT_TARGETS=(
  "$ROOT/scripts/setup.sh"
)

MODE=sync
declare -a TARGETS=()
while [ $# -gt 0 ]; do
  case "$1" in
    --check) MODE=check; shift ;;
    --target) [ $# -ge 2 ] || { printf 'sync_wizard_ui_block: --target needs a value\n' >&2; exit 2; }; TARGETS+=("$2"); shift 2 ;;
    --target=*) TARGETS+=("${1#*=}"); shift ;;
    --list) for t in "${DEFAULT_TARGETS[@]}"; do printf '%s\n' "$t"; done; exit 0 ;;
    -h|--help) sed -n '2,52p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) printf 'sync_wizard_ui_block: unknown argument: %s\n' "$1" >&2; exit 2 ;;
  esac
done
[ "${#TARGETS[@]}" -gt 0 ] || TARGETS=("${DEFAULT_TARGETS[@]}")

# --- extract the marked block from a file; 1 when the markers are not exactly one pair
extract_block() {
  local f=$1 n_begin n_end
  [ -r "$f" ] || return 2
  n_begin=$(grep -c "^$BEGIN_MARK" "$f" 2>/dev/null || printf '0')
  n_end=$(grep -c "^$END_MARK\$" "$f" 2>/dev/null || printf '0')
  if [ "${n_begin:-0}" -ne 1 ] || [ "${n_end:-0}" -ne 1 ]; then
    printf 'sync_wizard_ui_block: %s: expected exactly one BEGIN/END marker, found %s/%s\n' \
      "$f" "${n_begin:-0}" "${n_end:-0}" >&2
    return 1
  fi
  sed -n "/^$BEGIN_MARK/,/^$END_MARK\$/p" "$f"
}

# BLIND is its own outcome: an unreadable library must never read as "in sync".
if [ ! -r "$LIB" ]; then
  printf '==> sync_wizard_ui_block\n  xx BLIND (exit 3): canonical library unreadable: %s\n' "$LIB" >&2
  exit 3
fi
if ! CANON=$(extract_block "$LIB"); then
  printf '  xx the canonical library is malformed (see above)\n' >&2
  exit 2
fi
# Control needle (§11.4.273): an extraction that yields nothing is a broken
# instrument, not a clean result.
if [ -z "$CANON" ]; then
  printf '==> sync_wizard_ui_block\n  xx BLIND (exit 3): extracted an EMPTY block from %s\n' "$LIB" >&2
  exit 3
fi

rc=0
for t in "${TARGETS[@]}"; do
  if ! have=$(extract_block "$t"); then rc=1; continue; fi
  if [ "$have" = "$CANON" ]; then
    [ "$MODE" = check ] && printf '  ok %s\n' "${t#"$ROOT"/}"
    continue
  fi
  if [ "$MODE" = check ]; then
    printf '  xx %s carries a DIFFERENT copy of the shared block\n' "${t#"$ROOT"/}" >&2
    printf '     fix: bash scripts/lib/sync_wizard_ui_block.sh\n' >&2
    rc=1
    continue
  fi
  # Rewrite the marked block atomically: keep everything before BEGIN, drop the
  # stale block, emit the canonical one, then keep everything after END.
  tmp=$(mktemp "$(dirname -- "$t")/.wizard_ui_sync.XXXXXX") || { rc=1; continue; }
  if ! {
        sed -n "1,/^$BEGIN_MARK/p" "$t" | sed '$d'
        printf '%s\n' "$CANON"
        sed -n "/^$END_MARK\$/,\$p" "$t" | sed '1d'
      } >"$tmp" 2>/dev/null; then
    printf '  xx %s: could not rebuild the file — NOT written\n' "${t#"$ROOT"/}" >&2
    rm -f -- "$tmp"; rc=1; continue
  fi
  if ! bash -n "$tmp" 2>/dev/null; then
    printf '  xx %s: the synced result would not parse — NOT written\n' "${t#"$ROOT"/}" >&2
    rm -f -- "$tmp"; rc=1; continue
  fi
  chmod --reference="$t" "$tmp" 2>/dev/null || true
  if mv -f -- "$tmp" "$t"; then
    printf '  ok synced %s\n' "${t#"$ROOT"/}"
  else
    printf '  xx %s: could not replace the file\n' "${t#"$ROOT"/}" >&2
    rm -f -- "$tmp"; rc=1
  fi
done

[ "$MODE" = check ] && exit "$rc"
exit "$rc"
