#!/usr/bin/env bash
# tests/update/run_all.sh — runs the scripts/update.sh suites: unit, scenarios, paired mutations.
# Each scenario builds real git repositories in its own mktemp -d sandbox (no network, no HOME writes).
# Usage: bash tests/update/run_all.sh   Exit: 0 all passed · 1 at least one failed.
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
failed=()
for s in test_unit test_update test_mutations; do
  echo "=== $s"; t0=$SECONDS
  if bash "$here/$s.sh"; then echo "=== $s OK ($((SECONDS-t0))s)"; else failed+=("$s"); echo "=== $s FAILED"; fi
done
if [ "${#failed[@]}" -eq 0 ]; then echo "RUN_ALL: PASS"; exit 0; fi
echo "RUN_ALL: FAIL (${failed[*]})"; exit 1
