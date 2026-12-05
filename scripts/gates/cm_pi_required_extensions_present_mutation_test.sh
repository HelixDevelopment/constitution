#!/usr/bin/env bash
# cm_pi_required_extensions_present_mutation_test.sh — §1.1 paired mutation for
# CM-PI-REQUIRED-EXTENSIONS-PRESENT (§11.4.304).
#
# Purpose
#     Prove the Pi required-extension gate is load-bearing: every invariant it claims
#     must be observably destroyed by a mutation, so a gate whose mutants all survive
#     is decoration rather than enforcement (§1.1).
#
# Why this file is a thin forwarder
#     The real, comprehensive mutation suite already exists at
#     tests/extensions/test_pi_required_packages_mutation.sh — 8 cases, including M7
#     which forces the suite RED on exactly its target. It is named after the ENGINE
#     (install_pi_required_packages.sh) rather than after the GATE, so the badge's
#     pairing detector (which looks for <gate-name>_mutation_test.sh) could not see it
#     and reported the gate UNPAIRED, leaving the Gates badge amber at 226/227.
#
#     The fix is this shim, not a rename: renaming would move a suite other callers may
#     reference, and duplicating 8 cases here would create two sources of truth that
#     drift. This delegates, so there is exactly one implementation.
#
# Usage
#     bash scripts/gates/cm_pi_required_extensions_present_mutation_test.sh
#
# Outputs
#     the delegated suite's own output; a final line naming this shim if it is missing
#
# Exit codes
#     0  every mutation was detected (the gate is load-bearing)
#     1  at least one mutation survived (the gate is decoration)
#     2  BLIND — the delegated suite is absent. Never 0: a missing mutation suite is
#        not a passing one (§11.4.201(6)).
#
# Side effects
#     none of its own (the delegated suite uses its own mktemp fixtures)
#
# Dependencies
#     bash; tests/extensions/test_pi_required_packages_mutation.sh
#
# Cross-references
#     scripts/gates/cm_pi_required_extensions_present.sh  §11.4.304  §1.1  §11.4.201(6)
set -uo pipefail

SELF_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P) || exit 2
ROOT=$(cd -- "$SELF_DIR/../.." && pwd -P) || exit 2
SUITE="$ROOT/tests/extensions/test_pi_required_packages_mutation.sh"

if [ ! -f "$SUITE" ]; then
    echo "BLIND: paired mutation suite is missing: $SUITE" >&2
    echo "  A gate with no mutation suite is unvalidated instrumentation, not a passing gate (§1.1/§11.4.201(6))." >&2
    exit 2
fi

exec bash "$SUITE" "$@"
