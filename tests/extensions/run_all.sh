#!/usr/bin/env bash
# shellcheck disable=SC2034  # T_NAME, OUT and RC are shared with lib.sh
# run_all.sh — runs every extension-engine suite: unit (python), cli, security, e2e, determinism,
# attacks (adversarial security review), round9 (S1 journal ownership, T1 non-canonical TMPDIR), reviewfix (E1 round-1 review regressions), provenance (wiring binding, clone portability, revocation,
# agent-side constructs, review-round mutants), integration (real git submodule add, both layouts), chaos, stress/perf, then the paired §1.1
# mutation tests. Each suite sandboxes itself under mktemp -d; nothing touches $HOME or this repo.
# Usage: bash tests/extensions/run_all.sh [--quick]   (--quick skips integration, chaos, stress, mutations)
# Exit: 0 every suite passed · 1 at least one failed.
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
quick=0; [ "${1:-}" = "--quick" ] && quick=1
failed=()
echo "=== test_unit.py"; if python3 -I "$here/test_unit.py"; then :; else failed+=(test_unit); fi
echo "=== pi-context-pruner/prune.test.mjs"; if node "$here/../../plugins/pi-context-pruner/prune.test.mjs"; then :; else failed+=(pi_context_pruner); fi
suites=(test_cli test_security test_e2e test_determinism test_attacks test_provenance test_reviewfix test_round9 test_round10 test_round11 test_round12 test_wiring_ledger test_ownership_e01 test_install_agent_extensions test_update_agent_extensions test_agent_extension_surface test_relinked_counter test_link_authority test_guard_hooks_registration)
[ "$quick" = 1 ] || suites+=(test_integration test_chaos test_stress_perf test_mutations test_wiring_ledger_mutations test_ownership_e01_mutations test_install_agent_extensions_mutation test_update_agent_extensions_mutation test_pi_context_pruner_mutation test_relinked_counter_mutation test_guard_hooks_registration_mutation)
for s in "${suites[@]}"; do
  echo "=== $s"; t0=$SECONDS
  if bash "$here/$s.sh"; then echo "=== $s OK ($((SECONDS-t0))s)"; else failed+=("$s"); echo "=== $s FAILED"; fi
done
if [ "${#failed[@]}" -eq 0 ]; then echo "RUN_ALL: PASS"; exit 0; fi
echo "RUN_ALL: FAIL (${failed[*]})"; exit 1
