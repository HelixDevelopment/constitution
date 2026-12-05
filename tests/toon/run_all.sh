#!/usr/bin/env bash
# run_all.sh -- run every TOON suite in tests/toon/ and print one summary line per class.
#
# Purpose
#   One entry point for the CON-645 TOON suites: unit, property/fuzz, integration, determinism,
#   performance, security and the paired §1.1 mutation driver. Used by the evaluation record
#   (docs/qa/toon_evaluation_2026-12-04/) and by anyone re-checking the claims after a change.
#
# Usage
#   tests/toon/run_all.sh [--fast]
#     --fast   skip test_property.py (the 400-case fuzz sweep) and test_mutation.py
#   Environment:
#     TOON_SKIP_MUTATION=1   skip the mutation driver (it spawns ~13 sub-suite runs)
#     TOON_PERF_BUDGET_MS    absolute encode budget for the performance class (default 5000)
#
# Inputs
#   The repository tree: scripts/toon/toon_payload.py (module under test), the findings ledger and the
#   workable-items database the integration/performance classes read, and the Python environment.
#
# Outputs
#   stdout: "<class>: PASS n FAIL m" per suite, then "run_all: PASS|FAIL <k>/<n> classes".
#   Exit 0 every suite passed | 1 at least one failed | 2 environment error (no suites at all) | 77 with
#   `SKIP reason=artifact_not_yet_built` as the last line when the official `toon_format` library is
#   absent -- a prerequisite gap, never a FAIL (§11.4.3 / §11.4.69) and never a PASS either, since a
#   run of every suite against the `toon_unavailable` degradation path only would look like a pass on a
#   weaker claim than the encoder conformance this suite exists to check (CON-668, CON-661 D15).
#
# Side-effects
#   None on the repository: the mutation driver works in a mktemp scratch directory and removes it.
#   Hermetic against the caller's git/Python environment (the caller's GIT_DIR, PYTHONPATH, ... are
#   cleared so a nested checkout or an injected path cannot change what is under test).
#
# Dependencies
#   bash, python3 (3.10+), the official `toon-format` Python library (pip install toon-format), and
#   `tiktoken` for the token-level assertion in the integration class (its absence is reported as a
#   SKIP with a reason by that test, never as a pass).
#
# Cross-references
#   §11.4.27(A) test classes, §1.1 paired mutation, §11.4.50 determinism, §11.4.3 SKIP-with-reason,
#   §11.4.18 script documentation (docs/scripts/run_all_toon_tests.md).
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic (CL_GIT_SCRUB_VARS, scripts/lib/constitution_layout.sh)
unset PYTHONPATH PYTHONHOME TOON_MODULE_DIR 2>/dev/null || true

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
fast=0
[ "${1:-}" = "--fast" ] && fast=1

suites=(
  test_unit.py
  test_security.py
  test_determinism.py
  test_integration.py
  test_perf.py
)
[ "$fast" -eq 0 ] && suites=(test_unit.py test_property.py test_security.py test_determinism.py test_integration.py test_perf.py)
if [ "$fast" -eq 0 ] && [ "${TOON_SKIP_MUTATION:-0}" != "1" ]; then
  suites+=(test_mutation.py)
fi

# Environment gate: without the official implementation every suite would exercise only the
# `toon_unavailable` degradation path, which would look like a pass on a weaker claim. This is a
# TOPOLOGY-ABSENT prerequisite, so it is reported the ONE way the full-suite runner honours a skip:
# the cause first, then `SKIP reason=<closed code>` as the LAST line, exit 77 (§11.4.3, §11.4.69).
# CON-668 changed this from `ENV-ERROR`/exit 2, which the runner reads as FAIL (CON-661 D15).
if ! python3 -B -c 'import toon_format' >/dev/null 2>&1; then
  echo "run_all: ENV-ERROR the official TOON library is not importable (pip install toon-format)" >&2
  echo "SKIP reason=artifact_not_yet_built"
  exit 77
fi

pass=0
fail=0
skip=0
failed_names=()
skip_codes=()
for suite in "${suites[@]}"; do
  if [ ! -r "$here/$suite" ]; then
    echo "run_all: ENV-ERROR missing suite $suite" >&2
    exit 2
  fi
  out="$(python3 -B "$here/$suite" 2>&1)"
  rc=$?
  printf '%s\n' "$out" | grep -E '^(FAIL|SKIP)' || true
  printf '%s\n' "$out" | tail -1
  if [ "$rc" -eq 0 ]; then
    pass=$((pass + 1))
  elif [ "$rc" -eq 77 ]; then
    # a member's prerequisite gap is OUR prerequisite gap: count it, keep its code, never a FAIL
    skip=$((skip + 1))
    code="$(printf '%s\n' "$out" | sed -n 's/^SKIP reason=//p' | tail -1)"
    skip_codes+=("${code:-unstated}")
  else
    fail=$((fail + 1))
    failed_names+=("$suite")
  fi
done

total=$((pass + fail + skip))
if [ "$total" -eq 0 ]; then
  echo "run_all: ENV-ERROR zero suites executed" >&2
  exit 2
fi
if [ "$fail" -eq 0 ] && [ "$skip" -eq 0 ]; then
  echo "run_all: PASS $pass/$total classes"
  exit 0
fi
if [ "$fail" -eq 0 ]; then
  # nothing failed but something could not be judged: a SKIP, never a PASS (§11.4.201)
  echo "run_all: SKIPPED $skip/$total classes (codes: ${skip_codes[*]})"
  echo "SKIP reason=${skip_codes[0]:-artifact_not_yet_built}"
  exit 77
fi
echo "run_all: FAIL $pass/$total classes (failed: ${failed_names[*]}; skipped=$skip)"
exit 1
