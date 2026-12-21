#!/usr/bin/env bash
# test_scan_engine_reader.sh -- reader matrix for the safe source-file reader (design rev 3, 4.0a, 7.2.12, T5).
# Purpose: every Python read of a file of the scanned source goes through safe_open / safe_listdir, which open each
# path component relative to its parent fd with O_NOFOLLOW (directories also O_DIRECTORY, the file O_NONBLOCK),
# accept only regular files below a byte cap and map a FIFO, socket, symlink, device or oversized file to Irregular
# instead of blocking or following it. This test builds hostile files under a mktemp dir and proves each result, and
# proves the AST access check flags a plain open() on a source path. Each hang-prone case runs under a 10 s limit.
# Usage: bash tests/security/test_scan_engine_reader.sh
# Exit: 0 all hold; 1 a case failed; 2 environment error.
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
. "$here/scripts/lib/safe_rm.sh" || exit 2
T="$(mktemp -d)"; trap 'safe_rm_rf "${T:?}"' EXIT
# AST check (design 7.3): no file access on a source path outside safe_open / safe_listdir in the engine modules
python3 -I "$here/tests/security/lib/source_access_check.py" "$here/scripts/security/lib/scan_engine.py" "$here/scripts/security/lib/scan_runner.py" "$here/scripts/security/lib/safe_source_io.py" || exit 1
timeout -s KILL 120 python3 -I "$here/tests/security/lib/reader_matrix.py" "$here" "$T"  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
