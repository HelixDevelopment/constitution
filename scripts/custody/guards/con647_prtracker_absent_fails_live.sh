#!/usr/bin/env bash
# scripts/custody/guards/con647_prtracker_absent_fails_live.sh
#
# Purpose : LIVE regression guard for CON-647 -- `docs/PRODUCTION_READINESS.md` (the
#           §11.4.260 tracker the §11.4.259 badge reads from) had no machine gate. The fix
#           (c635501b4) added `scripts/gates/cm_production_readiness_tracker_present.sh`. Its
#           first check C1 must FAIL (exit 1) on a project root with no tracker; the
#           catalogued §1.1 mutant GM3 ("an absent tracker is reported as a pass") returns
#           exit 0 there, which is the natural RED of this item.
#
#           The guard deploys the gate under test into a private station and runs it as a
#           real process against two real fixture roots (real `git init` work trees). It
#           never greps the gate's source.
#
#           Controls (§11.4.273 / §11.4.201(7)(b)):
#             N0  positive needle: a root whose tracker is present, tracked, header-ed and
#                 declares all ten invariants with a matrix makes the SAME gate exit 0, so an
#                 exit-1 on the absent root is a measurement, not a gate that always refuses.
#             N1  determinism: the absent-tracker observation is repeated and must agree
#                 (§11.4.50).
#
# Usage   : con647_prtracker_absent_fails_live.sh [--artifact <cm_production_readiness_tracker_present.sh>]
# Inputs  : the artifact; scripts/lib/safe_rm.sh; git, mktemp, sha256sum.
# Outputs : PASS/FAIL line per assertion, ARTIFACT_SHA256 line, final VERDICT: line.
# Exit    : 0 every observation passed | 1 an observation failed | 2 the artifact or a
#           prerequisite is unusable.
# Side-effects: one mktemp station, removed on exit through `safe_rm_rf` (§11.4.287).
# Deps    : bash, git, mktemp, sha256sum.
# Cross-refs: CON-647 (the item), `scripts/gates/cm_production_readiness_tracker_present_mutation_test.sh`
#           (mutant GM3, case G2), `docs/scripts/con647_prtracker_absent_fails_live.md`;
#           §11.4.260, §11.4.115(F), §11.4.50, §11.4.226(1), §11.4.273, §11.4.287.
# Classification: universal (§11.4.17).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GUARD_PATHS_LIB="${CUSTODY_GUARD_REPO:+${CUSTODY_GUARD_REPO}/scripts/custody/guards/lib/guard_paths.sh}"
[ -n "$GUARD_PATHS_LIB" ] && [ -f "$GUARD_PATHS_LIB" ] || GUARD_PATHS_LIB="${HERE}/lib/guard_paths.sh"
# shellcheck disable=SC1090 # the resolver path is $CUSTODY_GUARD_REPO-aware at run time
. "$GUARD_PATHS_LIB" || { echo "VERDICT: FAIL cannot load the shared repository resolver (guard_paths.sh): tried ${GUARD_PATHS_LIB}"; exit 2; }
REPO="$(guard_repo_root "$HERE" "$HERE/../../..")" || { echo "VERDICT: FAIL no repository could be resolved (§11.4.6: the guard does not guess one)"; exit 2; }
ARTIFACT="${REPO}/scripts/gates/cm_production_readiness_tracker_present.sh"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,32p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] && [ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent or unreadable: $ARTIFACT"; exit 2; }
command -v git >/dev/null 2>&1 || { echo "VERDICT: FAIL git is missing"; exit 2; }
command -v sha256sum >/dev/null 2>&1 || { echo "VERDICT: FAIL sha256sum is missing"; exit 2; }
# shellcheck source=/dev/null
. "${REPO}/scripts/lib/safe_rm.sh" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper"; exit 2; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con647-live.XXXXXX")" || { echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

mkdir -p "${STATION}/tool" || exit 2
cp -f "$ARTIFACT" "${STATION}/tool/gate.sh" || { echo "VERDICT: FAIL could not install the artifact"; exit 2; }
printf 'ARTIFACT_SHA256: %s\n' "$(sha256sum "$ARTIFACT" 2>/dev/null | cut -d' ' -f1)"

passed=0; failed=0
check() { # $1 id, $2 ok(0/1 shell status), $3 message
    if [ "$2" -eq 0 ]; then echo "PASS $1: $3"; passed=$((passed + 1)); else echo "FAIL $1: $3"; failed=$((failed + 1)); fi
}

mkroot() { # $1 name -> prints the fixture root (a real git work tree)
    local r="${STATION}/$1"
    mkdir -p "$r/docs" || return 1
    git -c core.hooksPath=/dev/null -C "$r" init -q . || return 1
    printf 'unrelated\n' > "$r/README.md"
    git -c core.hooksPath=/dev/null -C "$r" add README.md || return 1
    printf '%s\n' "$r"
}

run_gate() { # $1 root -> sets GRC, GOUT
    GOUT="$(bash "${STATION}/tool/gate.sh" --root "$1" 2>&1)"; GRC=$?
}

ABSENT="$(mkroot absent)" || { echo "VERDICT: FAIL could not build the fixture root"; exit 2; }
run_gate "$ABSENT"; rc_a=$GRC; out_a="$GOUT"
check A0 "$([ "$rc_a" -eq 1 ] && echo 0 || echo 1)" "a root with NO tracker makes the gate exit 1 (got exit ${rc_a})"
printf '%s' "$out_a" | grep -q 'C1 no docs/PRODUCTION_READINESS.md'
check A1 $? "the refusal names check C1 (the missing tracker), not another check"

OK="$(mkroot present)" || { echo "VERDICT: FAIL could not build the fixture root"; exit 2; }
{
    printf '# Tracker\n'
    printf '**Revision:** 1\n'
    printf '**Last modified:** 2027-01-01T00:00:00Z\n'
    printf '%s\n' '**F** a · **O** b · **R** c · **S** d · **P** e · **M** f · **D** g · **Doc** h · **T** i · **U** j'
    printf '%s\n' '| Component | F | O | R | S | P | M | D | Doc | T | U |'
    printf '%s\n' '| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |'
    printf '%s\n' '| c1 | G | G | G | G | G | G | G | G | G | G |'
} > "$OK/docs/PRODUCTION_READINESS.md"
git -c core.hooksPath=/dev/null -C "$OK" add docs/PRODUCTION_READINESS.md
run_gate "$OK"
check N0 "$([ "$GRC" -eq 0 ] && echo 0 || echo 1)" "positive needle -- a present, tracked, complete tracker makes the same gate exit 0 (got exit ${GRC}), so exit 1 above is a measurement"

run_gate "$ABSENT"
check N1 "$([ "$GRC" -eq "$rc_a" ] && echo 0 || echo 1)" "the absent-tracker observation is repeatable (exit ${GRC} vs ${rc_a})"

echo
if [ "$failed" -eq 0 ]; then
    echo "VERDICT: PASS (${passed} assertions; the deployed gate ran as a real process against real git work trees)"
    exit 0
fi
echo "VERDICT: FAIL (${failed} of $((passed + failed)) assertions failed)"
exit 1
