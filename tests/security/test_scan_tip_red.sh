#!/usr/bin/env bash
# test_scan_tip_red.sh -- records the design 7.5 RED baseline of the TIP scanners S and H over the fixture library, with the
# real gitleaks binary (T8). Exit 77 (SKIP, scanner-binary-absent) without the binary. Not a PASS/FAIL gate by itself: it
# writes the table; RED_OUT=<path> names the TSV.   Usage: SCAN_ENGINE_GITLEAKS=<bin> bash tests/security/test_scan_tip_red.sh [scripts root]
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
. "$here/scripts/lib/safe_rm.sh" || exit 2
. "$here/tests/security/lib/real_gitleaks.sh" || exit 2
bin="$(real_gitleaks_path)" || { echo "SKIP scanner-binary-absent"; exit 77; }
T="$(mktemp -d)"; trap 'safe_rm_rf "${T:?}"' EXIT
SCAN_ENGINE_GITLEAKS="$bin" timeout -s KILL 3000 python3 -I "$here/tests/security/lib/tip_red.py" "$here" "$T" "${RED_OUT:-$T/red.tsv}" ${1:+"$1"}  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
rc=$?; [ -n "${RED_OUT:-}" ] || true; exit $rc
