#!/usr/bin/env bash
# test_real_upstream_fork_register.sh -- runs check_upstream_fork_register.py on this repository's real register
#
# Purpose
#   The hermetic test proves the checker's logic on fixtures; this test proves the real register, its
#   citation manifest, the real item database and the real TSV pass every check the checker can run
#   here. It runs offline (no network). It accepts exactly two outcomes:
#     exit 3 PASS-OFFLINE                         the anchor §11.4.305 is in Constitution.md and
#                                                 every local check passed;
#     exit 2 with "anchor unavailable" and        §11.4.305 is not in Constitution.md yet (the
#            "every other check passed"           register lands after it); every other check passed.
#   Anything else (a FAIL, a failed control, any other BLIND) fails this test.
# Usage
#   bash scripts/upstream_forks/tests/test_real_upstream_fork_register.sh
# Outputs
#   the checker's output, then one ok/FAIL line.
# Exit
#   0 accepted outcome; 1 any other outcome; 2 setup failed.
# Side-effects
#   none (the checker only reads).
# Dependencies
#   bash, git, python3
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd) || exit 2
REPO=$(cd "${HERE}/../../.." && pwd) || exit 2
CHECKER="${HERE}/../check_upstream_fork_register.py"
[ -f "${CHECKER}" ] || { echo "checker not found: ${CHECKER}" >&2; exit 2; }
out=$(python3 -I "${CHECKER}" --repo "${REPO}" --offline 2>&1); rc=$?
printf '%s\n' "${out}"
verdict=$(printf '%s\n' "${out}" | grep '^VERDICT: ' | tail -1)
fails=$(printf '%s\n' "${out}" | grep -c '^FAIL    ')
controls_ok=$(printf '%s\n' "${out}" | grep -c '^CONTROL .* ok$')
if [ "${controls_ok}" -lt 4 ]; then
  echo "FAIL    real register: fewer than 4 controls passed (${controls_ok})"; exit 1
fi
if [ "${rc}" -eq 3 ] && [ "${fails}" -eq 0 ]; then
  echo "ok      real register: PASS-OFFLINE (anchor present, ${fails} failed checks)"; exit 0
fi
if [ "${rc}" -eq 2 ] && [ "${fails}" -eq 0 ] && printf '%s' "${verdict}" | grep -q 'anchor unavailable' \
   && printf '%s' "${verdict}" | grep -q 'every other check passed'; then
  echo "ok      real register: BLIND only for the absent §11.4.305 anchor; every other check passed"; exit 0
fi
echo "FAIL    real register: exit ${rc}, ${fails} failed checks; ${verdict}"
exit 1
