#!/usr/bin/env bash
# scripts/custody/guards/con443_pr_landing_drift_check_live.sh
#
# Purpose : LIVE regression guard for CON-443 -- the derived-file drift checks (README badge
#           row, env-read allowlist) ran only on the `land_vehicle.sh` publish path, never on a
#           §11.4.297 pull-request merge, so a PR could land a stale derived file on main
#           (reproduced: `docs/qa/pr_path_drift_2026_11_16/tools/repro_pr_path.sh.txt`, RESULT
#           LANDED-STALE). The fix (695de4d91) added `scripts/release/pr_landing_check.sh`, the
#           PR-side entry point, and one shared check list.
#
#           The artifact under test is the release-tooling directory of a tree, identified by
#           its `land_vehicle.sh`. The guard installs that directory beside the repository's
#           own `scripts/lib`, then observes the PR landing path as a real process against a
#           real git repository:
#             A0  the PR-side entry point EXISTS in the artifact's directory. The pre-fix tree
#                 has none: nothing runs on a PR merge (the defect).
#             A1  a PR head that makes the base's own badge check fail is REFUSED (exit 1,
#                 row `badges` = FAIL).
#             A2  a PR head that keeps the check green is ACCEPTED (exit 0).
#           Controls (§11.4.273 / §11.4.201(7)(b)):
#             N0  positive needle: A2 -- the same entry point accepts a clean head, so the
#                 refusal in A1 is the check's verdict, not a launcher that always refuses.
#             N1  determinism: the stale observation is repeated and must agree (§11.4.50).
#           Fixture class (§11.4.289(C)(2)): the badge check in the fixture repository is a
#           stand-in script, because CON-443 is a GATE-LOGIC item (the commit says so); the
#           entry point, its library and its judge are the real deployed bytes. This guard
#           proves the PR path runs a check and honours its verdict; it does not prove the
#           real badge computer correct (its own guard does).
#
# Usage   : con443_pr_landing_drift_check_live.sh [--artifact <scripts/release/land_vehicle.sh>]
# Inputs  : the artifact and the files beside it in `scripts/release/`; the repository's
#           `scripts/lib/safe_rm.sh`; git, mktemp, sha256sum.
# Outputs : PASS/FAIL line per assertion, ARTIFACT_SHA256 line, final VERDICT: line.
# Exit    : 0 every observation passed | 1 an observation failed | 2 the artifact or a
#           prerequisite is unusable.
# Side-effects: one mktemp station (private git config, fixture repositories), removed on exit
#           through `safe_rm_rf` (§11.4.287). No forge is contacted; HOME is never reassigned.
# Deps    : bash, git, mktemp, sha256sum.
# Cross-refs: CON-443 (the item), `tests/release/test_pr_landing_check.sh` (the item's own test,
#           P1-P15 + L1), `docs/qa/pr_path_drift_2026_11_16/`,
#           `docs/scripts/con443_pr_landing_drift_check_live.md`; §11.4.297, §11.4.115(F),
#           §11.4.50, §11.4.226(1), §11.4.273, §11.4.287, §11.4.289.
# Classification: universal (§11.4.17).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GUARD_PATHS_LIB="${CUSTODY_GUARD_REPO:+${CUSTODY_GUARD_REPO}/scripts/custody/guards/lib/guard_paths.sh}"
[ -n "$GUARD_PATHS_LIB" ] && [ -f "$GUARD_PATHS_LIB" ] || GUARD_PATHS_LIB="${HERE}/lib/guard_paths.sh"
# shellcheck disable=SC1090 # the resolver path is $CUSTODY_GUARD_REPO-aware at run time
. "$GUARD_PATHS_LIB" || { echo "VERDICT: FAIL cannot load the shared repository resolver (guard_paths.sh): tried ${GUARD_PATHS_LIB}"; exit 2; }
REPO="$(guard_repo_root "$HERE" "$HERE/../../..")" || { echo "VERDICT: FAIL no repository could be resolved (§11.4.6: the guard does not guess one)"; exit 2; }
ARTIFACT="${REPO}/scripts/release/land_vehicle.sh"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,42p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] && [ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent or unreadable: $ARTIFACT"; exit 2; }
command -v git >/dev/null 2>&1 || { echo "VERDICT: FAIL git is missing"; exit 2; }
command -v sha256sum >/dev/null 2>&1 || { echo "VERDICT: FAIL sha256sum is missing"; exit 2; }
[ -f "${REPO}/scripts/lib/safe_rm.sh" ] && [ -f "${REPO}/scripts/lib/protected_paths.list" ] || { echo "VERDICT: FAIL the repository's scripts/lib/safe_rm.sh or protected_paths.list is missing"; exit 2; }
# shellcheck source=/dev/null
. "${REPO}/scripts/lib/safe_rm.sh" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper"; exit 2; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con443-live.XXXXXX")" || { echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

RELDIR="$(cd "$(dirname "$ARTIFACT")" && pwd)"
mkdir -p "${STATION}/tool/scripts/lib" || exit 2
cp -R "$RELDIR" "${STATION}/tool/scripts/release" || { echo "VERDICT: FAIL could not install the artifact directory"; exit 2; }
cp -f "${REPO}/scripts/lib/safe_rm.sh" "${REPO}/scripts/lib/protected_paths.list" "${STATION}/tool/scripts/lib/" || exit 2
printf 'ARTIFACT_SHA256: %s\n' "$(sha256sum "$ARTIFACT" 2>/dev/null | cut -d' ' -f1)"

export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="${STATION}/gitconfig"
git config --file "$GIT_CONFIG_GLOBAL" user.name "con443 guard"
git config --file "$GIT_CONFIG_GLOBAL" user.email con443@invalid
git config --file "$GIT_CONFIG_GLOBAL" init.defaultBranch main
git config --file "$GIT_CONFIG_GLOBAL" core.hooksPath /dev/null

passed=0; failed=0
check() { # $1 id, $2 shell status, $3 message
    if [ "$2" -eq 0 ]; then echo "PASS $1: $3"; passed=$((passed + 1)); else echo "FAIL $1: $3"; failed=$((failed + 1)); fi
}

ENTRY="${STATION}/tool/scripts/release/pr_landing_check.sh"
if [ ! -f "$ENTRY" ]; then
    check A0 1 "the artifact's release tooling has NO PR-side landing check (scripts/release/pr_landing_check.sh): a pull-request merge runs no drift check and a stale derived file can land"
    echo
    echo "VERDICT: FAIL (${failed} of $((passed + failed)) assertions failed)"
    exit 1
fi
check A0 0 "the PR-side landing check entry point is present beside the artifact"

# the fixture repository: a badge check (stand-in, gate-logic class) that fails on a README carrying STALE
BADGE_STUB='#!/usr/bin/env bash
root=.; while [ $# -gt 0 ]; do [ "$1" = --root ] && { root="$2"; shift; }; shift; done
if grep -q STALE "$root/README.md"; then echo "badge row stale"; exit 1; fi
exit 0
'
FIX="${STATION}/fix"
git init -q "$FIX" || { echo "VERDICT: FAIL could not init the fixture repository"; exit 2; }
printf 'base\n' > "$FIX/README.md"
mkdir -p "$FIX/scripts/badges"
printf '%s' "$BADGE_STUB" > "$FIX/scripts/badges/compute_badges.sh"
chmod +x "$FIX/scripts/badges/compute_badges.sh"
git -C "$FIX" add -A && git -C "$FIX" commit -q -m base || { echo "VERDICT: FAIL fixture base commit failed"; exit 2; }
BASE="$(git -C "$FIX" rev-parse HEAD)"
git -C "$FIX" checkout -q -b pr-stale
printf 'STALE\n' >> "$FIX/README.md"
git -C "$FIX" commit -q -am "stale derived file"; STALE="$(git -C "$FIX" rev-parse HEAD)"
git -C "$FIX" checkout -q main
git -C "$FIX" checkout -q -b pr-clean
printf 'another line\n' >> "$FIX/README.md"
git -C "$FIX" commit -q -am "clean change"; CLEAN="$(git -C "$FIX" rev-parse HEAD)"

prlc() { # $1 head, $2 evidence dir -> PRC, POUT
    POUT="$(bash "$ENTRY" --repo "$FIX" --base "$BASE" --head "$1" --evidence-dir "$2" 2>&1)"; PRC=$?
}
row() { awk -F '\t' -v c="$2" '$1==c {print $5}' "$1/drift_checks.tsv" 2>/dev/null; }

prlc "$STALE" "${STATION}/ev_stale"; rc_s=$PRC
check A1 "$([ "$rc_s" -eq 1 ] && [ "$(row "${STATION}/ev_stale" badges)" = FAIL ] && echo 0 || echo 1)" "a PR head whose candidate fails the base's badge check is REFUSED (exit ${rc_s}, badges row '$(row "${STATION}/ev_stale" badges)')"
prlc "$CLEAN" "${STATION}/ev_clean"
check N0 "$([ "$PRC" -eq 0 ] && [ "$(row "${STATION}/ev_clean" badges)" = PASS ] && echo 0 || echo 1)" "positive needle -- a clean PR head is ACCEPTED by the same entry point (exit ${PRC}), so the refusal above is the check's verdict"
prlc "$STALE" "${STATION}/ev_stale2"
check N1 "$([ "$PRC" -eq "$rc_s" ] && echo 0 || echo 1)" "the stale observation is repeatable (exit ${PRC} vs ${rc_s})"

echo
if [ "$failed" -eq 0 ]; then
    echo "VERDICT: PASS (${passed} assertions; the deployed PR landing check ran as a real process against a real git repository)"
    exit 0
fi
echo "VERDICT: FAIL (${failed} of $((passed + failed)) assertions failed)"
exit 1
