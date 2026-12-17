#!/usr/bin/env bash
# scripts/custody/guards/con104_balance_autoselect_mock_override_live.sh
#
# Purpose : LIVE regression guard for CON-104 — `test_multitrack_sessions_balance_autoselect.sh`
#           ignored the `MT_TEST_MOCK_CLAUDE` override its siblings honour and,
#           when the RB-05 mock claude was unreachable, exited `91 FATAL`. On a
#           consumer whose fixture tree is absent — every run of the suite in
#           this repository — the battery was therefore a hard FAIL instead of
#           the honest SKIP its siblings report (§11.4.3 / §11.4.69: an absent
#           test FIXTURE is absent topology, never a broken primitive).
#
#           The defect lives on the CONTRACT axis, not in the source text: the
#           same invocation must honour the override, and an unreachable mock
#           must yield `SKIP reason=topology_unsupported` with the code on the
#           LAST non-empty line (the runner's one-line SKIP contract) at exit 77.
#           This guard therefore does not grep the suite — it RUNS it through
#           its own real entry point, with its documented env seams
#           (`MT_TEST_CONST_ROOT`, `MT_TEST_PROJECT_ROOT`,
#           `MT_TEST_MOCK_CLAUDE`), and reads the exit status and the last line:
#
#             L0 negative control  the SAME artifact, driven at a station whose
#                                  `multitrack_balance.sh` is absent, must exit
#                                  91 with its own FATAL. This proves the
#                                  harness really drives the gate and can observe
#                                  a code other than 77, so L1's 77 is not a
#                                  constant of any invocation.
#             L1 load-bearing      the override names an ABSENT mock path, so the
#                                  battery must SKIP: exit 77 and the last
#                                  non-empty line `SKIP reason=topology_unsupported`.
#                                  Pre-fix the override is ignored entirely: the
#                                  suite falls back to the consumer fixture path,
#                                  finds nothing and exits 91 FATAL (measured).
#             L2 determinism       L1 observed twice must agree (§11.4.50).
#
#           Honest boundary (§11.4.6): the battery's PASS path (a reachable mock
#           claude) is NOT observable on this host — the RB-05 fixture lives in a
#           consuming project, not here — so this guard certifies the
#           override/SKIP contract it can observe and claims nothing about the
#           battery's assertions.
#
# Usage   : con104_balance_autoselect_mock_override_live.sh [--artifact <suite>]
#                                                          [--multitrack-dir <dir>]
#           --artifact       the suite under test (default: this repo's
#                            scripts/multitrack/test_multitrack_sessions_balance_autoselect.sh)
#           --multitrack-dir the tree supplying `multitrack_sessions.sh` and
#                            `multitrack_balance.sh` (default:
#                            <repo>/scripts/multitrack). Absent => exit 2.
#
# Inputs  : the artifact suite, the repository's multitrack tree, bash, mktemp.
# Outputs : one PASS/FAIL line per assertion, each carrying its own case id so
#           the harness can compare verdict signatures across iterations
#           (§11.4.50), plus a final `VERDICT:` line.
# Exit    : 0 every observation passed | 1 an observation failed | 2 the
#           environment cannot support the observation (artifact or tree absent,
#           an observation produced no exit status), in which case a PASS would
#           be a bluff.
# Side-effects: one mktemp station under $TMPDIR, removed through `safe_rm_rf`
#           (§11.4.287). Nothing outside the station is written.
# Deps    : bash, mktemp, cp, the repository's scripts/lib/safe_rm.sh.
# Cross-refs: CON-104 (the defect; review R2-4), CON-105 / CON-661 (the sibling
#           SKIP contract), the subject
#           scripts/multitrack/test_multitrack_sessions_balance_autoselect.sh,
#           scripts/multitrack/test_multitrack_sessions_argparse.sh (the sibling
#           shape it was aligned with), §11.4.3, §11.4.69, §11.4.115(F),
#           §11.4.50, §11.4.201(7)(b), §11.4.287.
# Classification: universal (§11.4.17) — no project literal beyond the artifact
#           and the multitrack tree this item names.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GUARD_PATHS_LIB="${CUSTODY_GUARD_REPO:+${CUSTODY_GUARD_REPO}/scripts/custody/guards/lib/guard_paths.sh}"
[ -n "$GUARD_PATHS_LIB" ] && [ -f "$GUARD_PATHS_LIB" ] || GUARD_PATHS_LIB="${HERE}/lib/guard_paths.sh"
# shellcheck disable=SC1090 # the resolver path is $CUSTODY_GUARD_REPO-aware at run time
. "$GUARD_PATHS_LIB" || { echo "VERDICT: FAIL cannot load the shared repository resolver (guard_paths.sh): tried ${GUARD_PATHS_LIB}"; exit 2; }
REPO="$(guard_repo_root "$HERE" "$HERE/../../..")" || { echo "VERDICT: FAIL no repository could be resolved (§11.4.6: the guard does not guess one)"; exit 2; }

ARTIFACT="${REPO}/scripts/multitrack/test_multitrack_sessions_balance_autoselect.sh"
MT_DIR=""

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)       shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*)     ARTIFACT="${1#--artifact=}" ;;
        --multitrack-dir) shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --multitrack-dir needs a value"; exit 2; }; MT_DIR="$1" ;;
        --multitrack-dir=*) MT_DIR="${1#--multitrack-dir=}" ;;
        -h|--help)        sed -n '2,56p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -n "$MT_DIR" ] || MT_DIR="${REPO}/scripts/multitrack"
[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact suite is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact suite is unreadable: $ARTIFACT"; exit 2; }
[ -f "${MT_DIR}/multitrack_sessions.sh" ] || { echo "VERDICT: FAIL the primitive under test is absent: ${MT_DIR}/multitrack_sessions.sh"; exit 2; }
[ -f "${MT_DIR}/multitrack_balance.sh" ] || { echo "VERDICT: FAIL the balance library is absent: ${MT_DIR}/multitrack_balance.sh"; exit 2; }

SAFE_RM="${REPO}/scripts/lib/safe_rm.sh"
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con104-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

ARTIFACT_SHA256="$(sha256sum "$ARTIFACT" | awk '{print $1}')"
printf 'ARTIFACT_SHA256: %s\n' "$ARTIFACT_SHA256"

# ── the station: the deployed multitrack tree with the ARTIFACT installed ───
# Only the suite moves between RED and GREEN; the primitives it drives are the
# deployed bytes, so a difference in verdict can only come from the artifact.
build_station() { # $1 station root, $2 1=with balance lib, 0=without
    local root="$1" with_balance="$2"
    mkdir -p "${root}/scripts/multitrack" "${root}/proj" || return 1
    cp "${MT_DIR}/multitrack_sessions.sh" "${root}/scripts/multitrack/" || return 1
    if [ "$with_balance" = 1 ]; then
        cp "${MT_DIR}/multitrack_balance.sh" "${root}/scripts/multitrack/" || return 1
    fi
    cp "$ARTIFACT" "${root}/scripts/multitrack/test_multitrack_sessions_balance_autoselect.sh" || return 1
}

# run_suite <station root> <mock path> -> prints "<exit-status>"
run_suite() { # $1 station root, $2 value for MT_TEST_MOCK_CLAUDE
    local root="$1" mock="$2" out="${STATION}/last.out"
    MT_TEST_CONST_ROOT="$root" MT_TEST_PROJECT_ROOT="${root}/proj" \
        MT_TEST_MOCK_CLAUDE="$mock" timeout 900 bash \
        "${root}/scripts/multitrack/test_multitrack_sessions_balance_autoselect.sh" >"$out" 2>&1
    printf '%s\n' "$?"
    cp "$out" "${STATION}/last.out"
}
last_nonempty() { grep -v '^[[:space:]]*$' "${STATION}/last.out" 2>/dev/null | tail -n 1; }

# ── L0 negative control: a DIFFERENT absent dependency must still FATAL ─────
CTL_ROOT="${STATION}/ctl"
build_station "$CTL_ROOT" 0 || { echo "VERDICT: FAIL could not build the control station"; exit 2; }
rc_ctl="$(run_suite "$CTL_ROOT" "${STATION}/absent-mock")"
if [ "$rc_ctl" -eq 91 ] && grep -q 'FATAL: balance lib not found' "${STATION}/last.out"; then
    ok "L0 negative-control-absent-balance-lib-fatal-91 (rc=${rc_ctl})"
else
    bad "L0 negative-control-absent-balance-lib-fatal-91" "rc=${rc_ctl}; the harness does not drive the suite's own gate, so its 77 could not be trusted"$'\n'"$(tail -n 20 "${STATION}/last.out" 2>/dev/null)"
fi

# ── L1 load-bearing: the override is honoured and an absent mock is a SKIP ──
MAIN_ROOT="${STATION}/main"
build_station "$MAIN_ROOT" 1 || { echo "VERDICT: FAIL could not build the station"; exit 2; }
ABSENT_MOCK="${STATION}/no-such-mock-dir/mock_claude.sh"
rc1="$(run_suite "$MAIN_ROOT" "$ABSENT_MOCK")"
line1="$(last_nonempty)"
# L2 determinism (§11.4.50): the same pair observed again must agree
rc2="$(run_suite "$MAIN_ROOT" "$ABSENT_MOCK")"
line2="$(last_nonempty)"
if [ "$rc1" -ne "$rc2" ] || [ "$line1" != "$line2" ]; then
    bad "L1 override-honoured-absent-mock-skips-77" "non-deterministic: rc ${rc1}/'${line1}' then ${rc2}/'${line2}'"
elif [ "$rc1" -eq 77 ] && [ "$line1" = "SKIP reason=topology_unsupported" ]; then
    ok "L1 override-honoured-absent-mock-skips-77 (rc=${rc1}x2, last line '${line1}')"
elif [ "$rc1" -eq 91 ]; then
    bad "L1 override-honoured-absent-mock-skips-77" "FATAL 91: MT_TEST_MOCK_CLAUDE is ignored, so an absent fixture is reported as a broken primitive instead of absent topology"$'\n'"$(tail -n 20 "${STATION}/last.out" 2>/dev/null)"
else
    bad "L1 override-honoured-absent-mock-skips-77" "rc=${rc1}, last line '${line1}' (want 77 + 'SKIP reason=topology_unsupported')"$'\n'"$(tail -n 20 "${STATION}/last.out" 2>/dev/null)"
fi

printf 'CASES: pass=%d fail=%d\n' "$pass" "$fail"
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS"
    exit 0
fi
echo "VERDICT: FAIL"
exit 1
