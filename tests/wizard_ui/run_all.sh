#!/usr/bin/env bash
# tests/wizard_ui/run_all.sh
#
# ── Purpose ──────────────────────────────────────────────────────────────────
#   Run every CON-651 wizard-presentation suite: the output-convention unit tests,
#   the banner degradation matrix, the setup.sh integration assertions and the
#   paired §1.1 mutations that prove those assertions can fail.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash tests/wizard_ui/run_all.sh
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 every suite passed · 1 at least one suite failed.
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §11.4.4(b), §1.1. Docs: docs/scripts/wizard_ui.md
# Classification: universal (§11.4.17).
set -uo pipefail
here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
failed=()
for s in test_ui test_banner test_setup_integration test_mutations; do
  printf '=== %s\n' "$s"
  if bash "$here/$s.sh"; then printf '=== %s OK\n' "$s"; else failed+=("$s"); printf '=== %s FAILED\n' "$s"; fi
done
if [ "${#failed[@]}" -eq 0 ]; then printf 'RUN_ALL: PASS\n'; exit 0; fi
printf 'RUN_ALL: FAIL (%s)\n' "${failed[*]}"; exit 1
