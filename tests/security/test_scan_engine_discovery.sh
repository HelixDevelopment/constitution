#!/usr/bin/env bash
# test_scan_engine_discovery.sh -- source discovery tests for the scan engine (design rev 3, 4.1, 4.3, T9).
# Purpose: the closed list C1-C4 of source-side calls (trusted git + OV, one child at a time) and the safe-reader
# file reads: discovery, refs, objects, stores, stored ids, reflogs, FETCH_HEAD; hang rows (FIFO include, logs/HEAD,
# alternates, .idx); the stderr policy; budgets. Fixtures are real git repositories under a mktemp dir.
# Usage: bash tests/security/test_scan_engine_discovery.sh [path-to-engine-copy]
# Exit: 0 all hold; 1 a case failed; 2 environment error.
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
. "$here/scripts/lib/safe_rm.sh" || exit 2
T="$(mktemp -d)"; trap 'safe_rm_rf "${T:?}"' EXIT
timeout -s KILL 300 python3 -I "$here/tests/security/lib/discovery_matrix.py" "$here" "$T" ${1:+"$1"}  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
