#!/usr/bin/env bash
# cm_wizard_ui_block_consistent.sh — gate CM-WIZARD-UI-BLOCK-CONSISTENT
#
# ── Purpose ───────────────────────────────────────────────────────────────
# scripts/setup.sh is documented to be piped straight from curl, so it cannot
# source a library and instead carries an inline copy of the output convention whose
# canonical definition lives in scripts/lib/wizard_ui.sh (CON-651). Two copies of
# anything drift; this gate refuses a run in which they have (§11.4.227: extend,
# do not fork — a generated copy is VERIFIED, not trusted).
#
# It delegates the comparison to the ONE tool that owns it and does not re-derive
# its own diff: scripts/lib/sync_wizard_ui_block.sh --check.
#
# ── Usage ─────────────────────────────────────────────────────────────────
#   cm_wizard_ui_block_consistent.sh [--root DIR]
# ── Inputs ───────────────────────────────────────────────────────────────
#   DIR      via --root (default: the repo root this script lives in).
#   The canonical block source: scripts/lib/wizard_ui.sh (sourced by the checker).
#   The copy carriers: scripts/setup.sh, scripts/update.sh.
#
# ── Outputs ──────────────────────────────────────────────────────────────
#   One machine-readable verdict line on stdout:
#     CM-WIZARD-UI-BLOCK-CONSISTENT: PASS — <n> target(s) carry the canonical block
#     CM-WIZARD-UI-BLOCK-CONSISTENT: FAIL — <n> target(s) drifted
#     CM-WIZARD-UI-BLOCK-CONSISTENT: BLIND — <reason>
#   A FAIL also prints the fix command for each drifted target.
#
# ── Side-effects ─────────────────────────────────────────────────────────
#   None. Read-only: it compares text and prints; it never rewrites a carrier.
#   The fix is a separate, explicit invocation of sync_wizard_ui_block.sh --write.
#
# ── Dependencies ─────────────────────────────────────────────────────────
#   bash >= 4; scripts/lib/wizard_ui.sh; scripts/lib/sync_wizard_ui_block.sh.
#
# ── Cross-references ─────────────────────────────────────────────────────
#   docs/scripts/cm_wizard_ui_block_consistent.md (user guide)
#   docs/scripts/sync_wizard_ui_block.md, docs/scripts/wizard_ui.md
#   tests/gates/cm_wizard_ui_block_consistent_mutation_test.sh (paired §1.1 proof)
#   §11.4.18 (script docs), §11.4.227 (extend, do not fork)
#
# ── Exit codes ────────────────────────────────────────────────────────────
#   0 PASS  the embedded block equals the canonical library
#   1 FAIL  a target carries a different block (the fix command is printed)
#   2 BLIND the library or the checker cannot be read/run — never a pass
#   64 usage
# Read-only. Paired mutation test: cm_wizard_ui_block_consistent_mutation_test.sh.
# Classification: universal (§11.4.17).
set -uo pipefail
GATE="CM-WIZARD-UI-BLOCK-CONSISTENT"
root=""
while [ $# -gt 0 ]; do
  case "$1" in
    --root) [ $# -ge 2 ] || { echo "$GATE: --root needs a value" >&2; exit 64; }; root="$2"; shift 2 ;;
    -h|--help) sed -n '2,24p' "${BASH_SOURCE[0]}"; exit 0 ;;
    *) echo "$GATE: unknown argument $1" >&2; exit 64 ;;
  esac
done
[ -n "$root" ] || root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)"
syncer="$root/scripts/lib/sync_wizard_ui_block.sh"
lib="$root/scripts/lib/wizard_ui.sh"
[ -r "$syncer" ] || { echo "⚠ $GATE: BLIND (exit 2) — checker not found: $syncer"; exit 2; }
[ -r "$lib" ]    || { echo "⚠ $GATE: BLIND (exit 2) — canonical library not found: $lib"; exit 2; }
out=$(bash "$syncer" --check 2>&1); rc=$?
case "$rc" in
  0) printf 'PASS %s — the inline copy matches the canonical library\n' "$GATE"; exit 0 ;;
  1) printf 'FAIL %s — an embedded copy of the output convention has drifted:\n%s\n' "$GATE" "$out"
     printf 'Fix: bash scripts/lib/sync_wizard_ui_block.sh\n'; exit 1 ;;
  *) printf '⚠ %s: BLIND (exit 2) — the checker could not decide (rc=%s):\n%s\n' "$GATE" "$rc" "$out"; exit 2 ;;
esac
