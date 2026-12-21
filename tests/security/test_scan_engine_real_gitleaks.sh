#!/usr/bin/env bash
# test_scan_engine_real_gitleaks.sh -- self-test of tests/security/lib/real_gitleaks.sh (design rev 3, T3).
# Purpose: the real-binary harness must (a) refuse a gitleaks binary whose sha256 differs from
# config/security/gitleaks_release.sha256, (b) generate random needle values of each kind, (c) calibrate a
# value with the REAL binary and require the kind's target RuleID: a constant 36-letter value is rejected,
# random values are accepted. Needs the real gitleaks (SCAN_ENGINE_GITLEAKS=<path>); without it the real legs
# are SKIP lines and the run exits 77 (never GREEN, section 11.4.289). Values are random per run, never printed.
# Usage: SCAN_ENGINE_GITLEAKS=/path/to/gitleaks bash tests/security/test_scan_engine_real_gitleaks.sh
# Exit: 0 all hold; 1 a case failed; 2 environment error; 77 real binary absent.
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/../.." && pwd)"
. "$here/tests/security/lib/real_gitleaks.sh" || { echo "env: lib missing" >&2; exit 2; }
pass=0; fail=0
ok() { pass=$((pass+1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail+1)); printf 'FAIL %s\n' "$1"; }
. "$here/scripts/lib/safe_rm.sh" || { echo "env: safe_rm.sh missing" >&2; exit 2; }
T="$(mktemp -d)"; trap 'safe_rm_rf "${T:?}"' EXIT
# --- no real binary: SKIP, never GREEN
if [ -z "${SCAN_ENGINE_GITLEAKS:-}" ] || [ ! -x "${SCAN_ENGINE_GITLEAKS}" ]; then echo "SKIP scanner-binary-absent"; exit 77; fi
# R1 sha check passes for the pinned binary
if real_gitleaks_path >"$T/p" 2>"$T/e"; then ok "R1 sha256 of the real binary matches the pin"; else bad "R1 pin check failed: $(cat "$T/e")"; fi
# R2 a wrong pin is refused
printf '%064d  gitleaks\n' 0 >"$T/badpin"
if GITLEAKS_PIN_FILE="$T/badpin" real_gitleaks_path >/dev/null 2>&1; then bad "R2 wrong pin accepted"; else ok "R2 wrong pin refused"; fi
# R3 value shapes
g="$(rand_ghp)"; u="$(rand_ghu)"; x="$(rand_generic)"
case "$g" in ghp_*) [ "${#g}" -eq 40 ] && ok "R3a ghp shape" || bad "R3a ghp length";; *) bad "R3a ghp prefix";; esac
case "$u" in ghu_*) [ "${#u}" -eq 40 ] && ok "R3b ghu shape" || bad "R3b ghu length";; *) bad "R3b ghu prefix";; esac
[ "${#x}" -eq 32 ] && ok "R3c generic length 32" || bad "R3c generic length"
[ "$(rand_ghp)" != "$g" ] && ok "R3d values are random per call" || bad "R3d constant value"
# R4 calibration rejects 36 identical letters, accepts random values with the right RuleID
if calibrate ghp "ghp_$(printf 'a%.0s' $(seq 1 36))" >/dev/null 2>&1; then bad "R4a constant ghp value accepted"; else ok "R4a constant ghp value rejected"; fi
calibrate ghp "$g" >/dev/null 2>"$T/e" && ok "R4b random ghp calibrates to github-pat" || bad "R4b ghp: $(cat "$T/e")"
calibrate ghu "$u" >/dev/null 2>"$T/e" && ok "R4c random ghu calibrates to github-app-token" || bad "R4c ghu: $(cat "$T/e")"
calibrate generic "$x" >/dev/null 2>"$T/e" && ok "R4d random generic calibrates to generic-api-key" || bad "R4d generic: $(cat "$T/e")"
# R5 a value of one kind does not calibrate as another kind (RuleID is asserted, not mere presence)
if calibrate generic "$g" >/dev/null 2>&1; then bad "R5 ghp value accepted as generic (RuleID not asserted)"; else ok "R5 RuleID asserted"; fi
printf 'pass=%s fail=%s\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
