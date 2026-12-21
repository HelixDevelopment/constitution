#!/usr/bin/env bash
# test_scan_engine_runner.sh -- runner matrix for the scan engine process runner (design rev 3, 4.0, 7.2.11, T6).
# Purpose: every child of the engine (git on the source, gitleaks) runs through scan_runner.run, which starts it in
# its own session, tracks EVERY descendant (a setsid grandchild escapes a process-group kill), kills by pid with a
# start-time check, sums RSS over descendants, caps output size and watches free space, refuses to start a second
# child while one is live, and never signals a process group <= 1 (section 11.4.263). The fake children are sleep, sh
# and python; one case drives real git against a repository whose config includes a FIFO (a real hang source).
# Usage: bash tests/security/test_scan_engine_runner.sh [path-to-runner-copy]   (a copy is how a mutant is replayed)
# Exit: 0 all hold; 1 a case failed; 2 environment error.
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
. "$here/scripts/lib/safe_rm.sh" || exit 2
T="$(mktemp -d)"; trap 'safe_rm_rf "${T:?}"' EXIT
timeout -s KILL 300 python3 -I "$here/tests/security/lib/runner_matrix.py" "$here" "$T" ${1:+"$1"}  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
