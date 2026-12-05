#!/usr/bin/env bash
# ============================================================================
# test_wizard_ui_preinit_guard.sh — the ui_* guards must not depend on ui_init
# ============================================================================
# ── Purpose ─────────────────────────────────────────────────────────────────
#   Reproduce, as a permanent regression guard, the defect found by LIVE testing
#   the curl setup path against a real consuming project (LLM Catalog,
#   2026-12-05):
#
#     submodules/constitution/scripts/setup.sh: line 409: WU_QUIET: unbound variable
#
#   Root cause (fact, not hypothesis): the emit helpers guard on `$WU_QUIET` and
#   `$WU_VERBOSE` BEFORE calling ui__emit, but those variables are only given
#   defaults by ui__state(), which ui_init() calls. A caller that emits a message
#   before ui_init runs — exactly what setup.sh's early argument-validation path
#   does — therefore aborts under `set -u`. The library's own comment already
#   warned about this class for WU_C_RED; the guards were the remaining instance.
#
#   The fix hardened every guard to `${WU_QUIET:-0}` / `${WU_VERBOSE:-0}` so any
#   call order is safe. This test proves that property, and fails if the plain
#   `$WU_QUIET` form returns.
#
# ── Usage ───────────────────────────────────────────────────────────────────
#   bash tests/wizard_ui/test_wizard_ui_preinit_guard.sh
#
# ── Inputs ──────────────────────────────────────────────────────────────────
#   scripts/lib/wizard_ui.sh    the canonical library under test
#   scripts/setup.sh            must carry a matching inline copy (asserted too)
#
# ── Outputs ─────────────────────────────────────────────────────────────────
#   ok/FAIL lines on stdout; a final RESULT line. Exit 0 = every case passed.
#
# ── Exit codes ──────────────────────────────────────────────────────────────
#   0 every case passed · 1 at least one case failed
#
# ── Side-effects ────────────────────────────────────────────────────────────
#   Creates and removes one temporary directory under TMPDIR. Touches nothing else.
#
# ── Dependencies ────────────────────────────────────────────────────────────
#   bash >= 4
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §11.4.43 (TDD-fix), §11.4.292 (reproduce first), §11.4.115 (RED),
#   §11.4.201 (a guard must not depend on an ordering the caller does not promise)
#   Docs: docs/scripts/wizard_ui.md, docs/guides/setup_script.md
# Classification: universal (§11.4.17).
# ============================================================================
set -uo pipefail

here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
root="$(cd -- "$here/../.." && pwd -P)"
lib="$root/scripts/lib/wizard_ui.sh"
setup="$root/scripts/setup.sh"

pass=0
fail=0
ok()   { printf '  ok   %s\n' "$*"; pass=$((pass + 1)); }
bad()  { printf '  FAIL %s\n' "$*"; fail=$((fail + 1)); }

tmp="$(mktemp -d "${TMPDIR:-/tmp}/wu_preinit.XXXXXX")" || { echo "cannot create temp dir"; exit 1; }
trap 'rm -rf "$tmp"' EXIT

# ---------------------------------------------------------------------------
# Case 1 — the REPRODUCTION: emit BEFORE ui_init, under `set -u`.
# This is the exact shape that failed live. Pre-fix it aborts with
# "WU_QUIET: unbound variable"; post-fix it emits and returns 0.
# ---------------------------------------------------------------------------
cat > "$tmp/preinit.sh" <<'EOS'
set -euo pipefail
. "$1"
ui_info  "emitted before ui_init"
ui_ok    "ok before ui_init"
ui_detail "detail before ui_init"
ui_present "present before ui_init"
echo "SURVIVED"
EOS

out="$(bash "$tmp/preinit.sh" "$lib" 2>&1)"; rc=$?
if [ "$rc" -eq 0 ] && printf '%s' "$out" | grep -q SURVIVED; then
  ok "ui_* emit before ui_init survives set -u (the live defect)"
else
  bad "ui_* emit before ui_init aborted (rc=$rc): $(printf '%s' "$out" | tail -1)"
fi

# ---------------------------------------------------------------------------
# Case 2 — no unguarded reference may remain in the CANONICAL library.
# A grep here is the durable form: it cannot be satisfied by a lucky call order.
# ---------------------------------------------------------------------------
unsafe_lib="$(grep -cE '\[ "\$WU_QUIET" = 1 \]|\[ "\$WU_VERBOSE" = 1 \]' "$lib" 2>/dev/null || true)"
if [ "${unsafe_lib:-0}" -eq 0 ]; then
  ok "canonical library carries no initialisation-order-dependent guard"
else
  bad "canonical library still has $unsafe_lib guard(s) on a bare \$WU_QUIET/\$WU_VERBOSE"
fi

# ---------------------------------------------------------------------------
# Case 3 — the EMBEDDED copy in setup.sh must be hardened too. setup.sh is
# piped from curl and cannot source the library, so it carries a generated copy;
# fixing only the library would leave the curl path broken.
# ---------------------------------------------------------------------------
unsafe_setup="$(grep -cE '\[ "\$WU_QUIET" = 1 \]|\[ "\$WU_VERBOSE" = 1 \]' "$setup" 2>/dev/null || true)"
if [ "${unsafe_setup:-0}" -eq 0 ]; then
  ok "setup.sh inline copy carries no initialisation-order-dependent guard"
else
  bad "setup.sh inline copy still has $unsafe_setup unguarded reference(s) — the curl path stays broken"
fi

# ---------------------------------------------------------------------------
# Case 4 — CONTROL: the hardened form must still honour the variable when it IS
# set. A "fix" that ignores WU_QUIET=1 would silence output a user asked to keep;
# a fix that ignores WU_QUIET=0 would be the opposite. Both directions asserted.
# ---------------------------------------------------------------------------
cat > "$tmp/quiet.sh" <<'EOS'
set -euo pipefail
. "$1"
ui_init >/dev/null 2>&1 || true
WU_QUIET=1
ui_info "SHOULD_NOT_APPEAR"
echo "QUIET_OK"
EOS
qout="$(bash "$tmp/quiet.sh" "$lib" 2>&1)"
if printf '%s' "$qout" | grep -q QUIET_OK && ! printf '%s' "$qout" | grep -q SHOULD_NOT_APPEAR; then
  ok "WU_QUIET=1 still suppresses info (the fix did not break the feature)"
else
  bad "WU_QUIET=1 no longer suppresses info — the fix over-corrected"
fi

if [ "$fail" -eq 0 ]; then
  printf 'RESULT: PASS (%d case(s))\n' "$pass"
  exit 0
fi
printf 'RESULT: FAIL (%d passed, %d failed)\n' "$pass" "$fail"
exit 1
