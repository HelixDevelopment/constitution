#!/usr/bin/env bash
# test_scan_engine_generator.sh -- generator matrix for the trusted gitleaks config (design rev 3, 7.2.13, T4).
# Purpose: config/security/gitleaks_history.toml is GENERATED from the pinned gitleaks binary by
# scripts/security/lib/gen_trusted_gitleaks_config.py with path allowlists (D14) and line-target allowlists
# (D15) removed. This test drives the generator against the REAL binary and proves: determinism, parse-back
# equality with an independently computed expected dict, no paths / line target / empty entry, the real binary
# loads the result, the six-needle table (default config finds 1 of 6, the generated config 6 of 6), mutants
# SM35 SM36 SM37 SM47 are caught, malformed input is refused, and the vendored file equals the regeneration.
# Needs the real gitleaks (SCAN_ENGINE_GITLEAKS); without it: SKIP, exit 77, never GREEN (section 11.4.289).
# Usage: SCAN_ENGINE_GITLEAKS=/path/to/gitleaks bash tests/security/test_scan_engine_generator.sh
# Exit: 0 all hold; 1 a case failed; 2 environment error; 77 real binary absent.
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/../.." && pwd)"
. "$here/tests/security/lib/real_gitleaks.sh" || { echo "env: lib missing" >&2; exit 2; }
. "$here/scripts/lib/safe_rm.sh" || exit 2
bin="$(real_gitleaks_path 2>/dev/null)" || { echo "SKIP scanner-binary-absent-or-pin-mismatch"; exit 77; }
T="$(mktemp -d)"; trap 'safe_rm_rf "${T:?}"' EXIT
python3 -I "$here/tests/security/lib/generator_matrix.py" "$here" "$bin" "$T"
