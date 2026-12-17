#!/usr/bin/env bash
# test_check_upstream_fork_register.sh -- shell entry point for the hermetic suite of
# scripts/upstream_forks/check_upstream_fork_register.py.
#
# Purpose
#   Kept as the stable entry point other tools and documents name. Since the structural replacement
#   (vehicle/third-party-register-structural) the suite itself is test_check_upstream_fork_register.py;
#   this wrapper runs it with the same arguments and returns its exit code.
# Usage
#   bash scripts/upstream_forks/tests/test_check_upstream_fork_register.sh [--keep] [-k SUBSTRING]
#   CHECKER_UNDER_TEST and SOURCE_REPO are passed through (see the Python suite).
# Outputs
#   the suite's "ok"/"FAIL" lines and its SUMMARY line.
# Exit
#   0 every case passed; 1 at least one case failed; 2 setup failed.
# Side-effects
#   those of the suite: a scratch directory under ${TMPDIR:-/tmp}, removed on exit; no network.
# Dependencies
#   bash, python3, git, sha256sum
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd) || exit 2
exec python3 -I "${HERE}/test_check_upstream_fork_register.py" "$@"
