#!/usr/bin/env bash
# test_scan_engine_transfer.sh -- mirror, transfer and completeness tests of the scan engine (design rev 3, 4.2, 4.4, 4.9, T10).
# Purpose: a fresh scanner-owned bare mirror is filled by `git fetch` over a local upload-pack pipe wanting every object id
# (reachable, orphan, reflog-only, ref-at-blob/tree, worktree-private); read-back, superset, closure, no shallow file,
# no scanner config in the mirror root; stderr or a budget overrun on the fetch is INCONCLUSIVE; the source stays untouched.
# Usage: bash tests/security/test_scan_engine_transfer.sh [engine copy]   Exit: 0 all hold; 1 a case failed; 2 environment error.
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
. "$here/scripts/lib/safe_rm.sh" || exit 2
T="$(mktemp -d)"; trap 'safe_rm_rf "${T:?}"' EXIT
timeout -s KILL 600 python3 -I "$here/tests/security/lib/transfer_matrix.py" "$here" "$T" ${1:+"$1"}  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
