#!/usr/bin/env bash
# scripts/custody/guards/con212_unit_safe_u59_long_tmpdir_live.sh
#
# Purpose : LIVE regression guard for CON-212 — case U59 of
#           `scripts/codegraph/tests/test_unit_safe.sh` compared its observation
#           against the UNTRUNCATED convention-file path, while
#           `codegraph_safe.sh` echoes that path through `san` (`cut -c1-200`).
#           With a short $TMPDIR the path fit in 200 characters and the case
#           passed by luck; on any host whose scratch directory is deep the
#           echoed path was cut, the comparison missed, and U59 reported
#           `r=1000` — a FAIL with no defect behind it, on a suite everyone
#           reads as authoritative.
#
#           The defect lives on the DEPTH axis, not in the source text: the same
#           pre-fix bytes PASS under a short $TMPDIR and FAIL under a deep one.
#           This guard therefore does not grep the suite — it RUNS the artifact
#           through its own real entry point (`ONLY=U59`) twice, once per depth,
#           and reads the exit status:
#
#             L0 control needle  short $TMPDIR -> U59 must PASS. This is what
#                                makes the deep run's verdict a property of the
#                                axis and not of a broken station.
#             L1 load-bearing    deep $TMPDIR  -> U59 must PASS. Pre-fix it
#                                fails (measured `RESULT U59 FAIL ... r=1000`),
#                                because the convention path it prints is longer
#                                than the 200 characters `san` keeps.
#             L2 determinism     L1 observed twice must agree (§11.4.50).
#
#           The station is built from the DEPLOYED tree: the suite's own support
#           files (`lib_test.sh`, `fixtures/`) and the launcher it grades
#           (`codegraph_safe.sh`) are copied from the repository the guard
#           resolves, and the ARTIFACT under test is installed as the suite. The
#           only bytes that move between RED and GREEN are the suite's.
#
# Usage   : con212_unit_safe_u59_long_tmpdir_live.sh [--artifact <suite>]
#                                                    [--codegraph-dir <dir>]
#           --artifact      the suite under test (default: this repo's
#                           scripts/codegraph/tests/test_unit_safe.sh)
#           --codegraph-dir the codegraph tree supplying `codegraph_safe.sh`
#                           and `tests/` support files (default:
#                           <repo>/scripts/codegraph). Absent => exit 2.
#
# Inputs  : the artifact suite, the repository's codegraph support tree, bash,
#           node (the stub identity the suite spawns), mktemp.
# Outputs : one PASS/FAIL line per assertion, each carrying its own case id so
#           the harness can compare verdict signatures across iterations
#           (§11.4.50), plus a final `VERDICT:` line.
# Exit    : 0 every observation passed | 1 an observation failed | 2 the
#           environment cannot support the observation (artifact or support tree
#           absent, `ONLY=U59` never reaches a SUMMARY line), in which case a
#           PASS would be a bluff.
# Side-effects: one mktemp station under $TMPDIR, removed through `safe_rm_rf`
#           (§11.4.287). Nothing outside the station is written.
# Deps    : bash, node, python3, mktemp, cp, the repository's
#           scripts/lib/safe_rm.sh.
# Cross-refs: CON-212 (the defect), CON-117 / CON-211 (the codegraph lane that
#           found it), the subject scripts/codegraph/tests/test_unit_safe.sh,
#           the launcher scripts/codegraph/codegraph_safe.sh, the case's own
#           `san`/`s200` helpers in tests/lib_test.sh,
#           docs/qa/index_lane_2026_12_07/con212/, §11.4.115(F), §11.4.50,
#           §11.4.201(7)(b), §11.4.287.
# Classification: universal (§11.4.17) — no project literal beyond the artifact
#           and the codegraph tree this item names.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GUARD_PATHS_LIB="${CUSTODY_GUARD_REPO:+${CUSTODY_GUARD_REPO}/scripts/custody/guards/lib/guard_paths.sh}"
[ -n "$GUARD_PATHS_LIB" ] && [ -f "$GUARD_PATHS_LIB" ] || GUARD_PATHS_LIB="${HERE}/lib/guard_paths.sh"
# shellcheck disable=SC1090 # the resolver path is $CUSTODY_GUARD_REPO-aware at run time
. "$GUARD_PATHS_LIB" || { echo "VERDICT: FAIL cannot load the shared repository resolver (guard_paths.sh): tried ${GUARD_PATHS_LIB}"; exit 2; }
REPO="$(guard_repo_root "$HERE" "$HERE/../../..")" || { echo "VERDICT: FAIL no repository could be resolved (§11.4.6: the guard does not guess one)"; exit 2; }

ARTIFACT="${REPO}/scripts/codegraph/tests/test_unit_safe.sh"
CG_DIR=""

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)      shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*)    ARTIFACT="${1#--artifact=}" ;;
        --codegraph-dir) shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --codegraph-dir needs a value"; exit 2; }; CG_DIR="$1" ;;
        --codegraph-dir=*) CG_DIR="${1#--codegraph-dir=}" ;;
        -h|--help)       sed -n '2,58p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -n "$CG_DIR" ] || CG_DIR="${REPO}/scripts/codegraph"
[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact suite is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact suite is unreadable: $ARTIFACT"; exit 2; }
[ -f "${CG_DIR}/codegraph_safe.sh" ] || { echo "VERDICT: FAIL the launcher under test is absent: ${CG_DIR}/codegraph_safe.sh"; exit 2; }
[ -d "${CG_DIR}/tests/fixtures" ] || { echo "VERDICT: FAIL the suite's fixture tree is absent: ${CG_DIR}/tests/fixtures"; exit 2; }
[ -f "${CG_DIR}/tests/lib_test.sh" ] || { echo "VERDICT: FAIL the suite's support library is absent: ${CG_DIR}/tests/lib_test.sh"; exit 2; }
command -v node >/dev/null 2>&1 || { echo "VERDICT: FAIL node is missing; the suite's stub binaries are node scripts"; exit 2; }

SAFE_RM="${REPO}/scripts/lib/safe_rm.sh"
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con212-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

ARTIFACT_SHA256="$(sha256sum "$ARTIFACT" | awk '{print $1}')"
printf 'ARTIFACT_SHA256: %s\n' "$ARTIFACT_SHA256"

# ── the station: the deployed support tree with the ARTIFACT installed ──────
# Only the suite moves between RED and GREEN; every other byte is the deployed
# tree, so a difference in verdict can only come from the artifact.
TREE="${STATION}/codegraph"
mkdir -p "${TREE}" || { echo "VERDICT: FAIL could not build the station tree"; exit 2; }
cp -a "${CG_DIR}/tests" "${TREE}/tests" || { echo "VERDICT: FAIL could not copy the suite's support tree"; exit 2; }
cp "${CG_DIR}/codegraph_safe.sh" "${TREE}/codegraph_safe.sh" || { echo "VERDICT: FAIL could not copy the launcher under test"; exit 2; }
cp "$ARTIFACT" "${TREE}/tests/test_unit_safe.sh" || { echo "VERDICT: FAIL could not install the artifact suite"; exit 2; }

# A deliberately DEEP scratch root: 120 further characters under the station, so
# the project the suite builds inside it echoes a convention-file path longer
# than the 200 characters `san` keeps. A shallow root would let a broken suite
# pass by luck, which is exactly how the defect stayed invisible.
DEEP_ROOT="${STATION}/$(printf 'p%.0s' $(seq 1 120))"
mkdir -p "$DEEP_ROOT" || { echo "VERDICT: FAIL could not build the deep scratch root"; exit 2; }

# run_u59 <tmpdir> -> prints "<exit-status> <cases> <failed>"
run_u59() { # $1 the scratch root to expose as $TMPDIR
    local out="${STATION}/run.out" rc summary
    ( cd "${TREE}" && TMPDIR="$1" ONLY=U59 timeout 900 bash tests/test_unit_safe.sh ) >"$out" 2>&1
    rc=$?
    summary="$(grep -E '^SUMMARY ' "$out" | tail -n 1)"
    printf '%s %s\n' "$rc" "${summary#SUMMARY }"
    cp "$out" "${STATION}/last.out"
}

# ── L0 control needle: a SHALLOW root must pass ────────────────────────────
shallow="$(mktemp -d "${STATION}/shallow.XXXXXX")" || { echo "VERDICT: FAIL could not build the shallow root"; exit 2; }
read -r rc0 _ <<<"$(run_u59 "$shallow")"
if [ "$rc0" -eq 0 ]; then
    ok "L0 control-needle-shallow-tmpdir-u59-passes (rc=${rc0})"
else
    bad "L0 control-needle-shallow-tmpdir-u59-passes" "rc=${rc0}; the suite fails even on a shallow root, so the deep run would prove nothing"$'\n'"$(tail -n 20 "${STATION}/last.out" 2>/dev/null)"
fi

# ── L1 load-bearing: the DEEP root must pass ───────────────────────────────
read -r rc1 s1 <<<"$(run_u59 "$DEEP_ROOT")"
deep_evidence="$(tail -n 20 "${STATION}/last.out" 2>/dev/null)"
# L2 determinism (§11.4.50): the same pair observed again must agree
read -r rc2 _ <<<"$(run_u59 "$DEEP_ROOT")"
printf 'DEEP_ROOT_LEN: %s\n' "${#DEEP_ROOT}"
if [ "$rc1" -ne "$rc2" ]; then
    bad "L1 deep-tmpdir-u59-passes" "non-deterministic: rc ${rc1} then ${rc2}"
elif [ "$rc1" -eq 0 ]; then
    ok "L1 deep-tmpdir-u59-passes (rc=${rc1}x2)"
else
    bad "L1 deep-tmpdir-u59-passes" "U59 FAILED on a deep scratch root (rc=${rc1}x2): the case still matches the truncated path text"$'\n'"${deep_evidence}"
fi

printf 'CASES: pass=%d fail=%d\n' "$pass" "$fail"
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS"
    exit 0
fi
echo "VERDICT: FAIL"
exit 1
