#!/usr/bin/env bash
# test_scan_engine_classify.sh -- classification, suppression, redaction of the scan engine (design rev 3, 4.8, 4.10, T16).
# Purpose: every finding class end to end with the real scanner (alternates matrix legs), object-id suppression, unmapped findings, redaction and dedup.
# Usage: bash tests/security/test_scan_engine_classify.sh [engine copy]   Exit: 0 all hold; 1 a case failed; 2 environment error.
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
. "$here/scripts/lib/safe_rm.sh" || exit 2
. "$here/tests/security/lib/real_gitleaks.sh" || exit 2
bin="$(real_gitleaks_path)" || { echo "SKIP scanner-binary-absent"; exit 77; }
T="$(mktemp -d)"; trap 'safe_rm_rf "${T:?}"' EXIT
SCAN_ENGINE_GITLEAKS="$bin" timeout -s KILL 900 python3 -I "$here/tests/security/lib/classify_matrix.py" "$here" "$T" ${1:+"$1"}  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
