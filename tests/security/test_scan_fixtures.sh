#!/usr/bin/env bash
# test_scan_fixtures.sh -- self-test of the scan fixture library (design rev 3, 7.2, T8).
# Purpose: every builder of tests/security/lib/scan_fixtures.py makes a real git repository with random planted values
# and proves its own planted state with a plain-git byte search; tampered claims are rejected.
# Usage: bash tests/security/test_scan_fixtures.sh   Exit: 0 all hold; 1 a case failed; 2 environment error.
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
. "$here/scripts/lib/safe_rm.sh" || exit 2
T="$(mktemp -d)"; trap 'safe_rm_rf "${T:?}"' EXIT
# the fixture library builds every fixture repository under the temp dir (a build failure fails the test)
timeout -s KILL 300 python3 -I "$here/tests/security/lib/scan_fixtures.py" "$T" > /dev/null || exit 1  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
timeout -s KILL 120 python3 -I "$here/tests/security/lib/fixtures_selftest.py" "$here" "$T"  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
