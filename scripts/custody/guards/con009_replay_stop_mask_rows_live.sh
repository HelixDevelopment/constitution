#!/usr/bin/env bash
# scripts/custody/guards/con009_replay_stop_mask_rows_live.sh
#
# Purpose : LIVE regression guard for CON-009 -- the ATM-1220 r4 review of
#           `scripts/fastcycle/cycle/baseline_replay.sh` left five reviewer mutants alive (A, C,
#           G, H, I); the fix added suite rows that kill them (d717fc6c5). The mutants attack
#           the stop-signal protection in front of the re-exec into the supervisor:
#             A  a caller that blocks every stop signal but one is treated as "already blocked"
#                (the test mask dropped QUIT: 0x4007 -> 0x4003)   rows R7N6MASK, R7N6MASKQUIT
#             C  the capability probe's status must be exactly 0                R7N6PROBEST
#             G  a malformed / missing SigBlk read falls back to "nothing blocked"   R7N6MALF
#             H  a stop in the probe window ends with its own code              R7N6PSIG
#             I  the re-exec runs "$BASH", never a PATH lookup of `bash`       R7N6BASH, R7N6BASHENV
#
#           The guard runs exactly those suite rows (`V5_ONLY`) of the real
#           `test_fc_supervisor_v4r5_findings.sh` against the artifact under test, which it
#           deploys into a private copy of the repository's `scripts/fastcycle/` tree. The rows
#           spawn real bash processes, deliver real signals and read real /proc state; the
#           suite never imports the artifact's source. The RED artifact is the catalogued
#           mutant A (the recorder applies it verbatim).
#
#           Controls (§11.4.273 / §11.4.201(7)(b)):
#             N0  positive needle: the row count. Every one of the 17 expected rows must have
#                 printed `ok [<tag>...]`; a renamed tag or a filter matching nothing prints no
#                 row and is reported as BLIND, never as a pass.
#             N1  the suite's own SUMMARY line agrees with the rows counted (fail=0).
#
# Usage   : con009_replay_stop_mask_rows_live.sh [--artifact <baseline_replay.sh>]
# Inputs  : the artifact; the repository's `scripts/fastcycle/` tree and its suite; python3, git.
# Outputs : PASS/FAIL line per assertion, ARTIFACT_SHA256 line, final VERDICT: line.
# Exit    : 0 every observation passed | 1 an observation failed | 2 the artifact or a
#           prerequisite is unusable.
# Side-effects: one mktemp station (a copy of scripts/fastcycle), removed on exit through
#           `safe_rm_rf` (§11.4.287). The suite signals only processes it started (§11.4.263).
# Deps    : bash, python3, git, mktemp, sha256sum, coreutils env with --block-signal.
# Cross-refs: CON-009 (the item), `scripts/fastcycle/tests/test_fc_supervisor_v4r5_findings.sh`,
#           `docs/scripts/con009_replay_stop_mask_rows_live.md`; §11.4.115(F), §11.4.50,
#           §11.4.226(1), §11.4.263, §11.4.273, §11.4.287.
# Classification: universal (§11.4.17).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GUARD_PATHS_LIB="${CUSTODY_GUARD_REPO:+${CUSTODY_GUARD_REPO}/scripts/custody/guards/lib/guard_paths.sh}"
[ -n "$GUARD_PATHS_LIB" ] && [ -f "$GUARD_PATHS_LIB" ] || GUARD_PATHS_LIB="${HERE}/lib/guard_paths.sh"
# shellcheck disable=SC1090 # the resolver path is $CUSTODY_GUARD_REPO-aware at run time
. "$GUARD_PATHS_LIB" || { echo "VERDICT: FAIL cannot load the shared repository resolver (guard_paths.sh): tried ${GUARD_PATHS_LIB}"; exit 2; }
REPO="$(guard_repo_root "$HERE" "$HERE/../../..")" || { echo "VERDICT: FAIL no repository could be resolved (§11.4.6: the guard does not guess one)"; exit 2; }
ARTIFACT="${REPO}/scripts/fastcycle/cycle/baseline_replay.sh"
ROWS="R7N6MASK R7N6MASKQUIT R7N6PROBEST R7N6PSIG R7N6MALF R7N6BASH R7N6BASHENV"
EXPECT_ROWS=17

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,38p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] && [ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent or unreadable: $ARTIFACT"; exit 2; }
SUITE="${REPO}/scripts/fastcycle/tests/test_fc_supervisor_v4r5_findings.sh"
[ -f "$SUITE" ] || { echo "VERDICT: FAIL the suite is absent: $SUITE"; exit 2; }
for c in python3 sha256sum git; do command -v "$c" >/dev/null 2>&1 || { echo "VERDICT: FAIL $c is missing"; exit 2; }; done
# shellcheck source=/dev/null
. "${REPO}/scripts/lib/safe_rm.sh" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper"; exit 2; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con009-live.XXXXXX")" || { echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

cp -R "${REPO}/scripts/fastcycle" "${STATION}/fastcycle" || { echo "VERDICT: FAIL could not copy the fastcycle tree"; exit 2; }
cp -f "$ARTIFACT" "${STATION}/fastcycle/cycle/baseline_replay.sh" || { echo "VERDICT: FAIL could not install the artifact"; exit 2; }
printf 'ARTIFACT_SHA256: %s\n' "$(sha256sum "$ARTIFACT" 2>/dev/null | cut -d' ' -f1)"

OUT="${STATION}/suite.out"
V5_ONLY="$ROWS" FC_BR_UNDER_TEST="${STATION}/fastcycle/cycle/baseline_replay.sh" \
    timeout 600 bash "$SUITE" >"$OUT" 2>&1
suite_rc=$?

ok_rows="$(grep -c '^ok \[R7N6' "$OUT")"
bad_rows="$(grep -c '^NOT ok' "$OUT")"
summary="$(grep '^SUMMARY' "$OUT" | tail -1)"
grep '^NOT ok' "$OUT" | head -20 | sed 's/^/    /'

passed=0; failed=0
check() { if [ "$2" -eq 0 ]; then echo "PASS $1: $3"; passed=$((passed + 1)); else echo "FAIL $1: $3"; failed=$((failed + 1)); fi; }
check A0 "$([ "$bad_rows" -eq 0 ] && echo 0 || echo 1)" "no suite row failed (NOT ok rows: ${bad_rows}; suite exit ${suite_rc})"
check N0 "$([ "$ok_rows" -eq "$EXPECT_ROWS" ] && echo 0 || echo 1)" "positive needle -- all ${EXPECT_ROWS} rows that kill reviewer mutants A, C, G, H, I ran and held (ok rows: ${ok_rows}); fewer means BLIND or failing, never a pass"
check N1 "$([ "$suite_rc" -eq 0 ] && printf '%s' "$summary" | grep -q 'fail=0' && echo 0 || echo 1)" "the suite's own summary agrees (${summary:-no SUMMARY line})"

echo
if [ "$failed" -eq 0 ]; then
    echo "VERDICT: PASS (${passed} assertions; ${ok_rows} real-process signal rows held against the deployed baseline_replay.sh)"
    exit 0
fi
echo "VERDICT: FAIL (${failed} of $((passed + failed)) assertions failed)"
exit 1
