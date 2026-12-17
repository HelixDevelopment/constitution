#!/usr/bin/env bash
# test_real_upstream_fork_register.sh -- runs check_upstream_fork_register.py on this repository's real register
#
# Purpose
#   The hermetic test proves the checker's logic on fixtures; this full-suite row proves the real
#   register, its citation manifest, the real item database and the real TSV pass every check the
#   checker can run here. It runs offline (no network). The state is read from Constitution.md
#   itself (does it hold the heading "### §11.4.305 —"?), never inferred from the checker's output:
#     heading present  the checker must exit 3 PASS-OFFLINE with 0 FAIL lines and >= 4 controls ok;
#                      then the row prints "SUMMARY: 1 passed, 0 failed" and exits 0.
#     heading absent   the register lands after that anchor. The checker must exit 2 with 0 FAIL
#                      lines, >= 4 controls ok and the verdict "anchor unavailable: section 11.4.305
#                      is not in ... every other check passed"; then the row SKIPs with the closed
#                      section 11.4.69 code artifact_not_yet_built (prints "SKIP reason=<code>" as its
#                      last line, exits 77). The code is checked against the closed set first.
#   Anything else is a FAIL ("SUMMARY: 0 passed, 1 failed", exit 1): a FAIL line, a failed control,
#   any other BLIND, a PASS-OFFLINE while the heading is absent, or a missing Constitution.md.
#   The checker's own lines are printed with the prefix "checker| " so the full-suite runner judges
#   only the row's last lines, never a checker word.
# Usage
#   bash scripts/upstream_forks/tests/test_real_upstream_fork_register.sh
# Outputs
#   the checker's output (prefixed), one ok/FAIL line, then SUMMARY or SKIP as the last line.
# Exit
#   0 accepted (heading present); 77 SKIP artifact_not_yet_built (heading absent, all else passed);
#   1 any other outcome; 2 setup failed.
# Side-effects
#   none (the checker only reads).
# Dependencies
#   bash, git, grep, sed, python3
# Cross-references
#   scripts/run_full_suite.sh (VERDICTS: the closed SKIP code set), scripts/full_suite/run_full_suite.py
#   (judge()), scripts/upstream_forks/tests/test_real_row_judged.sh (this row judged by judge()).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd) || exit 2
REPO=$(cd "${HERE}/../../.." && pwd) || exit 2
CHECKER="${HERE}/../check_upstream_fork_register.py"
[ -f "${CHECKER}" ] || { echo "checker not found: ${CHECKER}" >&2; exit 2; }
# the closed section 11.4.69 set, as scripts/run_full_suite.sh lists it (test_real_row_judged.sh compares them)
SKIP_CODES="geo_restricted operator_attended hardware_not_present topology_unsupported network_unreachable_external feature_disabled_by_config artifact_not_yet_built"
SKIP_CODE="artifact_not_yet_built"

fail_row() { echo "FAIL    real register: $1"; echo "SUMMARY: 0 passed, 1 failed"; exit 1; }

ANCHOR_FILE="${REPO}/Constitution.md"
[ -f "${ANCHOR_FILE}" ] || fail_row "Constitution.md not found, so the anchor state cannot be read"
if grep -q '^### §11\.4\.305 —' "${ANCHOR_FILE}"; then heading=present; else heading=absent; fi

out=$(python3 -I "${CHECKER}" --repo "${REPO}" --offline 2>&1); rc=$?
printf '%s\n' "${out}" | sed 's/^/checker| /'
verdict=$(printf '%s\n' "${out}" | grep '^VERDICT: ' | tail -1)
fails=$(printf '%s\n' "${out}" | grep -c '^FAIL    ')
controls_ok=$(printf '%s\n' "${out}" | grep -c '^CONTROL .* ok$')
[ "${controls_ok}" -ge 4 ] || fail_row "fewer than 4 controls passed (${controls_ok})"
[ "${fails}" -eq 0 ] || fail_row "exit ${rc}, ${fails} failed checks"

if [ "${heading}" = present ]; then
  if [ "${rc}" -eq 3 ] && printf '%s' "${verdict}" | grep -q '^VERDICT: PASS-OFFLINE '; then
    echo "ok      real register: PASS-OFFLINE with the section 11.4.305 anchor present (upstream reachability not checked)"
    echo "SUMMARY: 1 passed, 0 failed"
    exit 0
  fi
  fail_row "anchor heading present but the checker gave exit ${rc} (needs 3 PASS-OFFLINE)"
fi
if [ "${rc}" -eq 2 ] && printf '%s' "${verdict}" | grep -q 'anchor unavailable: section 11.4.305 is not in' \
   && printf '%s' "${verdict}" | grep -q 'every other check passed'; then
  case " ${SKIP_CODES} " in
    *" ${SKIP_CODE} "*) ;;
    *) fail_row "skip code ${SKIP_CODE} is not in the closed section 11.4.69 set" ;;
  esac
  echo "ok      real register: every offline check passed except the absent section 11.4.305 anchor (upstream reachability not checked)"
  echo "SKIP reason=${SKIP_CODE}"
  exit 77
fi
fail_row "anchor heading absent but the checker gave exit ${rc} (needs 2 with 'anchor unavailable')"
