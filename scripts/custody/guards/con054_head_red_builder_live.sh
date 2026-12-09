#!/usr/bin/env bash
# scripts/custody/guards/con054_head_red_builder_live.sh
#
# Purpose : LIVE regression guard for CON-054 — five default-tier multitrack
#           guards built their "pre-fix" RED artifact from `git show HEAD:`, so on
#           a committed tree the pre-fix copy already held the FIX and the RED leg
#           could never go red (the legs exited 94,94,1,90,91 on main 8e496db).
#           The defect is a property of a running test process, not of a comment,
#           so this guard runs the DEPLOYED test script as a real bash process and
#           reads its exit status, its PASS/FAIL summary, and — the load-bearing
#           half — what it does when its pinned RED anchor is made unreachable.
#
#           Two-sided by construction (§11.4.201(1)): a guard that only proved
#           "the test exits 0" would pass on a test that had simply stopped
#           testing anything. L5 mutates the deployed copy's RED_PIN to a sha the
#           repository does not hold; the suite MUST then fail. A suite that stays
#           green with its RED artifact unavailable is decoration.
#
# Usage   : con054_head_red_builder_live.sh [--artifact <test.sh>] [--repo <root>]
#           --artifact  the multitrack guard under test (default: this
#                       repository's scripts/multitrack/
#                       test_multitrack_sessions_argparse.sh). The custody pair
#                       points this at the script the live deployment target has
#                       installed.
#           --repo      the repository tree the deployed script drives; passed to
#                       it through its own MT_TEST_CONST_ROOT override (a fixture
#                       input, §11.4.289(C)(3)). Default: this guard's repo.
#
# Inputs  : the deployed test script; the repo tree; bash; git; mktemp.
# Outputs : one PASS/FAIL line per assertion plus a final VERDICT: line, each
#           carrying its own case id (§11.4.50 verdict signatures).
# Exit    : 0 every live observation passed | 1 an observation failed | 2 the
#           artifact, the repo or a dependency is unusable — a PASS would be a bluff.
# Side-effects: one mktemp station under $TMPDIR, removed through `safe_rm_rf`
#           (§11.4.287). The suites write their own qa-results evidence under the
#           repo, as they always do.
# Deps    : bash, git, grep, sha256sum, mktemp, the repo's scripts/lib/safe_rm.sh.
# Cross-refs: CON-054 (the defect; the carrier-immune census
#           tests/test_no_head_red_builder.sh is the same class seen from the
#           other side), the subject and its pre-fix revision 2ca4d1b4^,
#           scripts/custody/probes/live_artifact_probe.sh and live_items.tsv,
#           docs/scripts/con054_head_red_builder_live.md (the §11.4.18 guide);
#           §11.4.115(F), §11.4.50, §11.4.201, §11.4.226, §11.4.273,
#           §11.4.289(D), §11.4.292, §11.4.287.
# Classification: universal (§11.4.17) — the subject, the fixture root and the
#           two declared constructs are arguments/defaults of this file, not
#           project literals elsewhere.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
REPO_DEFAULT="$(cd "$HERE/../../.." && pwd)"
ARTIFACT="${REPO_DEFAULT}/scripts/multitrack/test_multitrack_sessions_argparse.sh"
REPO="$REPO_DEFAULT"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        --repo)       shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --repo needs a value"; exit 2; }; REPO="$1" ;;
        --repo=*)     REPO="${1#--repo=}" ;;
        -h|--help)    sed -n '2,55p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
[ -d "$REPO" ] || { echo "VERDICT: FAIL the repo fixture is absent: $REPO"; exit 2; }
for bin in bash git grep sha256sum; do
    command -v "$bin" >/dev/null 2>&1 || { echo "VERDICT: FAIL $bin is missing"; exit 2; }
done

SAFE_RM="${REPO_DEFAULT}/scripts/lib/safe_rm.sh"
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con054-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# run_suite <script> -> writes <station>/run.out, returns the suite's exit status
run_suite() {
    ( cd "$REPO" && MT_TEST_CONST_ROOT="$REPO" timeout 300 bash "$1" ) >"${STATION}/run.out" 2>&1
}
summary_of() { grep -Eo 'PASS=[0-9]+ FAIL=[0-9]+( SKIP=[0-9]+)?' "${STATION}/run.out" | tail -1; }

# ── E0 control needle: this really is a multitrack guard with a summary ─────
if grep -qE 'PASS=' "$ARTIFACT" && grep -qE 'fail\(\)|fail \(\)' "$ARTIFACT"; then
    ok "E0: control needle -- the deployed artifact reports PASS/FAIL itself, so the exit statuses below are its own decision"
else
    bad "E0: the deployed artifact does not report a PASS/FAIL summary -- this is not the subject under test, refusing rather than passing"
fi

# ── L1: the defect itself -- no RED artifact is built from `git show HEAD:` ──
headbuilt="$(grep -cE "git[[:space:]]+(-C[[:space:]]+\"?[^[:space:]]+\"?[[:space:]]+)?show[[:space:]]+[\"']?HEAD:" "$ARTIFACT")"
if [ "$headbuilt" -eq 0 ]; then
    ok "L1: the deployed artifact builds no RED artifact from 'git show HEAD:' (0 occurrences)"
else
    bad "L1: the deployed artifact builds its RED artifact from 'git show HEAD:' ($headbuilt occurrence(s)) -- once the fix is committed HEAD holds the fix, so the RED leg can never go red"
fi

# ── L2: the RED anchor is pinned to a real commit the repo holds ────────────
pin="$(grep -Eo '^RED_PIN=[0-9a-f]{7,40}' "$ARTIFACT" | tail -1 | cut -d= -f2)"
if [ -z "$pin" ]; then
    bad "L2: the deployed artifact declares no pinned RED_PIN -- the RED artifact is not anchored to a recorded revision"
elif git -C "$REPO" cat-file -e "${pin}^{commit}" 2>/dev/null; then
    ok "L2: the pinned RED_PIN $pin is a commit this repository holds, so the RED artifact is reachable"
else
    bad "L2: the pinned RED_PIN ${pin} is not a commit this repository holds -- the RED leg cannot be reproduced"
fi

# ── L3/L4: the DEPLOYED suite runs live, and its own summary says clean ─────
run_suite "$ARTIFACT"; rc=$?
sum="$(summary_of)"
if [ "$rc" -eq 0 ]; then
    ok "L3: the deployed suite ran live under MT_TEST_CONST_ROOT and exited 0 (${sum:-no summary})"
else
    bad "L3: the deployed suite ran live and exited $rc (${sum:-no summary}) -- a guard that is red on a committed tree is the CON-054 defect"
fi
if printf '%s' "$sum" | grep -qE 'PASS=([1-9][0-9]*) FAIL=0'; then
    ok "L4: the live run reports PASS>0 with FAIL=0 (${sum}), so the green is not an empty suite"
else
    bad "L4: the live run does not report PASS>0 with FAIL=0 (${sum:-no summary}) -- an empty or failing suite is not a pass"
fi

# ── L5: mutation control -- the suite must notice a RED anchor it cannot use ─
MUT="${STATION}/mutated_suite.sh"
if [ -n "$pin" ]; then
    sed "s/^RED_PIN=.*/RED_PIN=0000000000000000000000000000000000000000/" "$ARTIFACT" >"$MUT"
    chmod +x "$MUT"
    run_suite "$MUT"; mrc=$?
    if [ "$mrc" -ne 0 ]; then
        ok "L5: mutation control -- with RED_PIN pointed at a sha the repository does not hold the suite exits $mrc, so its RED leg is live rather than decoration"
    else
        bad "L5: mutation control -- the suite still exits 0 with an unreachable RED_PIN, so it does not observe its own RED artifact"
    fi
else
    bad "L5: mutation control could not run -- there is no RED_PIN to make unreachable"
fi

# ── L6: determinism -- three iterations, identical summary (the §11.4.50 shape)
hashes=""
for i in 1 2 3; do
    run_suite "$ARTIFACT"
    # the evidence DIRECTORY NAME carries a timestamp, so only the verdict lines
    # are hashed: they are what a divergence would show up in.
    sig="$(grep -E '^(PASS|FAIL) ' "${STATION}/run.out" | sha256sum | awk '{print $1}')"
    hashes="${hashes}${sig}\n"
done
distinct="$(printf '%b' "$hashes" | sort -u | wc -l | tr -d ' ')"
if [ "$distinct" = "1" ]; then
    ok "L6: determinism -- three live iterations produced an identical verdict signature"
else
    bad "L6: determinism -- three live iterations produced $distinct distinct verdict signatures"
fi

echo "ARTIFACT_SHA256: $(sha256sum "$ARTIFACT" | awk '{print $1}')"
if [ "$fail" -eq 0 ]; then echo "VERDICT: PASS"; exit 0; fi
echo "VERDICT: FAIL ($fail of $((pass + fail)) observations failed)"; exit 1
