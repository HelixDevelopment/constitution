#!/usr/bin/env bash
# shellcheck disable=SC2034  # T_NAME shared with lib.sh
# tests/pi-constitution/run_all.sh — runs every pi-constitution test suite:
# unit, integration, e2e, determinism, security, cli, provenance, stress/perf, mutations, chaos.
#
# Usage: bash tests/pi-constitution/run_all.sh [--quick]
#   --quick  skips stress/perf, mutations (slower suites)
# Exit: 0 every suite passed · 1 at least one failed.
#
# Every suite is fully deterministic: no dependence on pi's LLM to invoke tools (except best-effort
# e2e/cli), no LLM calls anywhere, no writes to $HOME, all sandboxes under mktemp -d.
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
. "$REPO/scripts/lib/safe_rm.sh"
export CONSTITUTION_JEV_HOOK=off
export GIT_CONFIG_NOSYSTEM=1

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
quick=0; [ "${1:-}" = "--quick" ] && quick=1
failed=()
skipped=()          # CON-661: members that exited 77 with the runner's canonical SKIP contract
skip_codes=()
run_suite() {
  local name="${1:?missing suite name}"
  local script="$here/test_$name.sh"
  local out rc last code
  echo "=== $name"
  out="$(bash "$script" 2>&1)"; rc=$?
  printf '%s\n' "$out"
  if [ "$rc" -eq 0 ]; then echo "=== $name OK"; return 0; fi
  # A member whose REQUIRED TOPOLOGY is absent reports SKIP reason=<closed code> as its last non-empty
  # line and exits 77 (scripts/run_full_suite.sh). Any other non-zero status is a FAIL. Without this,
  # a missing prerequisite was aggregated as a FAIL and the whole unit could never be green on a clean
  # host (the section 11.4.201(1) false positive this fixes).
  last="$(printf '%s\n' "$out" | grep -v '^[[:space:]]*$' | tail -1)"
  case "$last" in
    "SKIP reason="*)
      code="${last#SKIP reason=}"
      case "$code" in
        topology_unsupported|hardware_not_present|credentials_absent|artifact_not_yet_built|geo_restricted|operator_attended|network_unreachable_external|feature_disabled_by_config)
          skipped+=("$name"); skip_codes+=("$code"); echo "=== $name SKIP ($code)"; return 0 ;;
        *) echo "=== $name FAILED (SKIP reason outside the closed section 11.4.69 set: $code)"
           failed+=("$name"); return 0 ;;
      esac ;;
    *) failed+=("$name"); echo "=== $name FAILED"; return 0 ;;
  esac
}

run_suite unit
run_suite integration
run_suite e2e
run_suite determinism
run_suite security
run_suite attacks
run_suite cli
run_suite provenance
[ "$quick" = 1 ] || run_suite stress_perf
[ "$quick" = 1 ] || run_suite mutations
[ "$quick" = 1 ] || run_suite chaos

if [ "${#failed[@]}" -ne 0 ]; then echo "RUN_ALL: FAIL (${failed[*]})"; exit 1; fi
if [ "${#skipped[@]}" -ne 0 ]; then
  # Honest SKIP: name every skipped member with its own code, then the one line the runner reads.
  # A SKIP is never a PASS: the unproven members stay visible here and in the suite verdict.
  printf 'RUN_ALL: SKIP (members with an absent prerequisite: %s)\n' "${skipped[*]}"
  for i in "${!skipped[@]}"; do printf '  skipped %s reason=%s\n' "${skipped[$i]}" "${skip_codes[$i]}"; done
  echo "SKIP reason=${skip_codes[0]}"
  exit 77
fi
echo "RUN_ALL: PASS"; exit 0
