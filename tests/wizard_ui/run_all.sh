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
# Invoked EXPLICITLY with a literal `bash <path>` per suite, not through a loop
# over a name list. The manifest census (config/full_suite_manifest.tsv) proves
# coverage by parsing this file for a literal invocation; a loop variable is
# invisible to that parse, which makes the members unverifiable and the suite
# refuse to run (§11.4.40). Four explicit lines buy machine-verifiable coverage.
if bash "$here/test_ui.sh"; then printf '=== test_ui OK\n'; else failed+=(test_ui); printf '=== test_ui FAILED\n'; fi
if bash "$here/test_banner.sh"; then printf '=== test_banner OK\n'; else failed+=(test_banner); printf '=== test_banner FAILED\n'; fi
if bash "$here/test_setup_integration.sh"; then printf '=== test_setup_integration OK\n'; else failed+=(test_setup_integration); printf '=== test_setup_integration FAILED\n'; fi
if bash "$here/test_mutations.sh"; then printf '=== test_mutations OK\n'; else failed+=(test_mutations); printf '=== test_mutations FAILED\n'; fi
if [ "${#failed[@]}" -eq 0 ]; then printf 'RUN_ALL: PASS\n'; exit 0; fi
printf 'RUN_ALL: FAIL (%s)\n' "${failed[*]}"; exit 1
